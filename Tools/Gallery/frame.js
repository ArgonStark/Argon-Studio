// Frame recipes for the example gallery. Coordinates are local to a 640×360 frame.
// No remote images, audio elements, random network data or user files.
(()=> {
const canvas=document.querySelector('canvas'),g=canvas.getContext('2d',{alpha:false})
const W=640,H=360,ink='#101621',white='#fcf7e9',mint='#88f2bf',gold='#ffbd59',blue='#91bfff',red='#fc7453',tau=Math.PI*2
const min=Math.min,max=Math.max,sin=Math.sin,cos=Math.cos,abs=Math.abs,pi=Math.PI
const clamp=x=>min(1,max(0,x)),smooth=x=>clamp(x)**2*(3-2*clamp(x)),out=x=>1-(1-clamp(x))**3
const interp=(a,b,t)=>a+(b-a)*t
const salt=n=>{let y=sin(n*1457+19)*54938.2324;return y-Math.floor(y)}
const tag=(name,n)=>name+'-'+String(n+1).padStart(2,'0')
const art=n=>tag('art',n-1),story=n=>tag('story',n-1),env=n=>tag('env',n-1),shot=n=>tag('shot',n-1)
const clear=color=>box(0,0,W,H,color)
function box(x,y,w,h,c,r=0){g.fillStyle=c;if(r){g.beginPath();g.roundRect(x,y,w,h,r);g.fill()}else g.fillRect(x,y,w,h)}
function outline(x,y,w,h,c,r=0,size=1.5){g.strokeStyle=c;g.lineWidth=size;g.beginPath();g.roundRect(x,y,w,h,r);g.stroke()}
function circle(x,y,r,c){if(r<=0)return;g.beginPath();g.arc(x,y,r,0,tau);g.fillStyle=c;g.fill()}
function line(x,y,x2,y2,c=white,w=2){g.beginPath();g.moveTo(x,y);g.lineTo(x2,y2);g.lineWidth=w;g.strokeStyle=c;g.stroke()}
function ring(x,y,r,c,w=2,end=tau){if(r<=0)return;g.beginPath();g.arc(x,y,r,-pi/2,end-pi/2);g.strokeStyle=c;g.lineWidth=w;g.stroke()}
function poly(pts,c){g.beginPath();pts.forEach(([x,y],i)=>i?g.lineTo(x,y):g.moveTo(x,y));g.closePath();g.fillStyle=c;g.fill()}
function guard(fn){g.save();fn();g.restore()}
function opacity(a,fn){guard(()=>{g.globalAlpha*=clamp(a);fn()})}
function clip(x,y,w,h,fn,r=0){guard(()=>{g.beginPath();g.roundRect(x,y,w,h,r);g.clip();fn()})}
function font(fs,bold=700,fam='Arial'){g.font=bold+' '+fs+'px '+fam+',Tahoma,sans-serif'}
function text(s,x,y,fs,c=white,align='center',bold=700,m=592,fam='Arial'){
  g.save();g.textBaseline='middle';g.textAlign=align;g.direction=/[\u0600-\u06ff]/.test(s)?'rtl':'ltr'
  font(fs,bold,fam);g.fillStyle=c;g.fillText(s,x,y,m);g.restore()
}
function block(s,x,y,w,fs,c=white,align='center',weight=700,limit=3,family='Arial'){
  let rows
  do {
    font(fs,weight,family);rows=['']
    for (const word of s.split(/\s+/)){
      let a=rows.length-1,k=(rows[a]+' '+word).trim()
      if(rows[a] && g.measureText(k).width>w)rows.push(word);else rows[a]=k
    }
    if(rows.length<=limit)break
    fs-=1
  }while(fs>12)
  rows.forEach((v,i)=>text(v,x,y+(i-(rows.length-1)/2)*fs*1.24,fs,c,align,weight,w,family))
}
function pic(key,x=0,y=0,w=W,h=H,fit=false){
  let p=window.photos[key]
  if(!p)throw Error('Unknown plate '+key)
  let f=(fit?min:max)(w/p.width,h/p.height),a=f*p.width,b=f*p.height
  clip(x,y,w,h,()=>g.drawImage(p,x+(w-a)/2,y+(h-b)/2,a,b))
}
function shade(strength=0.92,h=H){
  const gr=g.createLinearGradient(0,0,0,h);gr.addColorStop(0,'#00000003');gr.addColorStop(.45,'#00000014')
  gr.addColorStop(1,'rgba(3,7,14,'+strength+')');box(0,0,W,h,gr)
}
function titleBar(name,x,y,accent=mint,bg=ink,size=17){
  font(size,700);let width=min(559,g.measureText(name).width)+32
  box(x,y,width,36,bg,9);text(name,x+16,y+18,size,accent,'left',700,width-32)
}
function check(x,y,c=mint){line(x-8,y,x-2,y+6,c,3);line(x-2,y+6,x+9,y-7,c,3)}
function grid(c='#ffffff13',gap=32){for(let x=0;x<W;x+=gap)line(x,0,x,H,c,1);for(let y=0;y<H;y+=gap)line(0,y,W,y,c,1)}
function photoCut(a,b,t,kind='cut'){
  let q=smooth((t-.32)/.36)
  pic(a)
  if(kind==='cut') {if(t>.5)pic(b)}
  if(kind==='fade'){if(t>.5)pic(b);opacity(1-abs(q-.5)*2,()=>clear('#06060a'))}
  if(kind==='white'){if(t>.5)pic(b);opacity((1-abs(q-.5)*2)*.75,()=>clear('#f5e1bc'))}
  if(kind==='dissolve')opacity(q,()=>pic(b))
  if(kind==='wipe'){clip(640-q*640,0,q*640,H,()=>pic(b));if(q>0&&q<1)line(640-q*640,0,640-q*640,H,white,3)}
  if(kind==='slide'){pic(a,-q*640,0,W,H);pic(b,W-q*640,0,W,H)}
  if(kind==='iris'){guard(()=>{g.beginPath();g.arc(320,180,q*378,0,tau);g.clip();pic(b)});ring(320,180,q*378,white,3)}
}
function dots(t,n=68,c=gold) {
  for(let i=0;i<n;i++){
    const a=salt(i),b=salt(i+300),v=salt(i+830),u=(b-t*(.12+v*.64)+2)%1;
    opacity((.35+v*.54)*sin(pi*u),()=>circle(a*W+24*sin(7*u+i),u*H,0.7+v*3.5,c))
  }
}
function chart(t,n,lineOnly=false) {
  const val=[.36,.51,.43,.57,.28,.71,.48,.76,.71,1]
  const col=[mint,gold,blue,red][n%4]
  for(let j=0;j<4;j++)line(48,268-52*j,590,268-52*j,'#ffffff23',1)
  let old=null
  for(let i=0;i<10;i++){
    const value=.38*salt(i*31+n+2)+.61*val[i], x=71+i*55
    let y=268-(value*190*out((t-i*.027)*3.5))
    if(!lineOnly)box(x-13,y,26,270-y,i===9?col:'#6486a6',5)
    else {if(old)line(...old,x,y,col,4);circle(x,y,5,col);old=[x,y]}
  }
  text('01',47,299,15,'#acb6c0','left',600,50,'Menlo');text('10',586,299,15,'#acb6c0','right',600,50,'Menlo')
}
function stillStudy(r,n,t,poster) {
  const cat=r.category, group=({'Art styles':'art','Animation':'anim','Characters':'character','Environments':'env','Cinematography':'shot','Lighting':'light','Composition':'comp'})[cat]
  let key=tag(group,n)
  if(cat==='Characters') {clear('#eaddc7');pic(key,0,0,W,H,true)}
  else pic(key)
  if (poster) return
  let v=sin(pi*clamp((t-.08)*1.25))
  if(cat==='Composition'||cat==='Cinematography'){
    opacity(v*.9,()=>{
      if(n===0||n===2||cat==='Cinematography'){
        for(let j=1;j<=2;j++){line(0,j*120,W,j*120,'#ffffffc0',1.6);line(W*j/3,0,W*j/3,H,'#ffffffc0',1.6)}
        if(cat==='Composition')circle(W/3,120,6,mint)
      } else if(n===1)line(320,10,320,350,mint,3)
      else if(n===3){line(0,350,320,156,mint,3);line(640,350,320,156,mint,3)}
      else if(n===6)line(0,351,640,18,mint,3)
      else if(n===7) {line(174,255,320,80,mint,2);line(320,80,463,251,mint,2);line(463,251,174,255,mint,2)}
      else if(n===9){outline(219,10,202,340,mint,6,2);outline(156,16,328,328,'#ffffffaa',6,2)}
      else if(n===10){text('Bitter',36,112,64,white,'left',800);text('& sweet.',36,177,64,white,'left',800)}
      else if(n===11){text('اولین فنجان',589,150,47,white,'right');text('یک مکث کوتاه',589,208,28,mint,'right')}
      else {outline(42,27,556,306,'#ffffffb0',0,2);ring(320,180,38,mint,2)}
    })
  } else if(cat==='Lighting'){
    let x=[125,59,127,100,320,531,525,115,58,510,138,490][n]
    opacity(v,()=>{ring(x,64,14,white,2);circle(x,64,6,gold);line(x,82,interp(x,321,v),82+77*v,white,2)})
  } else if(cat==='Animation'){
    const steps=[16,8,24,10,6,12,12,10,20,10,15,9][n]
    opacity(v,()=>{for(let i=0;i<steps;i++){let x=23+i*592/steps;box(x,328,590/steps-3,9,t>i/steps?mint:'#22262e',2)}})
  }
  if(t>.61) opacity(smooth((t-.61)/.09)*(1-smooth((t-.91)/.09)),()=>{shade(.88);text(r.example.title,31,254,18,mint,'left',700,569);block(r.example.beats[1],31,301,568,26,white,'left',700,2)})
}
function edit(r,n,t) {
  const visuals=[
    ['sample6','sample6','sample1'],['sample0',shot(4),story(11)],['sample2',env(2),'sample1'],
    ['sample1','sample1','sample6'],['sample3',shot(8),shot(6)],['sample4',env(2),'sample4'],['sample5','sample0','sample5'],
    [shot(2),shot(3),shot(2)],[story(1),story(5),story(8)],[story(6),art(7),shot(2)],
    [story(2),art(10),story(2)],[tag('comp',9),art(10),tag('comp',9)],[story(11),env(5),story(4)],
    [art(7),shot(6),shot(8)],[art(1),shot(7),env(12)],[story(5),art(8),story(5)],
    [shot(5),shot(3),shot(3)],[story(3),story(6),story(6)],[shot(4),shot(1),shot(4)],
    [story(12),story(1),story(8)],[shot(2),shot(8),shot(3)],[story(9),story(5),story(4)],
    [shot(1),shot(9),shot(4)],['sample3','sample6','sample0']
  ]
  if(n>=24){photoCut(env(3),env(2),t,['cut','fade','white','wipe','slide','dissolve'][n-24]);return}
  const picks=visuals[n], idx=t<.34?0:t<(n===16?.42:.69)?1:2
  if(n===17||n===21||n===8){
    const k=n===21?3:2
    for(let i=0;i<k;i++)pic(picks[i],i*W/k,0,W/k-2,H)
    box(0,347,t*W,5,mint)
  }else{
    if(n<7 && t<.63)pic(picks[0])
    else pic(picks[idx])
    if(n<7){opacity(.95*sin(pi*t),()=>{for(let j=0;j<5;j++)box(36+j*43,305,42,14,r.colors[j],2)})}
    if(n===4){g.fillStyle='#d3873550';g.fillRect(0,0,W,H);for(let j=0;j<13;j++)line(j*55+12,0,j*55+12,360,'#23170a14',1)}
    if(n===13){let x=130+385*smooth(t),y=105+70*sin(t*pi);ring(x,y,29,mint,3);circle(x,y,9,white)}
    if(n===9||n===10){opacity(smooth((t-.25)*5),()=>{ring(327,161,52,white,2);line(364,124,437,69,mint,2);line(437,69,578,69,mint,2)})}
    if(n===11){box(0,0,W,32,ink);box(0,328,W,32,ink)}
    if(n===15){line(60,296+14*sin(tau*t),107+172*t,296+14*sin(tau*t),gold,5)}
    if(n===16&&t>.45)titleBar('…',55,221,mint,ink,26)
    if(n===23){clear('#00000018');text(['01','02','03'][idx],42,299,63,white,'left',800)}
    if(n===18)ring(320,180,143,white,4,t*tau)
  }
}
function palette(r,n,t) {
  let p=window.photos['light-01']
  pic('light-01')
  const img=g.getImageData(0,0,640,360), px=img.data
  let colors=r.colors.map(v=>[1,3,5].map(i=>parseInt(v.slice(i,i+2),16)))
  let table=Array.from({length:256},(_,j)=>{let u=j*4/255, k=min(3,Math.floor(u));return colors[k].map((v,c)=>interp(v,colors[k+1][c],u-k))})
  let boundary=Math.round(W*(1-smooth(t/.74)))
  for(let y=0;y<H;y++) for(let x=boundary;x<W;x++){let i=(y*W+x)*4,l=(px[i]*54+px[i+1]*183+px[i+2]*19+128)>>8
    let c=table[l];px[i]=.26*px[i]+.74*c[0];px[i+1]=.26*px[i+1]+.74*c[1];px[i+2]=.26*px[i+2]+.74*c[2]}
  g.putImageData(img,0,0);if(boundary>0&&boundary<W)line(boundary,0,boundary,360,white,2)
  for(let i=0;i<5;i++)box(26+i*118,305,117,32,r.colors[i],5)
}


// Geometric set rendered through a perspective camera. Changes in focal length
// are independent of camera translation for the dolly zoom example.
function lens(name,t) {
  const z=smooth(t), phase=2*z-1
  let eye=[0,1.46,-6.8], target=[0,1.2,0], focal=506
  if(['native-push','push','cam-dolly'].includes(name))eye[2]+=z*3.1
  if(['native-pull','cam-retreat'].includes(name))eye[2]+=3.1-z*3.1
  if(['native-left','native-right','cam-pan'].includes(name))target[0]=(name==='native-left'?-1:1)*phase*2
  if(name==='native-up'||name==='cam-jib'){eye[1]=.67+z*4;target[1]=.7+1.4*z}
  if(['cam-tilt','native-down'].includes(name))target[1]=2.6-2.5*z
  if(['cam-track','slide'].includes(name))eye[0]=target[0]=phase*1.98
  if(['orbit','cam-arc'].includes(name)){eye[0]=6.8*sin(.84*phase);eye[2]=-6.8*cos(.84*phase)}
  if(name==='cam-dollyzoom'){eye[2]=-9+5.2*z;focal=-eye[2]*75}
  if(name==='cam-hand'){eye[0]=.3*phase;target[0]=sin(t*28)*.045+sin(t*9)*.13;target[1]+=sin(t*19)*.05}
  if(name==='cam-lead'){eye[2]=-6.4+3.4*z;target[2]=z*3.4}
  const yaw=Math.atan2(target[0]-eye[0],target[2]-eye[2])
  const pitch=Math.atan2(target[1]-eye[1],Math.hypot(target[0]-eye[0],target[2]-eye[2]))
  const roll=name==='cam-roll'?.26*phase:0
  function project(a,b,c){
    let x=a-eye[0],y=b-eye[1],k=c-eye[2]
    const forward=k*cos(yaw)+x*sin(yaw),dx=x*cos(yaw)-k*sin(yaw)
    const depth=forward*cos(pitch)+y*sin(pitch),dy=y*cos(pitch)-forward*sin(pitch)
    const s=focal/max(.03,depth)
    return [320+s*(dx*cos(roll)-dy*sin(roll)),180-s*(dy*cos(roll)+dx*sin(roll)),s,depth]
  }
  const sky=g.createLinearGradient(0,-20,0,350)
  sky.addColorStop(0,'#6db2bb');sky.addColorStop(.65,'#ffdeb3');sky.addColorStop(1,'#e99c7a');clear(sky)
  const sun=project(6,4,15);circle(...sun.slice(0,2),72,'#fff6cd')
  const horizon=project(0,0,300)
  poly([[-80,horizon[1]+400*sin(roll)],[720,horizon[1]-400*sin(roll)],[720,440],[-80,440]],'#f5bf92')
  const floorline=(a,b,c,d)=>{const p=project(a,0,b),q=project(c,0,d);line(p[0],p[1],q[0],q[1],'#a45b3d42',1)}
  for(let k=-12;k<=12;k++)floorline(k,-4,k,30)
  for(let k=-4;k<17;k++)floorline(-12,k,12,k)
  let shapes=[]
  function cube(x,y,z,w,h,d,colors){
    const v=[[x,y,z],[x+w,y,z],[x+w,y+h,z],[x,y+h,z],[x,y,z+d],[x+w,y,z+d],[x+w,y+h,z+d],[x,y+h,z+d]]
    const face=(indices,c)=>{const pts=indices.map(i=>project(...v[i])); if(pts.every(p=>p[3]>.25))shapes.push({d:pts.reduce((s,p)=>s+p[3],0)/4,fn:()=>poly(pts,c)})}
    if(eye[0]>x+w)face([1,5,6,2],colors[1])
    if(eye[0]<x)face([0,4,7,3],colors[1])
    if(eye[1]>y+h)face([3,2,6,7],colors[2])
    if(eye[2]<z)face([0,1,2,3],colors[0])
    if(eye[2]>z+d)face([4,5,6,7],colors[0])
  }
  const coral=['#cf603d','#a03f31','#fbb485'],teal=['#20565a','#123a43','#5c9891'],ivory=['#ffe5c3','#c78260','#fffce1']
  for (let k=0;k<12;k++){
    let x=-14+2.5*k
    cube(x,0,9+salt(k)*3,1.4+salt(k)*3,1+salt(k+50)*4,2, k%2?coral:ivory)
  }
  for(let k=0;k<5;k++){cube(-3.7,0,k*2-1,.56,3.4,.56,teal);cube(2.98,0,k*2-1,.56,3.4,.56,coral)}
  const centerZ=name==='cam-lead'?3.4*z:0
  cube(-.8,0,centerZ-.8,1.6,.72,1.6,ivory)
  const ball=project(name==='cam-locked'?phase*1.6:0,1.48+.055*sin(t*tau),centerZ)
  shapes.push({d:ball[3]-.65,fn:()=>{
    const [x,y,s]=ball,r=.69*s
    let grad=g.createRadialGradient(x+.33*r,y-.53*r,0,x,y,r*1.12)
    grad.addColorStop(0,'#ffda86');grad.addColorStop(.42,'#ff754a');grad.addColorStop(.84,'#c53925');grad.addColorStop(1,'#7c3028')
    circle(x,y,r,grad)
  }})
  shapes.sort((a,b)=>b.d-a.d).forEach(o=>o.fn())
  for(let [x,y,dx,dy] of [[29,24,1,1],[611,24,-1,1],[29,336,1,-1],[611,336,-1,-1]]){
    line(x,y,x+dx*24,y,white,2);line(x,y,x,y+dy*24,white,2)
  }
}
function motion(r,n,t){
  const k=r.id,z=smooth(t),a=t*tau
  if(k==='push'){pic(shot(3));const v=90+110*z;outline(v,34+55*z,640-2*v,286-132*z,white,5,2);titleBar('OPTICAL AXIS',30,306);return}
  if(n<7||['slide','orbit'].includes(k)){lens(k,t);titleBar(r.title,57,279,mint,'#152129de',16);return}
  if(k==='wipe'||k==='water') {
    if(k==='wipe'){photoCut(env(4),env(1),t,'wipe');box(735-850*smooth((t-.32)/.36),0,107,H,'#194e49')}
    else {
      pic(story(10));guard(()=>{g.beginPath();g.moveTo(0,H);for(let x=0;x<=640;x+=5)g.lineTo(x,420-500*z+35*sin(.022*x+a*2));g.lineTo(W,H);g.closePath();g.clip();pic(env(7))})
    }
    return
  }
  if(k==='rack-focus'){
    const m=smooth((t-.25)/.5)
    guard(()=>{g.filter='blur('+(m*7).toFixed(2)+'px)';pic(shot(12),-12,-12,664,384)})
    guard(()=>{g.filter='blur('+((1-m)*8).toFixed(2)+'px)';clip(0,0,285,360,()=>pic(shot(4)))})
    outline(m>.48?45:404,84,184,188,mint,12,3);return
  }
  if(k==='timelapse'){pic(story(4));opacity(z*.75,()=>clear('#081a3b'));for(let j=0;j<92;j++)opacity(z*salt(j+2),()=>circle(salt(j)*640,193+salt(j+33)*119,2,gold));return}
  if(k==='split-screen'){photoCut(story(11),story(4),.33+.23*z,'wipe');return}
  if(k==='particles'){pic('sample5');shade();dots(t,172,white);return}
  if(k==='silhouette'){pic('light-06');opacity(smooth((t-.3)/.4),()=>pic('light-10'));return}
  if(k==='reduced-motion'){clear('#343a54');text('Light • Space • Time',320,180,48,white);opacity(z,()=>box(140,234,360,3,mint));return}
  if(k==='flip'){photoCut(art(2),art(6),t,'wipe');let x=W*(1-smooth((t-.32)/.36));if(x>0&&x<W)poly([[x,0],[x,360],[x+89,305],[x+54,0]],white);return}
  if(k==='title-track'){clear('#32486d');clip(54,85,540*out(t*1.86),190,()=>{text('OPEN',54,133,108,mint,'left',900);text('THE DOOR',54,232,86,white,'left',900)});return}
  if(k==='walk'||k==='lip-sync'){characterMotion(k,t);return}
  if(k==='camera-tracking'){lens('cam-locked',t);let x=320+(2*z-1)*119;ring(x,159,57,white,2);line(x+38,119,x+96,60,white);titleBar('OBJECT',x+80,38);return}
  clear(['#18344a','#55365c','#153b38'][n%3]);grid('#ffffff12',40)
  if(k==='diagram'||k==='map'){
    const curve=new Path2D('M 60 254 Q 132 52 245 162 T 429 192 T 586 73')
    g.strokeStyle='#d2dbea46';g.lineWidth=7;g.stroke(curve)
    guard(()=>{g.setLineDash([770*out(t*1.2),1000]);g.strokeStyle=mint;g.lineWidth=7;g.stroke(curve)})
    for(let [x,y]of [[60,254],[245,162],[429,192],[586,73]]){circle(x,y,12,white);circle(x,y,6,red)}
    text(k==='map'?'TEHRAN   /   QAZVIN':'FOLLOW THE PATH',39,45,18,white,'left',700,500,'Menlo');return
  }
  if(k==='counter'){ring(320,180,112,'#ffffff29',13);ring(320,180,112,mint,13,tau*out(t));text(String(Math.round(86*out(t)))+'%',320,181,73);return}
  if(k==='morph'){let p=(1-cos(a))*.5;g.save();g.translate(320,180);g.rotate(a/2);box(-94,-94,188,188,gold,10+83*p);box(-40,-40,80,80,ink,7+32*p);g.restore();return}
  if(k==='exploded'){
    for(let i=0;i<4;i++) {
      const y=238-(i*(11+37*sin(pi*t)))
      for(let j=0;j<9;j++)poly([[171,y+j],[318,y-47+j],[469,y+j],[318,y+47+j]],['#19333d','#2e6677','#c8794a','#b3d2c5'][i])
      poly([[171,y],[318,y-47],[469,y],[318,y+47]],['#61c3a5','#8caffb','#ffce82','#f0efd6'][i])
    } return
  }
  const progress=k==='ramp'?t*t*t:k==='stop-motion'?Math.floor(9*t)/9:t
  const x=k==='float'?320+21*sin(a):70+505*progress
  const y=k==='rebound'?264-197*abs(cos(2.35*pi*t))*Math.exp(-1.32*t):k==='float'?171+29*cos(a):165+53*sin(tau*progress)
  line(48,313,592,313,'#ffffff85',2)
  guard(()=>{g.translate(x,315);g.scale(1,.16);circle(0,0,24+y*.1,'#0308168f')})
  if(k==='ramp')for(let j=1;j<8;j++)opacity(.26-j*.026,()=>circle(x-j*9,y,36,white))
  circle(x,y,42,gold);circle(x-12,y-14,12,'#ffe6a6')
}
function characterMotion(k,t) {
  const walking=k==='walk'
  clear(walking?'#fee4c1':'#d7eee1')
  if(walking) {
    line(0,294,640,294,'#2f3940',3)
    const x=146+346*t,p=tau*2.35*t, y=188-5*cos(p*2)
    for (let i=0;i<2;i++){
      let phi=p+i*pi,u=sin(phi),v=max(0,cos(phi))
      let knee=[x+u*22+12+16*v,y+55-8*v], foot=[x+46*u,286-19*v]
      let col=i===0?'#253c53':'#4c6587'
      line(x,y,...knee,col,23);line(...knee,...foot,col,18);line(...foot,foot[0]+18,foot[1]+2,ink,13)
      let shoulder=[x+3,y-55],elbow=[x-23*u,y-21],wrist=[x-40*u+15,y+3-15*abs(u)]
      line(...shoulder,...elbow,i?'#cf562f':'#a64523',16);line(...elbow,...wrist,'#d77e58',14)
      if(i===0){box(x-25,y-78,50,92,red,20);circle(x+4,y-103,26,'#cb7655');circle(x-3,y-118,24,ink);circle(x+22,y-103,3,ink)}
    }
    return
  }
  const face='#e69462'
  for(let i=0;i<15;i++){const a=tau*i/15;circle(320+108*cos(a),172+120*sin(a),44,ink)}
  box(192,286,256,130,'#075b61',59);circle(320,173,112,face)
  for(let x of [280,360]){circle(x,149,15,white);circle(x+3,149,9,ink);line(x-14,119,x+14,115,ink,6)}
  line(314,172,306,191,'#b65138',4);line(306,191,325,191,'#b65138',4)
  const a=[0,.44,1,.33,0,.55,.9,.55,.23,0,.7,.9,.3,0][Math.floor(t*14)%14]
  guard(()=>{g.translate(320,226);g.scale(.8+.16*cos(t*16),.11+.85*a);circle(0,0,35,'#712332');clip(-32,0,64,35,()=>circle(0,36,20,'#ff9482'))})
}


function lower(t,label,role) {
  const x=28-385*(1-out(t*3.3))
  box(x,227,354,96,'#121823ef',9);box(x,227,7,96,mint,3)
  text(label,x+23,258,27,white,'left',750,314)
  text(role,x+23,295,16,mint,'left',550,314)
}
function typeCard(r,n,t) {
  const k=r.id,y=15*(1-out(t*4))
  if(k==='serif'||k==='quote'){
    pic(k==='quote'?art(1):env(12));clear('#0f152466')
    text(k==='quote'?'“':'III',317,80,52,white,'center',400,500,'Georgia')
    block(k==='quote'?'The river tells time in seasons.':'A sky full of dust',320,181+y,553,55,white,'center',400,2,'Georgia')
    line(256,282,384,282,gold,2);return
  }
  if(k==='lower-third'){pic(story(3));lower(t,'Sam Kia','FIELD RECORDIST');return}
  if(k==='mono'){pic(art(7));clear('#00103880');titleBar('FIG. 018   /   CAMERA',29,29,mint,ink,18);ring(426,167,42,gold,2);line(426,209,426,293,white);text('35 MM',420,310,22,white,'left',500,170,'Menlo');return}
  if(k==='fa-dialogue'){pic(shot(7));shade();block('این نما رو از کجا بگیریم؟',320,291+y,558,43);return}
  if(k==='fa-mixed'){pic(story(1));shade();text('برای بیرون لطفاً',320,244+y,42,white);text('To go, please.',320,294+y,31,mint);return}
  if(k==='fa-learning') {clear('#eedcc2');text('کدوم هجا رو می‌شنوی؟',320,83,31,ink);text('TA',297,172,77,red,'right',900);text('ble',298,172,77,ink,'left',700);line(193,217,290,217,red,7);text('table   /   میز',320,272,24,ink);return}
  if(k==='chapters'){clear('#272431');text('03',132,183,145,gold,'center',800);line(246,97,246,267,white,2);block('The long way home',277,175+y,318,46,white,'left');return}
  if(k==='contrast'){pic(story(9));box(84,224+y,472,74,ink,7);text('Watch the red coat.',320,262+y,43,white);return}
  if(k==='cover'){pic(story(5));clear('#0d14275c');text('ONE',38,122+y,109,white,'left',900);text('MORE',38,214+y,109,gold,'left',900);text('STEP',38,302+y,95,white,'left',900);return}
  clear(k==='fa-kinetic'?'#15494a':'#242044')
  const words=k==='fa-kinetic'?['همین','حالا','شروع کن']:['CUT','TO','COLOR']
  words.forEach((w,i)=>{let on=t>i*.15,hl=t*3>=i&&t*3<i+1
    opacity(on?1:.17,()=>text(w,320,85+i*93,hl?94:80,hl?gold:white,'center',900,537))})
}
function hook(r,n,t) {
  const subjects=[story(3),shot(3),story(1),art(5),shot(7),story(8),shot(2),shot(5),art(23),story(11),story(3),shot(8),art(21),env(6),'sample2','sample1',art(12),art(15),shot(6),story(4),story(8),env(1),art(19),story(9)]
  const id=Math.floor(n/2),fa=r.id.endsWith('-fa'),accent=[gold,mint,blue,'#ffafca'][id%4]
  pic(subjects[id]);clear('#07132544')
  const grad=g.createLinearGradient(0,0,0,H);grad.addColorStop(0,'#04090c36');grad.addColorStop(.62,'#080b12d0');grad.addColorStop(1,'#080b12ee');box(0,0,W,H,grad)
  const align=fa?'right':'left',x=fa?603:37
  const q=out(t*4)
  text(String(id+1).padStart(2,'0')+'   /   '+(fa?'FA':'EN'),x,57,18,accent,align,700,300,'Menlo')
  box(fa?603-90*q:x,105,90*q,5,accent)
  opacity(q,()=>block(r.title,x,215+30*(1-q),562,43,white,align,800,3))
  for(let i=0;i<3;i++)box(38+189*i,319,180,4,t*3>=i?accent:'#ffffff37',2)
}
function audioDiagram(r,n,t) {
  const music=r.category==='Music'
  if(music) {
    const ids=[5,11,1,7,2,3,8,10,6,0,1,3,0,5,4,6,8,5]
    const picks=['sample1',story(5),env(4),shot(6),story(7),shot(2),'sample6',story(7),story(2),story(9),story(4),story(11),shot(7),story(6),'sample3','sample0',story(9),env(12)]
    pic(picks[n]);clear('#0a0e17a6')
    const s=window.songs[ids[n]]
    const palette=[mint,gold,blue,'#f4b1cc'],c=palette[n%4]
    guard(()=>{g.translate(154,181);g.rotate(t*tau);circle(0,0,117,'#101217');for(let j=0;j<22;j++)ring(0,0,45+3*j,'#42464e',1)
      circle(0,0,40,c);circle(0,0,7,ink);circle(20,0,4,ink);for(let i=0;i<3;i++)ring(0,0,104-i*12,'#f9efce6e',6,.46)})
    if(n<5){
      text(['VERIFY USE','CHECK REGION','REVIEW LICENSE','CLEAN EXPORT','USAGE NOTES'][n],301,89,18,c,'left',700,301,'Menlo')
      block(['Audio Library','Commercial Music Library','Sound Collection','Music muted','Track clearance'][n],301,180,298,39,white,'left')
      text(['Attribution','Campaign','Placement','Picture + dialogue','Source and date'][n],301,280,21,c,'left',700,295)
    } else {
      text('TRACK IDEA',302,85,17,c,'left',700,275,'Menlo')
      block(s.title,302,155,295,36,white,'left',750,2)
      block(s.artist,302,233,296,19,c,'left',500,2)
      text('Use your own file',302,293,16,white,'left',500)
    }
    return
  }
  const pics=[env(4),env(6),shot(7),story(3),story(7),shot(3),env(12),shot(1),shot(2),env(7),'sample6',env(8),shot(8),art(7),story(8),shot(3)]
  pic(pics[n]);shade();box(0,201,W,159,'#0b1019e4')
  const labels=[['ROOM','CUT'],['DIALOGUE','NEW SHOT'],['OLD VOICE','PICTURE'],['VOICE','MUSIC'],['HIT','FLOOR'],['DOOR','FACE'],['SOUND','HOLD'],['NEAR','FAR'],['VOICE','PAUSE'],['LEFT','RIGHT'],['CLOSE','DISTANT'],['WIND','BIRDS'],['SPEECH','BED'],['TAP','REVEAL'],['VOICE A','VOICE B'],['LIPS','DIALOGUE']][n]
  const range=[[[0,1],[.45,.5]],[[.23,1],[.47,1]],[[0,.69],[.45,1]],[[.2,.68],[0,1]],[[.41,.55],[0,1]],[[.32,.45],[.51,.89]],[[0,.35],[.62,1]],[[.1,.5],[.55,.97]],[[0,.49],[.5,.87]],[[.09,.73],[.19,.82]],[[0,.28],[.45,.92]],[[0,1],[.35,.84]],[[.1,.92],[0,1]],[[.4,.44],[.43,.96]],[[0,.44],[.47,.98]],[[.17,.85],[.17,.85]]][n]
  for(let j=0;j<2;j++){
    let y=242+61*j,c=j?blue:mint
    text(labels[j],22,y,14,c,'left',700,93,'Menlo')
    box(125,y-21,480,42,'#252c39',6)
    for(let i=0;i<110;i++){
      const a=i/110
      let gain=(n===3&&j&&a>.2&&a<.68)?.24:(n===7?1-.7*a:1)
      let height=3+31*salt(i+j*110+n*34)*gain
      if(a>=range[j][0]&&a<=range[j][1])box(130+4.26*i,y-height/2,2.9,height,c,1)
    }
  }
  line(128+475*t,213,128+475*t,339,white,2)
}
function captions(r,n,t) {
  pic([shot(2),story(1),story(5),story(3),story(9),env(1),env(2),story(11),env(6),shot(7),story(7),art(5)][n]);shade()
  const y=271+20*(1-out(t*4))
  switch(n){
    case 0:box(88,y-35,464,70,'#051120c9',13);text('ماجرا از اینجا شروع شد.',320,y,37);break
    case 1:text('برای اینجا یا بیرون؟',320,y-26,39);text('For here or to go?',320,y+25,28,mint);break
    case 2:{
      let row=['One','more','step.'];const sel=min(2,Math.floor(t*3))
      row.forEach((w,i)=>{let x=167+151*i;box(x-73,y-34,146,68,i===sel?mint:'#101621db',10);text(w,x,y,41,i===sel?ink:white)});break}
    case 3:lower(t,'NIA','I heard the rain first.');break
    case 4:box(40,y-39,560,78,'#040506',7);text('The city never quite stops.',320,y,34);break
    case 5:box(137,100,366,155,'#f2cf83',14);block(['A door','A courtyard','A memory'][min(2,Math.floor(t*3))],320,180,330,52,ink);break
    case 6:font(48);g.lineWidth=9;g.strokeStyle='#080e19';g.textAlign='center';g.textBaseline='middle';g.strokeText('Below the ice',320,y);text('Below the ice',320,y,48);break
    case 7:text('The last train leaves at dawn.',320,y+28,25,white,'center',500,570,'Georgia');break
    case 8:box(130,243,380,61,'#0e121edf',10);text('[ Train approaches ]',320,274,31,gold);break
    case 9:lower(t,t<.5?'NIA':'RAMI',t<.5?'You still have it?':'Right here.');break
    case 10:box(0,260,640,100,'#111523');text('02',47,309,28,mint);text('Set the rivet flat.',98,309,35,white,'left',650);break
    case 11:box(188,232,264,85,'#141624',11);text('PIC',315,273,45,gold,'right');text('ture',316,273,45,white,'left');break
  }
}
function graphics(r,n,t) {
  const q=out(t*1.7),i=min(2,Math.floor(t*3))
  if(n===0){pic(shot(2));lower(t,'Maya Noor','CINEMATOGRAPHER');return}
  if(n===3){pic(story(2));opacity(q,()=>{ring(422,168,21,mint,3);line(435,152,492,79,white,2);titleBar('Soft fit',456,47)});return}
  if(n===7){motion({id:'map'},22,t);return}
  if(n===10){pic(story(6));titleBar('SOURCE   /   Field notes   ·   Day 03',26,310-29*q,mint,ink,18);return}
  if(n===6||n===11){clear(n===6?'#26395b':'#125746');ring(320,168,129,'#ffffff28',1.5);ring(320,168,147,'#ffffff22',2);text(n===6?(t<.5?'Ready?':'Let’s go.'): 'Try it now',320,162,66,white);text(n===6?'01   /   02':'SEE THE FULL STORY  →',320,245,17,mint);return}
  clear(['#e2c198','#171e32','#152f35'][n%3]);let c=n%3===0?ink:white
  if(n===4||n===5){grid();text(n===4?'FIELD TEST   /   VOLUME':'OBSERVATIONS OVER TIME',46,44,18,mint,'left',700,530,'Menlo');chart(t,n,n===5);return}
  if(n===1){text('Chapter 0'+(i+1),48,76,24,mint,'left');text(['Discover','Design','Deliver'][i],48,167,78,white,'left');for(let j=0;j<3;j++){box(48+j*182,278,171,10,'#38425a',5);box(48+j*182,278,max(.1,171*clamp(3*t-j)),10,mint,5)}return}
  if(n===2){text('“',58,98,121,gold,'left',400,90,'Georgia');block('Start with what you can see.',116,174+20*(1-q),465,50,white,'left',500,2,'Georgia');return}
  if(n===8){['Choose the subject','Set the frame','Hold for a beat'].forEach((v,j)=>{let y=99+81*j;ring(104,y,23,mint,2);if(t*3>.3+j)check(104,y);text(v,154,y,33,c,'left')});return}
  if(n===9){text('TEST A',162,92,21,c);text('TEST B',477,92,21,c);line(320,43,320,318,ink,1);text(String(Math.round(q*24)),162,186,91,c);text(String(Math.round(q*39)),477,186,91,c);text('SAVES',162,270,16,c);text('SAVES',477,270,16,c)}
}


function effects(r,n,t){
  const keys=[env(2),shot(2),story(4),art(16),tag('comp',10),env(9),art(10),story(10),env(12),env(3),env(1),art(16)]
  let q=smooth((t-.2)/.59)
  pic(keys[n])
  if(n===0){if(q<1)box(0,0,W*(1-q),H,'#119c54');characterMotionSil(t)}
  if(n===1){opacity(.65,()=>clear(ink));let v=smooth(t*1.64),pts=[[294,18],[340,25],[377,76],[364,137],[337,171],[362,199],[428,231],[456,358],[221,358],[222,259],[259,192],[260,136],[239,90],[257,46],[294,18]];for(let j=0;j<pts.length*v;j++){if(j>0)line(...pts[j-1],...pts[j],mint,2);circle(...pts[j],5,white)}}
  if(n===2){let x=155+314*zEase(t),y=133+26*sin(t*7);line(x-21,y,x+21,y,mint,2);line(x,y-21,x,y+21,mint,2);ring(x,y,15,white);titleBar('TRACK  01',x-66,y-76)}
  if(n===3){box(128,33,384,275,'#131421',16);clip(143,48,354,231,()=>{pic(story(4),143,48,354,231);box(143,269,354*t,9,mint)},9);circle(319,293,4,white)}
  if(n===4){opacity(.65,()=>guard(()=>{g.translate(320,288);g.scale(.98,.12);let gr=g.createRadialGradient(0,0,0,0,0,104);gr.addColorStop(0,'#421f0e');gr.addColorStop(1,'#33110500');circle(0,0,104,gr)}))}
  if(n===5)dots(t,96,'#ffe7ad')
  if(n===6){clear('#16233c');for(let y=0;y<19;y++){for(let x=0;x<42;x++){
    const pt=(x,y)=>[48+x*13+.001*y*y*x,49+y*12+sin(x*.31+7*t)*(.9*x)+sin(y*.2+x*.44+5*t)*14]
    let hue=45+sin(x*.31+7*t)*15
    poly([pt(x,y),pt(x+1,y),pt(x+1,y+1),pt(x,y+1)],'hsl(15,82%,'+hue+'%)')
  }}}
  if(n===7){opacity(.49,()=>{for(let j=0;j<6;j++){g.beginPath();g.moveTo(0,H)
    for(let x=0;x<W+4;x+=4)g.lineTo(x,180+j*32+sin(x*.025+7*t+j)*33)
    g.lineTo(W,H);g.fillStyle=['#a4ffef','#4cbac3','#267ea4','#0b456a','#143457','#0c213e'][j];g.fill()}})}
  if(n===8){for(let j=0;j<11;j++){let x=859*salt(j)-282+328*t,y=170+salt(j+35)*135;let gr=g.createRadialGradient(x,y,0,x,y,178);gr.addColorStop(0,'#edf5ff74');gr.addColorStop(1,'#edf5ff00');circle(x,y,178,gr)}}
  if(n===9){box(0,0,W*(1-q),H,'#182331');pic(keys[n],184,45,271,266);outline(184,45,271,266,'#fff7dd88',4,1)}
  if(n===10){opacity(1-q,()=>{line(0,89,640,161,ink,4);line(0,100,640,172,ink,2)});if(t<.65)ring(318,130,97,mint,2)}
  if(n===11){let x=180+80*sin(tau*t);let gr=g.createRadialGradient(x,135,0,x,135,150);gr.addColorStop(0,'#ff94d5');gr.addColorStop(.19,'#ef6bbd99');gr.addColorStop(1,'#e31a9200');guard(()=>{g.globalCompositeOperation='screen';circle(x,135,150,gr)})}
}
const zEase=smooth
function characterMotionSil(t) {
  const x=295+44*sin(pi*t),y=168
  circle(x,y,54,'#171d36');box(x-73,y+49,146,177,'#171d36',60)
  line(x+50,y+92,x+127,y+28+39*sin(tau*t),'#171d36',33)
}
function transitions(r,n,t) {
  const a=[shot(4),story(5),story(9),shot(7),env(1),shot(2),story(7),story(11),story(1),env(12),env(5),story(6)][n]
  const b=[story(1),art(8),art(16),shot(5),env(6),shot(8),shot(6),story(4),art(23),'sample4',env(1),art(7)][n]
  const q=smooth((t-.32)/.36)
  photoCut(a,b,t,['cut','cut','slide','wipe','fade','cut','cut','dissolve','iris','wipe','wipe','cut'][n])
  if(n===0){let d=1-abs(.5-q)*2;ring(320,180,119,white,d*4+.01)}
  if(n===1||n===6){let x=120+400*t;line(x,281,x+57,281,mint,4);circle(x,281,6,white)}
  if(n===2) {opacity(sin(pi*q),()=>{for(let i=0;i<84;i++)box(salt(i)*820-190,i*4.5,160+salt(150+i)*190,4.5,i%3?'#c75f643c':'#4639518f')})}
  if(n===3)box(W-(W+206)*q,0,206,H,'#241e21')
  if(n===5&&t>.36&&t<.66){pic(shot(4));box(0,0,W,26,ink);box(0,334,W,26,ink)}
  if(n===7){opacity(sin(pi*q),()=>{line(240,-4,160,366,'#ffe8c7a2',44);line(290,-4,210,366,'#ffecd588',7)})}
  if(n===9){pic(a,0,-H*q,W,H);pic(b,0,H-H*q,W,H)}
  if(n===10){box(640-996*q,0,356,H,'#e4be80');text('II',818-996*q,176,91,ink,'center',500,220,'Georgia')}
  if(n===11&&t>.4){pic(a);opacity(q,()=>{ring(369,159,61,white,3);line(410,117,460,65,mint,3);titleBar('01  /  SAMPLE',450,40)})}
}
function stories(r,n,t) {
  const k=r.category
  const photo=(s)=>s[0]==='s'?story(+s.slice(1)):s[0]==='e'?env(+s.slice(1)):s[0]==='a'?art(+s.slice(1)):s[0]==='c'?shot(+s.slice(1)):'sample'+s[1]
  const sets={
    'Video formats':[
      'a23 s1 s8','c3 a18 c7','a4 a3 a5','p3 p0 p6','p6 p1 p5','s2 c4 s2','c8 a7 c6','s3 c7 c2','s8 s3 s8','s3 s6 c7','a7 c4 s6','s2 a10 s2','c4 c6 p3','s9 a16 s9','s6 s7 s2','s11 e5 s4','s1 e1 s9','s12 s7 s1','c1 c8 c11','a4 a3 a4','a7 a9 c6','c3 c7 c2','a20 a3 a6','s2 a10 s2','e12 e8 e12'],
    'Storytelling':['s5 a24 s5','c3 s6 c8','s1 a23 s1','e6 s11 s4','c2 c7 c3','s1 s5 s8','s11 e5 s11','c4 c3 c1','s2 s6 s2','p0 p1 p6','s12 s11 s12','c8 s7 c6'],
    'Pattern interrupts':['s5 s5 c4','s3 c1 s3','c1 c4 c3','s6 c3 s6','a7 c6 a7','c2 c6 c2','c2 c8 s6','s8 s1 s8','s9 a8 s9','c3 s7 c7','c2 c3 c1','e12 e12 e12','p6 p3 p0','s3 c8 s3','s1 a23 s1','e1 e5 e1','c6 c2 c7','c4 c1 c4']
  }
  const idx=t<.31?0:t<.678?1:2,seq=sets[k][n].split(' ').map(photo)
  pic(seq[idx]);shade(.96)
  if(k==='Video formats'&&(n===8||n===13)|| k==='Storytelling' && n===5){
    pic(seq[0],0,0,317,H);pic(seq[1],323,0,317,H);shade()
  }
  if(k==='Pattern interrupts'&&n===4)ring(320,133,69,gold,5,tau*out(t*2))
  if(k==='Pattern interrupts'&&[13,14].includes(n)){clear('#07102475');guard(()=>{g.scale(.9,.56);g.translate(40,0);chart(t,n,true)})}
  if(k==='Video formats'&&n===12){text(String(3-idx),320,124,119,white,'center',800)}
  let c=[mint,gold,blue][n%3]
  text(r.example.title,32,227,19,c,'left',700,570)
  block(r.example.beats[idx],32,287,576,28,white,'left',700,2)
  for(let i=0;i<3;i++)box(32+193*i,335,186,4,i===idx?c:'#ffffff55',2)
}
function platform(r,n,t){
  const vertical=[0,1,2,3,4,5,6,7,8,10,13,16,17].includes(n)
  const tall=[157,285],wide=[258,148], [w,h]=vertical?tall:wide,x=168-w/2,y=180-h/2
  let accent=[mint,gold,blue,'#fea3c0'][n%4]
  clear(['#0c222d','#24223b','#202d27'][n%3])
  grid('#ffffff0a')
  box(x-7,y-7,w+14,h+14,'#050811',15)
  clip(x,y,w,h,()=>pic([story(9),story(2),art(23),story(4),art(4),story(5),art(8),art(5),story(10),env(1),art(2),story(3),story(11),story(12),story(6),env(5),art(3),env(12),shot(2)][n],x,y,w,h),11)
  let a=smooth(t*2.2)
  opacity(.55+.36*a,()=>{outline(x+w*.1,y+h*.13,w*.75,h*.64,white,2,1.5);box(x+9,y+h-17,w*t-4,3,accent);if(vertical)for(let j=0;j<4;j++)circle(x+w-13,y+h-55-j*24,5,white)})
  text('DELIVERY STUDY',329,72,16,accent,'left',700,285,'Menlo')
  block(r.title,328,154,277,29,white,'left',700,3)
  block(r.example.beats[min(2,Math.floor(t*3))],328,261,277,19,white,'left',500,3)
}
function refs(r,n,t){
  const key=tag('museum',n)
  clear('#ede6d4')
  if(window.photos[key]){
    pic(key,23,20,302,320,true)
    text('OPEN IMAGE',351,67,15,'#96532c','left',600,246,'Menlo')
  } else {
    const study={3:'light-02',6:'art-08',7:'env-12',8:'art-05',9:'story-09',10:'art-20',11:'light-03'}
    pic(study[n],24,22,295,310)
    text('NEW STUDY',351,67,15,'#96532c','left',600,246,'Menlo')
  }
  block(r.title,350,151,262,30,'#1b2826','left',600,3,'Georgia')
  line(350,216,595,216,'#a29b85',1)
  block(r.example.beats[min(2,Math.floor(t*3))],350,268,257,19,ink,'left',500,3)
}
function trend(r,n,t){
  clear(['#1a2840','#142f2b','#272239'][n%3]);grid('#ffffff0e')
  text(r.title,38,46,24,white,'left',750,559)
  guard(()=>{g.translate(14,70);g.scale(.94,.59);chart(t,n,n%2===0)})
  block(r.example.beats[min(2,Math.floor(t*3))],38,291,565,21,mint,'left',600,2)
  text('ILLUSTRATIVE DATA',601,332,11,'#c5cbda','right',500,320,'Menlo')
}
window.frame=function(t,quality){
 const r=window.resource,n=r.index,k=r.category
 g.resetTransform();g.save();g.lineCap='round';g.lineJoin='round';g.imageSmoothingQuality='high'
 clear(ink)
 switch(k){
  case 'Editing styles': edit(r,n,t);break
  case 'Art styles':case 'Animation':case 'Characters':case 'Environments':case 'Cinematography':case 'Lighting':case 'Composition':stillStudy(r,n,t,t===.47);break
  case 'Color grades':palette(r,n,t);break
  case 'Motion':motion(r,n,t);break
  case 'Camera movement':lens(r.id,t);titleBar(r.title,57,279,gold,'#151b2ce7',16);break
  case 'Typography':typeCard(r,n,t);break
  case 'Hooks':hook(r,n,t);break
  case 'Caption styles':captions(r,n,t);break
  case 'Sound design':case 'Music':audioDiagram(r,n,t);break
  case 'Motion graphics':graphics(r,n,t);break
  case 'Visual effects':effects(r,n,t);break
  case 'Transitions':transitions(r,n,t);break
  case 'Video formats':case 'Pattern interrupts':case 'Storytelling':stories(r,n,t);break
  case 'Platform rules':platform(r,n,t);break
  case 'Trends':trend(r,n,t);break
  case 'Visual references':refs(r,n,t);break
  default:throw Error('No example for '+r.id)
 }
 g.restore()
 return canvas.toDataURL('image/jpeg',quality).split(',')[1]
}
})()
