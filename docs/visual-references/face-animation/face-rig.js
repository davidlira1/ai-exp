"use strict";
// Pure pose/deformation reference. Coordinates match ../face-morph/face-targets.js:
// normalized half-height units; +y down; +z toward camera.
const FACE_RIG=(()=>{
  const TAU=Math.PI*2,clamp=(v,a,b)=>Math.max(a,Math.min(b,v));
  const sat=v=>clamp(v,0,1),smooth=v=>{v=sat(v);return v*v*(3-2*v);};
  const lerp=(a,b,t)=>a+(b-a)*t;
  const pose=(jaw,open,spread,round,teeth)=>({jaw,open,spread,round,teeth});
  const VISEMES={
    REST:pose(0,0,0,0,0),
    MBP:pose(.02,0,.02,.10,0),
    AA:pose(.83,.88,.10,0,.36),
    EH:pose(.52,.55,.36,0,.62),
    EE:pose(.22,.24,.70,0,.95),
    OH:pose(.58,.68,0,.72,.04),
    OO:pose(.26,.40,0,.95,.02),
    FV:pose(.10,.12,.20,0,.85),
    TH:pose(.28,.32,.24,0,.60),
    CH:pose(.28,.34,0,.47,.55),
    L:pose(.43,.42,.14,0,.65),
    R:pose(.20,.25,0,.31,.25),
    SZ:pose(.12,.14,.40,0,.82),
  };
  const PHONES={
    pau:"REST",sil:"REST",b:"MBP",m:"MBP",p:"MBP",
    aa:"AA",ae:"AA",ah:"AA",ax:"EH",hh:"EH",ay:"AA",aw:"OH",
    eh:"EH",ey:"EH",ih:"EE",iy:"EE",y:"EE",ow:"OH",ao:"OH",uw:"OO",uh:"OO",w:"OO",oy:"OH",
    f:"FV",v:"FV",th:"TH",dh:"TH",ch:"CH",jh:"CH",sh:"CH",zh:"CH",
    l:"L",r:"R",er:"R",s:"SZ",z:"SZ",t:"TH",d:"TH",n:"TH",ng:"EH",k:"EH",g:"EH"
  };
  const keys=Object.keys(VISEMES.REST);
  const blend=(a,b,t)=>Object.fromEntries(keys.map(k=>[k,lerp(a[k],b[k],t)]));
  function phonePose(phone){return VISEMES[PHONES[phone]||"EH"];}
  // Anticipate and release neighboring phonemes over short windows rather
  // than snapping between static mouth poses. Timestamps are in seconds.
  function sample(segments,t){
    if(t<0||t>=segments[segments.length-1].end)return {phone:"pau",viseme:"REST",pose:VISEMES.REST};
    const i=segments.findIndex(s=>t>=s.start&&t<s.end);
    if(i<0)return {phone:"pau",viseme:"REST",pose:VISEMES.REST};
    const seg=segments[i],prev=segments[i-1],next=segments[i+1],duration=seg.end-seg.start;
    const edge=Math.min(.055,duration*.36);
    let p=phonePose(seg.phone);
    if(prev&&t-seg.start<edge)p=blend(phonePose(prev.phone),p,.5+.5*smooth((t-seg.start)/edge));
    if(next&&seg.end-t<edge)p=blend(p,phonePose(next.phone),.5*(1-smooth((seg.end-t)/edge)));
    return {phone:seg.phone,viseme:PHONES[seg.phone]||"EH",pose:p};
  }

  // Landmarks were measured on the fictional reference portrait.
  const MOUTH_Y=.313,MOUTH_HALF=.195,EYE_Y=-.158,EYE_LEFT=-.226,EYE_RIGHT=.232;
  const seam=x=>MOUTH_Y-.014*Math.pow(clamp(Math.abs(x)/MOUTH_HALF,0,1),1.6);
  const gaussian=(x,s)=>Math.exp(-((x/s)**2));
  const upperAmount=.020,lowerAmount=.105;
  const mouthArch=x=>Math.sqrt(Math.max(0,1-(x/MOUTH_HALF)**2));
  function weights(face){
    const [x,y,z,luma]=face;
    const lipY=seam(x);
    const mouth=gaussian(x,.26)*gaussian(y-lipY,.112);
    const arch=mouthArch(x);
    const lipFall=gaussian(y-lipY,.095);
    const jawRegion=smooth((y-MOUTH_Y+.012)/.075)*(1-smooth((y-.65)/.28))*(1-smooth((Math.abs(x)-.29)/.19));
    const smileRegion=gaussian(y-lipY,.12)*gaussian(x,.31)*Math.pow(Math.min(1,Math.abs(x)/MOUTH_HALF),1.6);
    const eyeX=x<0?EYE_LEFT:EYE_RIGHT;
    const ex=x-eyeX,ey=y-EYE_Y;
    const eyeMask=(1-smooth((Math.abs(ex)-.078)/.043))*(1-smooth((Math.abs(ey)-.038)/.050));
    const lidSeam=EYE_Y+.009+.012*(ex/.11)**2;
    const eyeOpening=(ex/.112)**2+(ey/.052)**2;
    const insideEye=1-smooth((eyeOpening-.70)/.40);
    const cheek=gaussian(Math.abs(x)-.31,.15)*gaussian(y-.13,.15);
    return {x,y,z,luma,mouth,arch,lipFall,lower:y>=lipY,jawRegion,smileRegion,eyeMask,lidSeam,insideEye,cheek};
  }
  function vertex(w,p,blink,smile,out={}){
    const width=1+.24*p.spread-.50*p.round;
    // Mouth corners and lower face deform coherently; no independent random
    // particle jitter is used for the actual facial articulation.
    const lipDelta=(w.lower?lowerAmount:-upperAmount)*p.open*w.arch*w.lipFall;
    const jawDelta=.039*p.jaw*w.jawRegion;
    out.x=w.x*(1+(width-1)*w.mouth);
    out.y=w.y+lipDelta+jawDelta-.034*smile*w.smileRegion-.009*smile*w.cheek;
    out.z=w.z+.040*p.round*w.mouth+.012*p.jaw*w.jawRegion;
    // The lid descends toward its closed seam; points representing the pupil
    // and exposed eye recede while separate skin particles fill the lid.
    out.y=lerp(out.y,w.lidSeam,blink*w.eyeMask*.88);
    out.alpha=(1-.92*blink*w.insideEye)*(1-.42*blink*w.eyeMask);
    out.iris=1-blink*w.eyeMask;
    return out;
  }
  // Fixed reserve points: sparse upper teeth and two closed-lid surfaces.
  // These are stable particles allocated exactly once, not generated each frame.
  function reserves(){
    const list=[];
    for(let j=0;j<3;j++)for(let i=0;i<30;i++){
      const x=-.145+(.29/29)*i;
      list.push({kind:"tooth",x,row:j/2,phase:(i*19+j*7)%31/31});
    }
    for(const side of [-1,1])for(let i=0;i<132;i++){
      const u=(i+.5)/132,angle=i*2.399963;
      const r=Math.sqrt(u);
      list.push({kind:"lid",x:(side<0?EYE_LEFT:EYE_RIGHT)+r*.103*Math.cos(angle),
        y:EYE_Y+r*.047*Math.sin(angle),side,phase:(i%23)/23});
    }
    return list;
  }
  function reserveVertex(r,p,blink,smile,out={}){
    if(r.kind==="lid"){
      const eyeX=r.side<0?EYE_LEFT:EYE_RIGHT;
      out.x=r.x;out.y=r.y;out.z=.255+.023*Math.sin((r.x-eyeX)/.105*Math.PI);
      out.alpha=smooth((blink-.12)/.75)*(.16+.12*r.phase);out.luma=.46+.12*r.phase;
      return out;
    }
    const x=r.x,width=1+.24*p.spread-.50*p.round,arch=mouthArch(x);
    const upper=seam(x)-upperAmount*p.open*arch;
    const available=Math.min(.030,p.open*.070)*arch;
    out.x=x*width;
    out.y=upper+.006+r.row*available-.034*smile*Math.pow(Math.abs(x)/MOUTH_HALF,1.6);
    out.z=.255+.035*p.round;
    out.alpha=smooth((p.open-.15)/.17)*p.teeth*(.35+.3*r.phase);
    out.luma=.83+.15*r.phase;
    return out;
  }
  // Non-linear eyelid close/hold/open shape (seconds).
  function blinkEnvelope(t){
    if(t<0||t>=.255)return 0;
    if(t<.075)return smooth(t/.075);
    if(t<.105)return 1;
    return 1-smooth((t-.105)/.15);
  }
  return {VISEMES,PHONES,keys,blend,sample,weights,vertex,reserves,reserveVertex,blinkEnvelope};
})();
