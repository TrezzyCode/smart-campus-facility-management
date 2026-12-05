import React,{useEffect,useState} from 'react';
import {AbsoluteFill, Easing, Img, Sequence, interpolate, staticFile, useCurrentFrame,delayRender,continueRender,cancelRender} from 'remotion';
import {PageCam, type CamKey} from './lib/PageCam';
import layout from '../public/captures/layout.json';

export const FPS=30;
export const TOTAL=1680;
export const T={ink:'#0E0D0C',surface:'#171513',paper:'#F2EEE6',muted:'#AAA196',clay:'#B45130',border:'#2D2924'};
const opt={extrapolateLeft:'clamp',extrapolateRight:'clamp'} as const;
const smooth=Easing.bezier(.3,0,.2,1), out=Easing.bezier(.16,1,.3,1);
const ramp=(f:number,start:number,duration:number,ease=out)=>interpolate(f,[start,start+duration],[0,1],{...opt,easing:ease});
const mix=(a:number,b:number,t:number)=>a+(b-a)*t;

export type SceneProps={headline?:string;caption?:string;accent?:string;duration?:number};
export const STYLES=`
@font-face{font-family:Newsreader;src:url('${staticFile('fonts/Newsreader-Regular.ttf')}')}
@font-face{font-family:Newsreader;src:url('${staticFile('fonts/Newsreader-Italic.ttf')}');font-style:italic}
@font-face{font-family:Inter;src:url('${staticFile('fonts/Inter-Regular.ttf')}');font-weight:400}
@font-face{font-family:Inter;src:url('${staticFile('fonts/Inter-SemiBold.ttf')}');font-weight:600}
@font-face{font-family:Inter;src:url('${staticFile('fonts/Inter-Bold.ttf')}');font-weight:700}
*{box-sizing:border-box} 
`;

const FontReady:React.FC=()=>{const[h]=useState(()=>delayRender('Local brand fonts'));useEffect(()=>{Promise.all([document.fonts.load('104px Newsreader'),document.fonts.load('60px Inter')]).then(()=>continueRender(h)).catch(cancelRender);},[h]);return null;};
export const Stage:React.FC<{children:React.ReactNode;light?:boolean;showDemo?:boolean}> = ({children,light=false,showDemo=true})=><AbsoluteFill style={{overflow:'hidden',fontFamily:'Inter',color:light?T.ink:T.paper,background:light?'#F4F2EA':T.ink}}>
  <style>{STYLES}</style><FontReady/>
  <AbsoluteFill style={{background:light?'radial-gradient(ellipse at 90% 0%,#E6D6C433,transparent 65%)':'radial-gradient(ellipse at 92% 8%,#4C2A2038,transparent 66%),radial-gradient(ellipse at 0% 90%,#36302725,transparent 65%)'}}/>
  {children}
  {showDemo&&<div style={{position:'absolute',left:104,bottom:35,fontSize:32,color:light?'#6B665C':T.muted,opacity:.7}}>Demonstration data</div>}
</AbsoluteFill>;

const Editorial:React.FC<{number:string;headline:string;caption:string;light?:boolean;accent?:string}> = ({number,headline,caption,light=false,accent=T.muted})=>{
  const f=useCurrentFrame(),p=ramp(f,4,36,smooth);
  return <div style={{position:'absolute',left:104,top:124,width:785,transform:`translateY(${24*(1-p)}px)`,opacity:p}}>
    <div style={{display:'flex',alignItems:'center',gap:22,fontSize:32,color:light?'#6B665C':accent}}><span>{number}</span><span style={{height:1,width:94,background:'currentColor',opacity:.55}}/><span>UniServe</span></div>
    <div style={{fontFamily:'Newsreader',fontSize:104,lineHeight:1.04,letterSpacing:-2.6,whiteSpace:'pre-line',marginTop:80}}>{headline}</div>
    <div style={{fontSize:60,lineHeight:1.23,letterSpacing:-1.5,color:light?'#625B51':'#C5BDB0',marginTop:50,maxWidth:790}}>{caption}</div>
  </div>;
};

const Phone:React.FC<{src:string;second?:string;switchAt?:number;left?:number;top?:number;scale?:number;delay?:number;pan?:number;light?:boolean;settled?:boolean;variant?:'wipe'|'push'|'expand'|'fade'|'scale'}> = ({src,second,switchAt=55,left=1240,top=47,scale=.98,delay=0,pan=0,light=false,settled=false,variant='push'})=>{
  const f=useCurrentFrame(),p=settled?1:ramp(f,delay,40,smooth),q=ramp(f,switchAt,24,smooth);
  const keys:CamKey[]=[{frame:0,cx:215,cy:475,zoom:1},{frame:50,cx:215,cy:475,zoom:1},{frame:95,cx:215,cy:475+pan,zoom:1},{frame:250,cx:215,cy:475+pan,zoom:1}];
  return <div style={{position:'absolute',left,top:top+80*(1-p),width:430,height:950,borderRadius:42,border:'1.5px solid #817465',boxShadow:'0 35px 90px #0006,0 1px 0 #CFC8BE66 inset',overflow:'hidden',opacity:p,transformOrigin:'50% 50%',transform:`perspective(1600px) rotateY(${-8*(1-p)}deg) rotateZ(${-1*(1-p)}deg) scale(${scale})`}}>
    <PageCam src={`captures/${src}.png`} pageW={430} pageH={950} viewW={430} viewH={950} bg={light?'#F4F2EA':T.ink} keys={keys}/>
    {second&&<AbsoluteFill style={variant==='wipe'?{clipPath:`inset(0 0 0 ${(1-q)*100}%)`}:variant==='expand'?{clipPath:`inset(0 0 ${(1-q)*100}% 0)`}:variant==='fade'?{opacity:q}:variant==='scale'?{opacity:q,transform:`scale(${.94+.06*q})`}:{transform:`translateX(${430*(1-q)}px)`}}><PageCam src={`captures/${second}.png`} pageW={430} pageH={950} viewW={430} viewH={950} bg={T.ink} keys={keys}/></AbsoluteFill>}
    <div style={{position:'absolute',inset:0,borderRadius:42,boxShadow:'0 0 0 1px #F2EEE614 inset',pointerEvents:'none'}}/>
  </div>;
};

export const BrandOpen:React.FC<SceneProps>=({headline='UniServe',caption='Campus, considered.',duration=120})=>{
  const f=useCurrentFrame(),exit=ramp(f,duration-10,9,Easing.in(Easing.cubic));
  return <Stage light showDemo={false}><div style={{position:'absolute',inset:0,display:'flex',flexDirection:'column',alignItems:'center',justifyContent:'center',opacity:1-exit,transform:`translateY(${-40*exit}px) scale(${1-.1*exit})`}}>
    <svg width="74" height="74" style={{position:'absolute',top:220,opacity:1-ramp(f,24,10)}}><path d="M37 4V70" pathLength="100" stroke={T.clay} strokeWidth="2" strokeDasharray="100" strokeDashoffset={100*(1-ramp(f,0,9))}/><path d="M4 37H70" pathLength="100" stroke={T.clay} strokeWidth="2" strokeDasharray="100" strokeDashoffset={100*(1-ramp(f,8,10))}/></svg>
    <div style={{display:'flex',alignItems:'center',gap:40}}><Img src={staticFile('mark.png')} style={{width:195,height:195,objectFit:'contain',opacity:ramp(f,8,20),transform:`scale(${1.15-.15*ramp(f,8,20)})`}}/><div style={{display:'flex',fontFamily:'Newsreader',fontSize:170,letterSpacing:-4,lineHeight:1.2}}>{headline.split('').map((c,i)=>{const t=ramp(f,10+i*3,12,Easing.bezier(.2,.7,.25,1));return <span key={i} style={{display:'inline-block',opacity:t,transform:`scale(${1.6-.6*t})`,transformOrigin:'center bottom',filter:`blur(${6*(1-t)}px)`}}>{c}</span>;})}</div></div>
    <div style={{fontSize:60,color:'#6B665C',marginTop:44,opacity:ramp(f,36,12)}}>{caption}</div>
  </div></Stage>;
};

export const HomeFocus:React.FC<SceneProps>=({headline='Your day,\nin focus.',caption='Classes, spaces and campus updates.'})=>{
  const f=useCurrentFrame(),card=layout.cutouts['home-today'];
  const lift=ramp(f,56,10,Easing.bezier(.2,1.25,.3,1))*(1-ramp(f,124,18,Easing.bezier(.4,0,.3,1.05)));
  const z=110*lift+Math.sin((f-66)*Math.PI/20)*4*lift;
  const keys:CamKey[]=[{frame:0,cx:-185,cy:497,zoom:.9,rotY:0,rotX:0,persp:1200},{frame:40,cx:-185,cy:497,zoom:.9,rotY:0,rotX:0,persp:1200},{frame:58,cx:60.45,cy:389.7,zoom:2.2,rotY:34,rotX:8,persp:1200},{frame:180,cx:60.45,cy:389.7,zoom:2.2,rotY:34,rotX:8,persp:1200}];
  const dark=ramp(f,0,8)*.93,cardLight=ramp(f,38,20,smooth);
  const poolX=interpolate(f,[4,10,13,19,22,28,34],[110,110,330,330,150,150,215],{...opt,easing:smooth});
  const poolY=interpolate(f,[4,10,13,19,22,28,34],[200,200,410,410,610,610,371.5],{...opt,easing:smooth});
  const pulse=interpolate(f,[34,38,44],[0,.06,0],opt);
  const beam1=f>=68&&f<=82,beam2=f>=88&&f<=108;
  const progress=beam1?ramp(f,68,14,Easing.linear):ramp(f,88,20,Easing.linear);
  return <Stage>
    <PageCam src="captures/uniserve-home.png" pageW={430} pageH={950} keys={keys} bg="transparent" ease={smooth}>
      <svg width="430" height="950" style={{position:'absolute',left:0,top:0,transform:'translateZ(1px)'}}><defs><filter id="pool-soft"><feGaussianBlur stdDeviation="24"/></filter><mask id="home-pool"><rect width="430" height="950" fill="white"/><ellipse cx={poolX} cy={poolY} rx={100*(1+pulse)} ry={135*(1+pulse)} fill="black" filter="url(#pool-soft)" opacity={1-cardLight}/><rect x={card.x-8} y={card.y-8} width={card.w+16} height={card.h+16} rx="35" fill="black" opacity={cardLight} filter="url(#pool-soft)"/></mask></defs><rect width="430" height="950" fill={T.ink} opacity={dark} mask="url(#home-pool)"/></svg>
      <div style={{position:'absolute',left:card.x,top:card.y,width:card.w,height:card.h,borderRadius:30,background:T.ink,border:'1px solid #AAA19655',opacity:cardLight,transform:'translateZ(1.5px)'}}/>
      <div style={{position:'absolute',left:card.x,top:card.y,width:card.w,height:card.h,transform:`translateZ(${z+2}px)`,transformStyle:'preserve-3d'}}>
        <div style={{position:'absolute',inset:0,borderRadius:30,overflow:'hidden',opacity:cardLight,boxShadow:`${-10*lift}px ${10*lift}px ${12+12*lift}px #0005,${-36*lift}px ${48*lift}px ${90*lift}px #0006`}}><Img src={staticFile('captures/cut-home-today.png')} style={{width:'100%',height:'100%'}}/></div>
        {(beam1||beam2)&&<svg width={card.w} height={card.h} style={{position:'absolute',inset:0,overflow:'hidden',borderRadius:30,opacity:beam1?1:.62}}><rect x="1.5" y="1.5" width={card.w-3} height={card.h-3} rx="29" fill="none" stroke={T.paper} strokeWidth={beam1?2.5:1.75} pathLength="1" strokeDasharray=".16 1" strokeDashoffset={-progress}/></svg>}
      </div>
    </PageCam>
    <Editorial number="01 / YOUR CAMPUS DAY" headline={headline} caption={caption}/>
    <div style={{position:'absolute',left:980,top:0,width:840,height:660,clipPath:'polygon(70% 0,90% 0,85% 95%,20% 95%)',background:'linear-gradient(180deg,#F2EEE616,transparent)',filter:'blur(28px)',mixBlendMode:'screen',opacity:1-.45*ramp(f,40,18)}}/>
  </Stage>;
};

export const BookingScene:React.FC<SceneProps>=({headline='A space for\nyour next idea.',caption='Browse rooms. Choose your time.'})=><Stage><Editorial number="02 / ROOM BOOKING" headline={headline} caption={caption}/><Phone src="uniserve-booking" second="uniserve-availability" switchAt={58} variant="wipe"/><RoomPreview/></Stage>;
const RoomPreview:React.FC=()=>{const f=useCurrentFrame(),p=ramp(f,76,32,smooth);return <div style={{position:'absolute',left:950,top:530,width:640,height:124,borderRadius:24,overflow:'hidden',border:'1px solid #8D807155',opacity:p,transform:`translateX(${60*(1-p)}px)`,boxShadow:'0 28px 65px #0008'}}><Img src={staticFile('captures/cut-room.png')} style={{width:'100%',height:'100%'}}/></div>;};

export const ScheduleScene:React.FC<SceneProps>=({headline='Know what\ncomes next.',caption='Your classes, dates and rooms.'})=><Stage><Editorial number="03 / CLASS SCHEDULE" headline={headline} caption={caption}/><Phone src="uniserve-schedule" second="uniserve-calendar" switchAt={66} variant="expand"/></Stage>;

export const CheckinScene:React.FC<SceneProps>=({headline='One code.\nCheck in to class.',caption='Share a QR code. Keep the session ready.'})=>{const f=useCurrentFrame(),p=ramp(f,18,34,smooth);return <Stage><Editorial number="04 / CLASS CHECK-IN" headline={headline} caption={caption}/><Phone src="teacher-code"/><svg width="430" height="950" style={{position:'absolute',left:1240,top:47,opacity:p*(1-ramp(f,100,16)),pointerEvents:'none'}}><rect x="75" y="320" width="282" height="282" rx="12" fill="none" stroke={T.paper} strokeWidth="2" strokeDasharray="36 105"/><path d={`M85 ${350+ramp(f,28,52,smooth)*230}H347`} stroke={T.paper} strokeWidth="1.5" opacity=".7"/></svg></Stage>;};

const StudentCloseup:React.FC=()=>{const f=useCurrentFrame(),p=ramp(f,30,16,smooth)*(1-ramp(f,92,12,smooth));return <div style={{position:'absolute',left:930,top:315,width:930,height:646,borderRadius:24,overflow:'hidden',boxShadow:'0 35px 90px #0009',opacity:p,transform:`translateY(${35*(1-p)}px)`}}><Img src={staticFile('captures/cut-student.png')} style={{width:'100%',height:'100%'}}/></div>;};
const CorrectionCloseup:React.FC=()=>{const f=useCurrentFrame(),p=ramp(f,78,12,smooth),pan=535*ramp(f,120,25,smooth);return <div style={{position:'absolute',left:930,top:260,width:930,height:735,borderRadius:28,overflow:'hidden',boxShadow:'0 30px 90px #0009',opacity:p,background:T.surface}}><Img src={staticFile('captures/cut-correction.png')} style={{width:930,height:'auto',transform:`translateY(${-pan}px)`}}/></div>;};
export const AttendanceScene:React.FC<SceneProps>=({headline='Attendance,\nwith a clear record.',caption='Review status, reported IP and corrections.'})=><Stage><Editorial number="05 / TEACHER WORKSPACE" headline={headline} caption={caption}/><Phone src="teacher-report"/><StudentCloseup/><CorrectionCloseup/></Stage>;

export const ChatScene:React.FC<SceneProps>=({headline='Keep the\nconversation moving.',caption='Community chat. Private student support.'})=><Stage><Editorial number="06 / MESSAGES" headline={headline} caption={caption}/><Phone src="uniserve-inbox" second="uniserve-private-chat" switchAt={56}/></Stage>;

export const SupportScene:React.FC<SceneProps>=({headline='Report it.\nKeep campus working.',caption='A location, a description and a photo.'})=><Stage><Editorial number="07 / CAMPUS SUPPORT" headline={headline} caption={caption}/><Phone src="uniserve-maintenance"/></Stage>;

export const AnnouncementScene:React.FC<SceneProps>=({headline='Campus updates,\neasy to follow.',caption='Read important news from your campus team.'})=><Stage><Editorial number="08 / ANNOUNCEMENTS" headline={headline} caption={caption}/><Phone src="uniserve-announcements" second="uniserve-announcement-detail" switchAt={42} variant="scale"/></Stage>;

export const ThemeScene:React.FC<SceneProps>=({headline='Three ways to\nfeel at home.',caption='UniServe. Light. Dark.'})=>{
  const f=useCurrentFrame(),q=ramp(f,14,64,Easing.bezier(.3,0,.35,1)),p=mix(1500,-480,q),tan=Math.tan(Math.PI/12),z=mix(1.22,1,ramp(f,10,30,smooth));
  const world=(light:boolean)=><Stage light={light} showDemo={false}><AbsoluteFill style={{transform:`scale(${1/z})`,transformOrigin:'1580px 690px'}}><Editorial number="09 / APPEARANCE" headline={headline} caption={caption} light={light}/></AbsoluteFill><Phone src={light?'light-account':'dark-account'} light={light} settled/></Stage>;
  return <AbsoluteFill style={{background:T.ink,overflow:'hidden'}}><div style={{position:'absolute',width:1920,height:1080,transform:`scale(${z})`,transformOrigin:'1580px 690px'}}>
    {f<80&&world(true)}
    {f>=14&&<AbsoluteFill style={{clipPath:f>=80?undefined:`polygon(${p-400*tan}px -400px,2400px -400px,2400px 1500px,${p+1500*tan}px 1500px)`}}>{world(false)}</AbsoluteFill>}
    {f>=14&&f<80&&<div style={{position:'absolute',left:p+540*tan,top:-560,width:3,height:2200,transform:'rotate(-15deg)',background:T.paper,boxShadow:'0 0 12px 2px #F2EEE666',opacity:1-ramp(f,78,2)}}/>}
    {f<25&&<div style={{position:'absolute',left:1592,top:679,width:38,height:38,borderRadius:30,border:'3px solid #B45130',opacity:ramp(f,0,8)*(1-ramp(f,18,7)),transform:`scale(${1-.16*ramp(f,8,4)})`}}/>}
  </div><div style={{position:'absolute',left:104,bottom:35,fontSize:32,color:f<48?'#6B665C':T.muted,opacity:.7}}>Demonstration data</div></AbsoluteFill>;
};

const reps=[
  {file:'home-today',x:235,y:160,w:480,h:260,dx:-500,dy:-150,r:-4},
  {file:'room',x:1460,y:170,w:500,h:96,dx:500,dy:-100,r:3},
  {file:'schedule',x:240,y:825,w:520,h:120,dx:-500,dy:300,r:3},
  {file:'qr',x:1610,y:730,w:290,h:290,dx:500,dy:250,r:-3},
  {file:'report',x:1670,y:440,w:430,h:287,dx:500,dy:0,r:4},
  {file:'messages',x:240,y:485,w:400,h:390,dx:-500,dy:0,r:-3},
  {file:'maintenance',x:720,y:920,w:350,h:240,dx:0,dy:500,r:-2},
  {file:'announcement',x:1190,y:910,w:420,h:245,dx:200,dy:500,r:2},
  {file:'services',x:965,y:115,w:500,h:270,dx:0,dy:-400,r:1},
];
export const Finale:React.FC<SceneProps>=({headline='UniServe',caption='Your campus. Connected.',duration=180})=>{
  const f=useCurrentFrame(),crane=ramp(f,0,40,smooth),recede=ramp(f,42,8),finish=ramp(f,duration-8,7,smooth);
  return <Stage showDemo={false}><AbsoluteFill style={{transform:`perspective(1400px) rotateX(${4*(1-crane)}deg) scale(${1.06-.06*crane})`,opacity:1-finish}}>
    {reps.map((el,i)=>{const cue=4+3*i,t=ramp(f,cue,12,Easing.bezier(.34,1.4,.44,1)),air=Math.max(0,1-t),land=interpolate(f,[cue+9,cue+12,cue+16],[0,1,0],opt);return <div key={el.file} style={{position:'absolute',left:el.x-el.w/2,top:el.y-el.h/2,width:el.w,height:el.h,borderRadius:20,overflow:'hidden',border:'1px solid #AAA19644',opacity:ramp(f,cue,3)*(1-.12*recede),transform:`translate(${el.dx*(1-t)}px,${el.dy*(1-t)}px) rotate(${el.r*(2-t)}deg) scale(${1.12-.12*t}) scaleY(${1-.015*land})`,filter:`blur(${Math.min(18,air*18)}px) brightness(${1-.25*recede}) saturate(${1-.08*recede})`,boxShadow:`0 ${10+26*air}px ${24+46*air}px #0006`}}><Img src={staticFile(`captures/cut-${el.file}.png`)} style={{width:'100%',height:'100%',objectFit:'cover',objectPosition:'top'}}/></div>;})}
    <AbsoluteFill style={{background:'radial-gradient(ellipse at center,#0E0D0C 0%,#0E0D0CEE 22%,#0E0D0C00 68%)',opacity:recede}}/>
    <AbsoluteFill style={{background:'radial-gradient(ellipse 600px 320px at center,#DDD4C830,transparent 75%)',opacity:ramp(f,42,8)*.6}}/>
    {Array.from({length:20},(_,i)=><div key={i} style={{position:'absolute',left:(i*439+137)%1920,top:((i*613+271-f*(.3+i%5*.11))%1080+1080)%1080,width:2.4+i%3*.9,height:2.4+i%3*.9,borderRadius:9,background:T.paper,opacity:(.12+i%4*.05)*ramp(f,18,20)}}/>)}
    <div style={{position:'absolute',left:410,top:410,width:1100,textAlign:'center'}}>
      <div style={{display:'flex',alignItems:'center',justifyContent:'center',gap:30}}><div style={{width:145,height:145,borderRadius:30,background:T.paper,opacity:ramp(f,38,8),transform:`translateY(${28*(1-ramp(f,38,8))}px)`}}><Img src={staticFile('mark.png')} style={{width:'100%',height:'100%',objectFit:'contain'}}/></div><div style={{fontFamily:'Newsreader',fontSize:142,letterSpacing:-3,display:'flex'}}>{headline.split('').map((c,i)=>{const t=ramp(f,Math.round(42+i*1.8),8,Easing.bezier(.2,.75,.3,1));return <span key={i} style={{display:'inline-block',opacity:t,filter:`blur(${8*(1-t)}px)`,transform:`translateY(${28*(1-t)}px) scale(${1.35-.35*t})`}}>{c}</span>;})}</div></div>
      <div style={{margin:'35px auto 32px',height:1,width:750*ramp(f,58,12),background:T.muted}}/>
      <div style={{fontSize:60,color:'#CCC3B7',opacity:ramp(f,68,12)}}>{caption}</div>
    </div>
  </AbsoluteFill></Stage>;
};

export const SHOTS=[
  {id:'brand',label:'Brand opening',from:0,duration:120,component:BrandOpen,headline:'UniServe',caption:'Campus, considered.'},
  {id:'home',label:'Your campus day',from:120,duration:180,component:HomeFocus,headline:'Your day,\nin focus.',caption:'Classes, spaces and campus updates.'},
  {id:'booking',label:'Room booking',from:300,duration:180,component:BookingScene,headline:'A space for\nyour next idea.',caption:'Browse rooms. Choose your time.'},
  {id:'schedule',label:'Class schedule',from:480,duration:150,component:ScheduleScene,headline:'Know what\ncomes next.',caption:'Your classes, dates and rooms.'},
  {id:'checkin',label:'Class check-in',from:630,duration:150,component:CheckinScene,headline:'One code.\nCheck in to class.',caption:'Share a QR code. Keep the session ready.'},
  {id:'attendance',label:'Teacher attendance',from:780,duration:180,component:AttendanceScene,headline:'Attendance,\nwith a clear record.',caption:'Review status, reported IP and corrections.'},
  {id:'chat',label:'Messages and support',from:960,duration:150,component:ChatScene,headline:'Keep the\nconversation moving.',caption:'Community chat. Private student support.'},
  {id:'support',label:'Maintenance reporting',from:1110,duration:120,component:SupportScene,headline:'Report it.\nKeep campus working.',caption:'A location, a description and a photo.'},
  {id:'announcement',label:'Campus announcements',from:1230,duration:120,component:AnnouncementScene,headline:'Campus updates,\neasy to follow.',caption:'Read important news from your campus team.'},
  {id:'themes',label:'Appearance',from:1350,duration:150,component:ThemeScene,headline:'Three ways to\nfeel at home.',caption:'UniServe. Light. Dark.'},
  {id:'finale',label:'UniServe launch lockup',from:1500,duration:180,component:Finale,headline:'UniServe',caption:'Your campus. Connected.'},
];

export const Film:React.FC=()=> <AbsoluteFill style={{background:T.ink}}>{SHOTS.map(s=><Sequence key={s.id} from={s.from} durationInFrames={s.duration}><s.component headline={s.headline} caption={s.caption} duration={s.duration}/></Sequence>)}</AbsoluteFill>;
