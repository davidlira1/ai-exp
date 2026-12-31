"use strict";
// Pure pose/deformation reference. Coordinates match ../face-morph/face-targets.js:
// normalized half-height units; +y down; +z toward camera.
const FACE_RIG=(()=>{
  const clamp=(v,a,b)=>Math.max(a,Math.min(b,v));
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
  function advance(current,destination,dt,intensity=1){
    const scaled={...destination,jaw:sat(destination.jaw*intensity),open:sat(destination.open*intensity),
      spread:sat(destination.spread*intensity),round:sat(destination.round*intensity),teeth:0};
    const result={};
    for(const k of keys){
      const rate=k==="jaw"?12:k==="open"?(scaled.open<current.open?24:16):14;
      result[k]=lerp(current[k],scaled[k],1-Math.exp(-Math.max(0,dt)*rate));
    }
    return result;
  }
  const DIPHTHONGS={ay:["AA","EE"],aw:["AA","OO"],ow:["OH","OO"],ey:["EH","EE"],oy:["OH","EE"]};
  function phonePose(phone,phase=.5){
    const pair=DIPHTHONGS[phone];
    if(pair)return blend(VISEMES[pair[0]],VISEMES[pair[1]],smooth((phase-.15)/.72));
    return VISEMES[PHONES[phone]||"EH"];
  }
  // Anticipate and release neighboring phonemes over short windows rather
  // than snapping between static mouth poses. Timestamps are in seconds.
  function sample(segments,t){
    if(t<0||t>=segments[segments.length-1].end)return {phone:"pau",viseme:"REST",pose:VISEMES.REST};
    const i=segments.findIndex(s=>t>=s.start&&t<s.end);
    if(i<0)return {phone:"pau",viseme:"REST",pose:VISEMES.REST};
    const seg=segments[i],prev=segments[i-1],next=segments[i+1],duration=seg.end-seg.start;
    const edge=Math.min(.075,duration*.44);
    let p=phonePose(seg.phone,(t-seg.start)/duration);
    // Each boundary has one shared pose; start/end shapes for diphthongs
    // remain consistent across neighboring segments.
    if(prev&&t-seg.start<edge){
      const boundary=blend(phonePose(prev.phone,1),phonePose(seg.phone,0),.5);
      p=blend(boundary,p,smooth((t-seg.start)/edge));
    }
    if(next&&seg.end-t<edge){
      const boundary=blend(phonePose(seg.phone,1),phonePose(next.phone,0),.5);
      p=blend(p,boundary,1-smooth((seg.end-t)/edge));
    }
    return {phone:seg.phone,viseme:PHONES[seg.phone]||"EH",pose:p};
  }

  // Landmarks were measured on the fictional reference portrait.
  const MOUTH_Y=.313,MOUTH_HALF=.195,EYE_Y=-.158,EYE_LEFT=-.226,EYE_RIGHT=.232;
  const seam=x=>MOUTH_Y-.014*Math.pow(clamp(Math.abs(x)/MOUTH_HALF,0,1),1.6);
  const gaussian=(x,s)=>Math.exp(-((x/s)**2));
  // A gentle, rounded aperture with flat tangents near the corners.
  // Do not treat the closed lip seam as a rigid top/bottom body split.
  const upperAmount=.012,lowerAmount=.063;
  const mouthArch=x=>Math.pow(Math.max(0,Math.cos(Math.PI*.5*clamp(Math.abs(x)/MOUTH_HALF,0,1))),1.65);
  function weights(face){
    const [x,y,z,luma]=face;
    const lipY=seam(x);
    const mouth=gaussian(x,.26)*gaussian(y-lipY,.112);
    const arch=mouthArch(x);
    const lipFall=gaussian(y-lipY,.078);
    const lipDistance=y-lipY;
    const lowerMix=smooth((lipDistance+.012)/.024);
    const jawRegion=smooth((y-MOUTH_Y+.025)/.14)*(1-smooth((y-.60)/.30))*(1-smooth((Math.abs(x)-.24)/.25));
    const cheekPull=gaussian(Math.abs(x)-.25,.105)*gaussian(y-.27,.115);
    const smileRegion=gaussian(y-lipY,.12)*gaussian(x,.31)*Math.pow(Math.min(1,Math.abs(x)/MOUTH_HALF),1.6);
    const eyeX=x<0?EYE_LEFT:EYE_RIGHT;
    const ex=x-eyeX,ey=y-EYE_Y;
    const eyeMask=(1-smooth((Math.abs(ex)-.078)/.043))*(1-smooth((Math.abs(ey)-.038)/.050));
    const lidSeam=EYE_Y+.009+.012*(ex/.11)**2;
    const eyeOpening=(ex/.112)**2+(ey/.052)**2;
    const insideEye=1-smooth((eyeOpening-.70)/.40);
    const cheek=gaussian(Math.abs(x)-.31,.15)*gaussian(y-.13,.15);
    return {x,y,z,luma,mouth,arch,lipFall,lipY,lipDistance,lowerMix,jawRegion,smileRegion,eyeMask,lidSeam,insideEye,cheek,cheekPull};
  }
  function vertex(w,p,blink,smile,out={}){
    const width=1+.20*p.spread-.42*p.round;
    const smileLift=.030*smile*w.smileRegion+.008*smile*w.cheek;
    // Pose: a continuous lip warp, small mandible drop/retraction, and
    // neighboring cheek motion. Rounded aperture fades organically at corners.
    const opening=p.open*w.arch;
    const lipDelta=lerp(-upperAmount,lowerAmount,w.lowerMix)*opening*w.lipFall;
    const jawDelta=.023*p.jaw*w.jawRegion;
    const spread=p.spread,round=p.round;
    out.x=w.x*(1+(width-1)*w.mouth)+Math.sign(w.x)*.006*(spread-round)*w.cheekPull;
    out.y=w.y+lipDelta+jawDelta-smileLift-.004*spread*w.cheekPull;
    out.z=w.z+.027*round*w.mouth-.015*p.jaw*w.jawRegion;
    // The actual gap comes from a soft interior visibility mask, not a wide
    // discontinuous tear across the face. Preserve a visible lip edge.
    const gapTop=w.lipY-upperAmount*opening-smileLift;
    const gapBottom=w.lipY+lowerAmount*opening+.004*p.jaw*w.arch-smileLift;
    const inside=Math.min(out.y-gapTop,gapBottom-out.y);
    const aperture=1-smooth(inside/.013)*smooth((p.open-.07)/.15)*smooth(w.arch/.20);
    // The lid descends toward its closed seam; points representing the pupil
    // and exposed eye recede while separate skin particles fill the lid.
    out.y=lerp(out.y,w.lidSeam,blink*w.eyeMask*.88);
    out.alpha=aperture*(1-.92*blink*w.insideEye)*(1-.42*blink*w.eyeMask);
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
    // The original evenly spaced tooth rows looked like a luminous bar.
    // Keep all 90 reserved identities for future real tooth geometry, but
    // never render the artificial strip in the portrait-relief prototype.
    out.x=r.x;out.y=seam(r.x);out.z=.255;out.alpha=0;out.luma=.5;
    return out;
  }
  // Non-linear eyelid close/hold/open shape (seconds).
  function blinkEnvelope(t){
    if(t<0||t>=.255)return 0;
    if(t<.075)return smooth(t/.075);
    if(t<.105)return 1;
    return 1-smooth((t-.105)/.15);
  }
  return {VISEMES,PHONES,keys,blend,advance,sample,weights,vertex,reserves,reserveVertex,blinkEnvelope};
})();
