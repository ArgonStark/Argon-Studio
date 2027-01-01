// Rebuild the bundled, silent previews. Chrome runs only an offline canvas script.
const {chromium} = require('playwright')
const fs = require('node:fs')
const path = require('node:path')
const {spawn} = require('node:child_process')
const {once} = require('node:events')
const root = path.resolve(__dirname,'../..')
const assets = path.join(root,'Sources/ArgonStudio/Resources')
const library = require(path.join(assets,'Library.json'))
const examples = require(path.join(assets,'Examples.json'))
const songs = require(path.join(assets,'SongIndex.json'))
const work = path.join(root,'work','gallery')
const posters = path.join(assets,'Posters'), previews = path.join(assets,'Previews')
for (const dir of [work,posters,previews]) fs.mkdirSync(dir,{recursive:true})
const views = {}, cats = {}
for(const file of fs.readdirSync(path.join(assets,'Stills')).filter(f=>f.endsWith('.jpg'))) {
  views[file.slice(0,-4)] = 'data:image/jpeg;base64,'+fs.readFileSync(path.join(assets,'Stills',file)).toString('base64')
}
for(let i=0;i<7;i++)views['sample'+i]='data:image/png;base64,'+fs.readFileSync(path.join(assets,i+'.png')).toString('base64')
let list = library.map((r,i)=>{
  if(!/^[a-z0-9-]+$/.test(r.id) || !examples[r.id]) throw Error('Bad or missing id '+r.id)
  const n = cats[r.category] || 0
  cats[r.category]=n+1
  return {...r,example:examples[r.id],index:n,number:i}
})
const flags = process.argv.slice(2)
if(flags.includes('--only')) {let ids=flags[flags.indexOf('--only')+1].split(',');list=list.filter(v=>ids.includes(v.id)||ids.includes(v.category))}
if(flags.includes('--missing')) list=list.filter(v=>!fs.existsSync(path.join(previews,v.id+'.mp4'))||!fs.existsSync(path.join(posters,v.id+'.jpg')))
if(flags.includes('--sample')) list=list.filter(v=>v.index===0||v.index===4||v.id==='fxcut-iris')
const posterOnly=flags.includes('--posters')
let done=0,next=0
async function worker(browser,id) {
 const page=await browser.newPage({viewport:{width:640,height:360}})
 await page.route('**/*', route =>route.abort())
 await page.setContent('<meta charset="utf-8"><canvas width="640" height="360"></canvas>')
 await page.addScriptTag({path:path.join(__dirname,'frame.js')})
 await page.evaluate(async ([images,tracks])=>{
   window.photos={};window.songs=tracks
   for(let [key,data] of Object.entries(images)){let img=new Image();img.src=data;await img.decode();window.photos[key]=img}
   await document.fonts.ready
 },[views,songs])
 while(next<list.length){
  let r=list[next++]
  let source = path.join(work,r.id+'.mp4')
  let thumbnail=await page.evaluate(r=>{window.resource=r;return window.frame(0.47,0.91)},r)
  fs.writeFileSync(path.join(posters,r.id+'.jpg'),Buffer.from(thumbnail,'base64'))
  if(!posterOnly){
    const enc=spawn('ffmpeg',['-y','-loglevel','error','-f','image2pipe','-vcodec','mjpeg','-r','20','-i','pipe:0','-an','-c:v','libx264','-threads','2','-preset','veryfast','-crf','22','-pix_fmt','yuv420p','-movflags','+faststart',source],{stdio:['pipe','ignore','inherit']})
    const closed=once(enc,'close')
    try {
      for(let start=0;start<72;start+=12){
        const batch=await page.evaluate(start=>Array.from({length:12},(_,i)=>window.frame((start+i)/72,0.91)),start)
        for (const jpg of batch) if (!enc.stdin.write(Buffer.from(jpg,'base64')))await once(enc.stdin,'drain')
      }
      enc.stdin.end()
      const [code]=await closed
      if(code!==0) throw Error('Encoder failed for '+r.id)
      fs.renameSync(source,path.join(previews,r.id+'.mp4'))
    }catch(e){enc.kill();throw e}
  }
  done++
  if(done%10===0||done===list.length) console.log(done+'/'+list.length,r.id,new Date().toISOString())
 }
 await page.close()
}
;(async()=>{
 const browser=await chromium.launch({channel:process.env.CHROME_CHANNEL||'chrome',headless:true})
 try {await Promise.all(Array.from({length:3},(_,i)=>worker(browser,i)))}
 finally{await browser.close()}
})().catch(err=>{console.error(err);process.exitCode=1})
