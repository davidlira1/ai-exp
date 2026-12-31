"""Optional Linux-only sample generator using Flite's installed shared libraries.
The rendered WAV and ARPABET phone-end timestamps are from the same utterance.
The browser demo itself needs no Python or Flite.
"""
import ctypes as C
import json
from pathlib import Path
root = Path(__file__).parent
lib = C.CDLL("libflite.so.1")
voice_lib = C.CDLL("libflite_cmu_us_slt.so.1")
P = C.c_void_p
def sig(lib,name,args,restype):
    f = getattr(lib,name); f.argtypes = args; f.restype = restype; return f
sig(lib, "flite_init", [], C.c_int)()
voice = sig(voice_lib, "register_cmu_us_slt", [C.c_char_p], P)(None)
if not voice: raise RuntimeError("Could not load the Flite SLT voice")
text = "Hello. I am here. How can I help you today?"
utterance = sig(lib, "flite_synth_text", [C.c_char_p,P], P)(text.encode(),voice)
if not utterance: raise RuntimeError("Could not synthesize utterance")
try:
    relation = sig(lib, "utt_relation", [P,C.c_char_p], P)(utterance,b"Segment")
    item = sig(lib, "relation_head", [P], P)(relation)
    next_item=sig(lib,"item_next",[P],P)
    name=sig(lib,"item_feat_string",[P,C.c_char_p],C.c_char_p)
    feature=sig(lib,"item_feat_float",[P,C.c_char_p],C.c_float)
    segments=[]; start=0.0
    while item:
        phone=name(item,b"name").decode()
        end=float(feature(item,b"end"))
        if end>start: segments.append({"phone":phone,"start":round(start,5),"end":round(end,5)})
        start=end; item=next_item(item)
    wave=sig(lib,"utt_wave",[P],P)(utterance)
    status=sig(lib,"cst_wave_save_riff",[P,C.c_char_p],C.c_int)(wave,str(root/"voice-sample.wav").encode())
    if status!=0: raise RuntimeError("Wave save failed: "+str(status))
    result={"text":text,"voice":"Flite CMU US SLT (synthetic sample)","segments":segments}
    (root/"speech-sample.js").write_text("// Phone timestamps measured from the same synthesized utterance.\nconst SPEECH_SAMPLE = "+json.dumps(result,indent=2)+";\n")
    print(len(segments),"phoneme segments;",segments[-1]["end"],"seconds")
finally:
    sig(lib,"delete_utterance",[P],None)(utterance)
