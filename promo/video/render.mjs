// render.mjs <clips folder> <intro|promo> <zh|en> <wide|tall> <out.mp4 | shots folder> [fps | t1,t2,…]
// Steps player.html through time and pipes each picture to ffmpeg, several pages at once.
import {createRequire} from 'module'; import {spawn} from 'child_process'; import {mkdirSync, writeFileSync} from 'fs';
import {dirname, resolve} from 'path'; import {fileURLToPath, pathToFileURL} from 'url';
const require=createRequire(process.env.NODE_MODULES_ROOT||import.meta.url), puppeteer=require('puppeteer-core');
const [clips,cut,lang,shape,out,arg='60']=process.argv.slice(2), here=dirname(fileURLToPath(import.meta.url));
const [w,h]=shape==='tall'?[1080,1920]:[1920,1080];
const url=pathToFileURL(resolve(here,'player.html'))+'?'+new URLSearchParams({cut,lang,clips:pathToFileURL(resolve(clips)).href,icon:pathToFileURL(resolve(clips,'icon.png')).href});
const browser=await puppeteer.launch({executablePath:process.env.CHROME,headless:'shell',args:['--allow-file-access-from-files','--force-color-profile=srgb','--hide-scrollbars']});
async function open(){const p=await browser.newPage();p.on('pageerror',e=>{console.error(e);process.exit(1)});await p.setViewport({width:w,height:h});await p.goto(url);await p.waitForFunction('window.READY');return p}
const shot=async(p,t,type='jpeg')=>{await p.evaluate(t=>window.seek(t),t);return p.screenshot({type,...(type==='jpeg'?{quality:97}:{}),optimizeForSpeed:true})};
if(!out.endsWith('.mp4')){
  mkdirSync(out,{recursive:true}); const p=await open();
  writeFileSync(`${out}/events.json`,JSON.stringify({len:await p.evaluate('LEN'),...await p.evaluate('EVENTS')}));
  for(const t of arg.split(',').filter(Boolean)) writeFileSync(`${out}/${(+t).toFixed(2).padStart(5,'0')}.jpg`,await shot(p,+t));
}else{
  const fps=+arg, N=+(process.env.WORKERS||4), pages=await Promise.all([...Array(N)].map(open)), total=Math.round(await pages[0].evaluate('LEN')*fps);
  const ff=spawn('ffmpeg',['-y','-v','error','-f','image2pipe','-c:v','mjpeg','-r',fps,'-i','-','-vf','scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p','-c:v','libx264','-preset','medium','-crf','17','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-movflags','+faststart',out],{stdio:['pipe','inherit','inherit']});
  const ready=new Map(); let next=0, sent=0; const start=Date.now();
  const flush=async()=>{while(ready.has(sent)){const b=ready.get(sent);ready.delete(sent++);if(!ff.stdin.write(b))await new Promise(r=>ff.stdin.once('drain',r))}};
  let chain=Promise.resolve();
  await Promise.all(pages.map(async p=>{while(next<total){const f=next++;ready.set(f,await shot(p,f/fps));chain=chain.then(flush);if(ready.size>60)await chain}}));
  await chain; ff.stdin.end(); await new Promise(r=>ff.on('close',r)); console.log(out,total,'frames',Math.round((Date.now()-start)/1000)+'s');
}
await browser.close();
