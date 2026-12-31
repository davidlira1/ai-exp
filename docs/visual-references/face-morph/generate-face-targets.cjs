// Optional offline generator. Run with Node and @napi-rs/canvas installed.
// Usage: node generate-face-targets.cjs
// Produces a deterministic point-cloud relief, not a watertight 3D mesh.
const { createCanvas, loadImage } = require("@napi-rs/canvas");
const fs = require("node:fs");
const path = require("node:path");
const root = __dirname;
const GRID = 150;
let seed = 73547;
function random() { seed = seed * 16807 % 2147483647; return seed / 2147483647; }
const gauss = (x,y,cx,cy,sx,sy) => Math.exp(-(((x-cx)/sx)**2+((y-cy)/sy)**2));
(async () => {
  const image = await loadImage(path.join(root,"face-source.png"));
  const width = 600, height = Math.round(width * image.height/image.width);
  const canvas = createCanvas(width,height), c = canvas.getContext("2d");
  c.drawImage(image,0,0,width,height);
  const pixels = c.getImageData(0,0,width,height).data;
  const lumaAt = (x,y) => {
    x=Math.max(0,Math.min(width-1,Math.round(x))); y=Math.max(0,Math.min(height-1,Math.round(y)));
    const i=4*(y*width+x); return (0.2126*pixels[i]+0.7152*pixels[i+1]+0.0722*pixels[i+2])/255;
  };
  const bounds = Array.from({length:height},(_,y)=>{
    let lo=width, hi=-1;
    for(let x=0;x<width;x++) if(lumaAt(x,y)>.075){lo=Math.min(lo,x);hi=Math.max(hi,x);}
    return [lo,hi];
  });
  const half=height/2, centerX=width/2, centerY=height/2;
  const points=[];
  for(let row=0;row<GRID;row++) for(let col=0;col<GRID;col++){
    const px=(col+.12+random()*.76)*width/GRID;
    const py=(row+.12+random()*.76)*height/GRID;
    const Y=Math.floor(py), [lo,hi]=bounds[Y], luma=lumaAt(px,py);
    if(hi<=lo || px<lo || px>hi || luma<.075) continue;
    const x=(px-centerX)/half, y=(py-centerY)/half;
    // A shallow anatomical relief: row-wise curved head/neck, raised nose,
    // cheek and lips, recessed eye sockets. Luminance comes only from
    // the original portrait. z is forward toward the viewer.
    const rowMid=((hi+lo)/2-centerX)/half;
    const rowHalf=(hi-lo)/(2*half);
    const side=Math.min(1,Math.abs(x-rowMid)/Math.max(.02,rowHalf));
    const headThickness=y>.62?.18:.33;
    let z=headThickness*Math.sqrt(Math.max(0,1-side*side));
    z+=.20*gauss(x,y,0,.08,.12,.18);
    z+=.09*gauss(x,y,0,-.12,.08,.20);
    z+=.075*gauss(x,y,0,.30,.24,.07);
    z+=.045*gauss(x,y,-.29,.04,.16,.17)+.045*gauss(x,y,.29,.04,.16,.17);
    z-=.085*gauss(x,y,-.23,-.16,.16,.10)+.085*gauss(x,y,.23,-.16,.16,.10);
    // Small front/back depth variation within each point is deterministic.
    z+=(random()-.5)*.012;
    const round=n=>Math.round(n*10000)/10000;
    points.push([round(x),round(y),round(z),round(luma)]);
  }
  // File is intentionally a classic script instead of fetch(JSON), so
  // the demo runs directly from file:// in Safari without a local server.
  const header="// Generated from face-source.png; [x, y, depth, luminance] normalized.\n";
  fs.writeFileSync(path.join(root,"face-targets.js"),header+"const FACE_TARGETS = [\n"+points.map(p=>"  "+JSON.stringify(p)).join(",\n")+"\n];\n");
  console.log("Generated "+points.length+" stable frontal-relief targets");
})().catch(e=>{console.error(e);process.exit(1)});
