#!/usr/bin/env python3
"""Generate actual Kokoro audio and approximate viseme timings from its duration predictor."""
import argparse
import base64
import io
import json
import math
import os
import sys
import traceback
from pathlib import Path
import re
import wave

SAMPLE_RATE = 24000
TEXT = "Hello. I am here. How can I help you today?"
VOICES = ("af_heart", "af_bella", "af_nicole", "af_nova", "bf_emma")

# Kokoro/Misaki uses IPA plus a few single-symbol English diphthongs.
# These labels match the existing face rig; they are visual approximations.
PHONES = {
    "a": "aa", "ɑ": "aa", "ɐ": "ah", "æ": "ae", "ʌ": "ah",
    "ə": "ax", "ᵊ": "ax", "ɘ": "ax", "ɜ": "er", "ɝ": "er", "ɚ": "er",
    "ɛ": "eh", "e": "eh", "ɪ": "ih", "i": "iy", "ᵻ": "ih",
    "ɒ": "ao", "ɔ": "ao", "o": "ow", "ʊ": "uh", "u": "uw",
    "A": "ey", "I": "ay", "W": "aw", "O": "ow", "Y": "oy", "Q": "ow",
    "aɪ": "ay", "aʊ": "aw", "eɪ": "ey", "oʊ": "ow", "əʊ": "ow",
    "ɔɪ": "oy", "tʃ": "ch", "dʒ": "jh", "ʧ": "ch", "ʤ": "jh",
    "p": "p", "b": "b", "m": "m", "f": "f", "v": "v", "θ": "th",
    "ð": "dh", "s": "s", "z": "z", "ʃ": "sh", "ʒ": "zh",
    "t": "t", "d": "d", "n": "n", "ŋ": "ng", "k": "k", "g": "g",
    "ɡ": "g", "T": "d", "ɾ": "d", "ʔ": "t", "l": "l", "ɫ": "l",
    "ɹ": "r", "r": "r", "j": "y", "w": "w", "h": "hh", "ʰ": "hh",
    "ɬ": "l", "x": "hh", "ɥ": "w",
}
MODIFIERS = set("ˈˌːˑ̩̃ʲʷ")


def timeline(phonemes, durations, vocab, length, offset=0.0):
    """Match the model's own character filtering and BOS/EOS tokens.
    Scale frame widths to the actual generated audio rather than guessing from text.
    This is predicted alignment, NOT forced acoustic alignment.
    """
    symbols = [c for c in phonemes if c in vocab]
    frames = [int(d) for d in durations]
    if len(frames) != len(symbols) + 2 or any(d <= 0 for d in frames):
        raise ValueError("Unexpected model duration layout; refusing to invent timings")
    if not math.isfinite(length) or length <= 0:
        raise ValueError("Invalid audio duration")
    units = [("pau", frames[0])]
    i = 0
    unknown = set()
    pending = 0
    while i < len(symbols):
        ch = symbols[i]
        pair = "".join(symbols[i:i+2])
        if ch in MODIFIERS:
            if ch in "ˈˌ":
                pending += frames[i+1]
            else:
                phone, count = units[-1]
                units[-1] = (phone, count + frames[i+1])
            i += 1
            continue
        take = 2 if len(pair) == 2 and pair in PHONES else 1
        key = pair if take == 2 else ch
        count = pending + sum(frames[i+1:i+1+take])
        pending = 0
        if key in PHONES:
            phone = PHONES[key]
        elif ch.isspace() or ch in ".,!?:;—–-…\"'()[]":
            phone = "pau"
        else:
            unknown.add(key)
            phone = "ax"
        units.append((phone, count))
        i += take
    units.append(("pau", frames[-1] + pending))
    total = sum(frames)
    segments = []
    consumed = 0
    for phone, count in units:
        start = offset + length * consumed / total
        consumed += count
        end = offset + length * consumed / total
        if segments and segments[-1]["phone"] == phone:
            segments[-1]["end"] = end
        else:
            segments.append({"phone": phone, "start": start, "end": end})
    assert consumed == total
    if unknown:
        print("Viseme fallback for unrecognized phoneme symbols:", repr("".join(sorted(unknown))))
    return segments


def wav_bytes(pcm):
    with io.BytesIO() as buffer:
        with wave.open(buffer, "wb") as out:
            out.setnchannels(1)
            out.setsampwidth(2)
            out.setframerate(SAMPLE_RATE)
            out.writeframes(pcm)
        return buffer.getvalue()


def build_pack(pipeline, voice, text, speed):
    import numpy as np

    segments, chunks = [], []
    offset = 0
    for result in pipeline(text, voice=voice, speed=speed):
        if result.audio is None or result.pred_dur is None:
            raise RuntimeError("Kokoro did not return audio and predicted durations")
        audio = result.audio.detach().cpu().numpy().reshape(-1)
        if len(audio) == 0 or not np.isfinite(audio).all():
            raise RuntimeError("Kokoro returned invalid audio")
        length = len(audio) / SAMPLE_RATE
        segments.extend(timeline(result.phonemes, result.pred_dur.tolist(),
                                 pipeline.model.vocab, length, offset))
        chunks.append((np.clip(audio, -1, 1) * 32767).astype("<i2").tobytes())
        offset += length
    if not chunks:
        raise RuntimeError("No audio generated")
    wav = wav_bytes(b"".join(chunks))
    pack = {"schemaVersion": 1, "voice": voice, "provider": "Kokoro-82M",
            "text": text, "timing": "model-predicted, approximate",
            "duration": offset, "segments": segments,
            "audioBase64": base64.b64encode(wav).decode("ascii")}
    return pack, wav


def generate(pipeline, voice, text, speed, out):
    pack, wav = build_pack(pipeline, voice, text, speed)
    (out / f"{voice}.wav").write_bytes(wav)
    (out / f"{voice}.voice.json").write_text(json.dumps(pack, ensure_ascii=False), encoding="utf-8")
    print(f"{voice}: {pack['duration']:.2f} s | {len(pack['segments'])} segments | {out / (voice + '.voice.json')}")


def speech_request(request, pipelines, device):
    """Handle a single request; cache the loaded models between requests."""
    if not isinstance(request, dict):
        raise ValueError("Expected a JSON request object")
    voice = request.get("voice", "af_bella")
    text = request.get("text")
    speed = float(request.get("speed", 0.95))
    if voice not in VOICES:
        raise ValueError("Choose a supported voice")
    if not isinstance(text, str) or not text.strip() or len(text) > 1000:
        raise ValueError("Enter between 1 and 1000 characters")
    if not math.isfinite(speed) or not 0.5 <= speed <= 2:
        raise ValueError("Invalid speed")
    lang = voice[0]
    if lang not in pipelines:
        from kokoro import KPipeline
        model = next(iter(pipelines.values())).model if pipelines else True
        pipelines[lang] = KPipeline(lang_code=lang, repo_id="hexgrad/Kokoro-82M",
                                    device=device, model=model)
    pack, _ = build_pack(pipelines[lang], voice, text, speed)
    return pack


def serve(device):
    """Private stdio JSON-lines protocol; no server, files or network listener."""
    # Reserve stdout for protocol replies, including when libraries spawn
    # subprocesses which print status messages during initialization.
    with os.fdopen(os.dup(sys.stdout.fileno()), "w", encoding="utf-8", buffering=1) as protocol:
        os.dup2(sys.stderr.fileno(), sys.stdout.fileno())
        pipelines = {}
        for line in sys.stdin:
            request_id = None
            try:
                request = json.loads(line)
                if not isinstance(request, dict):
                    raise ValueError("Expected a JSON request object")
                request_id = request.get("id")
                pack = speech_request(request, pipelines, device)
                response = {"id": request_id, "pack": pack}
            except Exception as error:
                traceback.print_exc(file=sys.stderr)
                response = {"id": request_id, "error": str(error)}
            try:
                protocol.write(json.dumps(response, ensure_ascii=False) + "\n")
                protocol.flush()
            except BrokenPipeError:
                return


def self_test():
    s = timeline("ˈhaɪ !", [3, 1, 2, 2, 4, 1, 2, 4], set("ˈhaɪ !"), 1.0)
    assert [p["phone"] for p in s] == ["pau", "hh", "ay", "pau"]
    assert s[0]["start"] == 0 and s[-1]["end"] == 1
    assert all(a["end"] == b["start"] for a, b in zip(s, s[1:]))
    try:
        timeline("a", [2, 3], {"a"}, 1)
    except ValueError:
        pass
    else:
        raise AssertionError("Invalid duration layout accepted")
    assert len(wav_bytes(b"\0\0"*24000)) == 48044
    print("PASS: predicted frame accounting, diphthong mapping, WAV format")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--voices", nargs="+", default=VOICES)
    parser.add_argument("--text", default=TEXT)
    parser.add_argument("--speed", type=float, default=0.95)
    parser.add_argument("--device", choices=("cpu", "mps"), default="cpu")
    parser.add_argument("--out", type=Path, default=Path(__file__).parent / "kokoro-generated")
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--serve", action="store_true", help="Serve JSON-line synthesis requests over stdin/stdout")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return
    if args.serve:
        serve(args.device)
        return
    if not args.text.strip() or not 0.5 <= args.speed <= 2:
        parser.error("Provide nonempty text and a speed between 0.5 and 2")
    if any(not re.fullmatch(r"[ab][fm]_[a-z]+", voice) for voice in args.voices):
        parser.error("Use American or British Kokoro voice IDs, e.g. af_heart")
    from kokoro import KPipeline
    args.out.mkdir(parents=True, exist_ok=True)
    pipelines = {}
    for voice in args.voices:
        lang = voice[0]
        if lang not in pipelines:
            # Reuse the acoustic model for both American and British English.
            model = next(iter(pipelines.values())).model if pipelines else True
            pipelines[lang] = KPipeline(lang_code=lang, device=args.device, model=model)
        generate(pipelines[lang], voice, args.text, args.speed, args.out)


if __name__ == "__main__":
    main()
