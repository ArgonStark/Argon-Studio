import React from "react";
import {
  AbsoluteFill, Composition, Sequence, interpolate, registerRoot, spring, useCurrentFrame, useVideoConfig
} from "remotion";
import defaultStory from "./story.json";

function checked(props) {
  if (!Array.isArray(props.scenes) || !props.scenes.length) throw new Error("Add at least one scene.");
  if (![24,25,30,50,60].includes(props.fps)) throw new Error("Choose a supported frame rate.");
  for (const v of [props.width,props.height]) if (!Number.isInteger(v) || v<64 || v>8192 || v%2) throw new Error("Expected even canvas dimensions.");
  let cursor = 0;
  return props.scenes.map((scene, index) => {
    if (!Number.isFinite(scene.seconds) || scene.seconds<=0 || scene.seconds>86400 || typeof scene.title!=="string") throw new Error("Invalid scene "+(index+1));
    const frames = Math.max(1, Math.round(scene.seconds*props.fps));
    const from=cursor;
    cursor+=frames;
    const accent=/^#[0-9a-f]{6}$/i.test(scene.accent) ? scene.accent : "#95efce";
    return {title:scene.title, accent, frames, from};
  });
}

function Panel({scene,index,count,name}) {
  const {fps,width,height}=useVideoConfig();
  const frame=useCurrentFrame();
  const s=Math.min(width,height);
  const vertical=height>width;
  const u=frame/scene.frames;
  const lift=spring({fps,frame,config:{damping:18,mass:0.65,stiffness:95}});
  const opacity=interpolate(frame,[0,Math.max(1,fps*0.23)],[0,1],{extrapolateRight:"clamp"});
  const color=scene.accent;
  const cx=width*(vertical ? 0.56:0.78),cy=height*(vertical ? 0.347:0.49);
  const bodySize=s*(vertical?0.105:0.112)*Math.min(1,Math.sqrt(54/Math.max(1,scene.title.length)));
  return <AbsoluteFill style={{backgroundColor:"#0a1019",fontFamily:"Helvetica Neue,Arial,sans-serif",color:"white",overflow:"hidden"}}>
    <svg width={width} height={height} style={{position:"absolute"}}>
      <defs>
        <radialGradient id="light">
          <stop offset="0%" stopColor={color} stopOpacity="0.27" />
          <stop offset="92%" stopColor={color} stopOpacity="0"/>
        </radialGradient>
      </defs>
      <circle cx={cx} cy={cy} r={0.86*s} fill="url(#light)"/>
      {Array.from({length:26},(_,i)=>{
        const t=i/25;
        const orbit=u*1.6+t*3.2+1.03*index;
        const r=s*(0.17+t*0.29)*(0.76+lift*0.24);
        const x=cx+Math.cos(orbit)*s*0.062;
        const y=cy+Math.sin(orbit)*s*0.056;
        return <g key={i} transform={"translate("+x+" "+y+") rotate("+(t*164+u*60)+")"}>
          <ellipse rx={r} ry={r*0.57} fill="none" stroke={color} strokeWidth={s*0.0017} opacity={0.12+0.76*t} />
          {i%4===0&&<circle cx={r*Math.cos(orbit*2)} cy={r*0.57*Math.sin(orbit*2)} r={s*0.0075} fill={color}/>}
        </g>
      })}
    </svg>
    <div style={{position:"absolute",left:width*0.073,top:height*0.098,right:width*0.073,display:"flex",justifyContent:"space-between",alignItems:"center",fontWeight:700,fontSize:s*0.025,letterSpacing:s*0.004,color}}>
      <span>{String(name).slice(0,44)}</span><span>{String(index+1).padStart(2,"0")} / {String(count).padStart(2,"0")}</span>
    </div>
    <div dir="auto" style={{position:"absolute",bottom:height*(vertical?0.216:0.24),left:width*0.073,width:width*(vertical?0.79:0.55),fontSize:bodySize,lineHeight:1.1,fontWeight:700,letterSpacing:/[\u0600-\u06ff]/.test(scene.title)?0:-bodySize*0.045,opacity,transform:"translateY("+((1-lift)*s*0.084)+"px)"}}>
      {scene.title}
    </div>
    <div style={{position:"absolute",left:width*0.073,bottom:height*0.135,width:width*0.854,height:s*0.005,backgroundColor:"#34414d"}}>
      <div style={{backgroundColor:color,width:((index+u)/count*100)+"%",height:"100%"}}/>
    </div>
  </AbsoluteFill>;
}

function Story(props) {
  const scenes=checked(props);
  return <AbsoluteFill>
    {scenes.map((scene,index)=>
      <Sequence key={index} from={scene.from} durationInFrames={scene.frames}>
        <Panel scene={scene} index={index} count={scenes.length} name={props.name}/>
      </Sequence>
    )}
  </AbsoluteFill>
}
const Studio=()=> <Composition id="Story" component={Story}
  defaultProps={defaultStory} durationInFrames={228} fps={30} width={1080} height={1920}
  calculateMetadata={({props})=>({
    width:props.width,height:props.height,fps:props.fps,
    durationInFrames:checked(props).reduce((sum,s)=>sum+s.frames,0)
  })}/>;
registerRoot(Studio);
