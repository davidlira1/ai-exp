// Dependency-free numeric checks for the rig and recorded sample.
// Run from any working directory: node verify-rig.cjs
const assert=require("node:assert/strict");
const fs=require("node:fs"),vm=require("node:vm"),path=require("node:path");
const ctx=vm.createContext({});
const rig=fs.readFileSync(path.join(__dirname,"face-rig.js"),"utf8");
const speech=fs.readFileSync(path.join(__dirname,"speech-sample.js"),"utf8");
vm.runInContext(rig+"\n"+speech,ctx);
const api=vm.runInContext("FACE_RIG",ctx);
const sample=vm.runInContext("SPEECH_SAMPLE",ctx);
assert(sample.segments.length>0);
for(let i=0;i<sample.segments.length;i++){
  const s=sample.segments[i];assert(s.end>s.start);
  if(i)assert(Math.abs(s.start-sample.segments[i-1].end)<.0001);
  assert(api.PHONES[s.phone],"Unmapped phoneme: "+s.phone);
  const mid=api.sample(sample.segments,(s.start+s.end)/2);
  assert.equal(mid.phone,s.phone);assert.equal(mid.viseme,api.PHONES[s.phone]);
  assert(Object.values(mid.pose).every(v=>Number.isFinite(v)&&v>=0&&v<=1));
  if(i)for(const k of api.keys){
    const before=api.sample(sample.segments,s.start-1e-5).pose[k];
    const after=api.sample(sample.segments,s.start+1e-5).pose[k];
    assert(Math.abs(before-after)<.005,"pose jump at "+s.phone);
  }
}
const diphthong=sample.segments.find(s=>s.phone==="ow"),beforeVowel=api.sample(sample.segments,diphthong.start+(diphthong.end-diphthong.start)*.25).pose,afterVowel=api.sample(sample.segments,diphthong.start+(diphthong.end-diphthong.start)*.75).pose;
assert(afterVowel.round>beforeVowel.round,"diphthong should change shape within a phone");
const wav=fs.readFileSync(path.join(__dirname,"voice-sample.wav"));
assert.equal(wav.toString("ascii",0,4),"RIFF");assert.equal(wav.toString("ascii",8,12),"WAVE");
let format,data;
for(let i=12;i+8<=wav.length;){const name=wav.toString("ascii",i,i+4),n=wav.readUInt32LE(i+4);if(name==="fmt ")format={bytesPerSecond:wav.readUInt32LE(i+16)};if(name==="data")data=n;i+=8+n+(n%2);}
assert(format&&data);
assert(Math.abs(data/format.bytesPerSecond-sample.segments.at(-1).end)<.02,"sample and timestamps differ");
const upper=api.weights([0,.30,.3,.5]),lower=api.weights([0,.33,.3,.5]);
const a=api.vertex(upper,api.VISEMES.AA,0,0),b=api.vertex(lower,api.VISEMES.AA,0,0);
assert(b.y-a.y>.065&&b.y-a.y<.105,"A mouth should have a restrained, visible opening");
const apertureCenter=api.vertex(api.weights([0,.313,.3,.5]),api.VISEMES.AA,0,0);
assert(apertureCenter.alpha<.3,"open aperture should reveal empty interior");
for(const tooth of api.reserves().filter(r=>r.kind==="tooth"))for(const p of Object.values(api.VISEMES))assert.equal(api.reserveVertex(tooth,p,0,0).alpha,0,"artificial tooth strip must be dormant");
const first=api.advance(api.VISEMES.REST,api.VISEMES.AA,1/60,.85);
assert(first.jaw>0&&first.jaw<api.VISEMES.AA.jaw*.3,"jaw should respond smoothly");

const c=api.vertex(upper,api.VISEMES.MBP,0,0),d=api.vertex(lower,api.VISEMES.MBP,0,0);
assert(d.y-c.y<.04,"closed lips unexpectedly open");
assert.equal(api.blinkEnvelope(0),0);assert.equal(api.blinkEnvelope(.09),1);assert.equal(api.blinkEnvelope(.255),0);
assert.equal(api.reserves().length,354);assert(api.reserves().every(r=>api.reserveVertex(r,api.VISEMES.REST,0,0).alpha===0));
console.log("PASS: "+sample.segments.length+" aligned phones, continuous coarticulation, WAV duration, open/closed mouth and dormant detail particles.");
