#!/usr/bin/env python3
"""Exercise the real worker protocol with a fake inference backend (no downloads)."""
import base64
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import wave
from io import BytesIO

FAKE = """
import numpy as np
from types import SimpleNamespace

class Tensor:
    def detach(self): return self
    def cpu(self): return self
    def numpy(self): return np.zeros(2400, dtype=np.float32)

class KPipeline:
    def __init__(self, lang_code, repo_id, device, model):
        print("FAKE_INIT", lang_code)
        self.model = SimpleNamespace(vocab={"h": 1, "a": 2}) if model is True else model
    def __call__(self, text, voice, speed):
        print("FAKE_SYNTH", voice)
        yield SimpleNamespace(audio=Tensor(), phonemes="ha",
                              pred_dur=np.array([1, 2, 3, 1]))
"""

with tempfile.TemporaryDirectory() as directory:
    Path(directory, "kokoro.py").write_text(FAKE)
    env = dict(os.environ, PYTHONPATH=directory)
    worker = subprocess.Popen(
        [sys.executable, "-u", str(Path(__file__).with_name("generate-kokoro.py")), "--serve"],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env,
        encoding="utf-8",
    )
    requests = [
        {"id": "1", "voice": "af_bella", "text": "Hello, David!\nHow are you?"},
        {"id": "2", "voice": "af_bella", "text": "Another sentence"},
        {"id": "3", "voice": "fake", "text": "Bad voice"},
        {"id": "4", "voice": "bf_emma", "text": "Hello"},
    ]
    # Test the first response arriving while the persistent worker is still
    # running, rather than relying on EOF to flush stdout.
    try:
        worker.stdin.write(json.dumps(requests[0]) + "\n")
        worker.stdin.flush()
        first = json.loads(worker.stdout.readline())
        assert first["id"] == "1"
        rest = "".join(json.dumps(request) + "\n" for request in requests[1:])
        stdout, stderr = worker.communicate(rest, timeout=20)
        responses = [first] + [json.loads(line) for line in stdout.splitlines()]
    finally:
        if worker.poll() is None:
            worker.kill()
            worker.wait()
    assert worker.returncode == 0, stderr
    assert [r["id"] for r in responses] == ["1", "2", "3", "4"]
    assert "error" in responses[2]
    for index in [0, 1, 3]:
        pack = responses[index]["pack"]
        assert pack["text"] == requests[index]["text"]
        assert pack["voice"] == requests[index]["voice"]
        assert pack["segments"][0]["start"] == 0
        assert abs(pack["segments"][-1]["end"] - pack["duration"]) < 1e-8
        with wave.open(BytesIO(base64.b64decode(pack["audioBase64"])), "rb") as audio:
            assert audio.getframerate() == 24000
            assert audio.getnchannels() == 1
            assert audio.getnframes() == 2400
    assert stderr.count("FAKE_INIT a") == 1
    assert stderr.count("FAKE_INIT b") == 1
    print("PASS: persistent worker, multiline text, voice selection, error recovery, WAV and matching timeline, stdout isolation")
