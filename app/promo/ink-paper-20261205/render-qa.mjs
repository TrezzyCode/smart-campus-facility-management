import {bundle} from '@remotion/bundler';
import {openBrowser,renderStill,selectComposition,renderMedia} from '@remotion/renderer';
import {mkdirSync,writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
const cwd=process.cwd();
const browser=await openBrowser('chrome',{browserExecutable:'C:/Program Files/Google/Chrome/Application/chrome.exe'});
try {
  const serveUrl=await bundle({entryPoint:resolve(cwd,'src/index.ts'),publicDir:resolve(cwd,'public')});
  const composition=await selectComposition({serveUrl,id:'UniServeFilm',puppeteerInstance:browser});
  const shots=[['brand',0,120],['home',120,180],['booking',300,180],['schedule',480,150],['checkin',630,150],['attendance',780,180],['chat',960,150],['support',1110,120],['announcement',1230,120],['themes',1350,150],['finale',1500,180]];
  mkdirSync('out/qa',{recursive:true});
  const samples=shots.flatMap(([id,start,dur])=>[18,Math.min(75,dur-40),dur-18].map(offset=>({id,frame:start+offset})));
  writeFileSync('out/qa/frames.json',JSON.stringify(samples,null,2));
  for(const x of process.argv.includes('--only-render')?[]:samples) {
    await renderStill({composition,serveUrl,puppeteerInstance:browser,frame:x.frame,imageFormat:'png',output:resolve(cwd,`out/qa/f${x.frame}-${x.id}.png`)});
    console.log('QA',x.id,x.frame);
  }
  if(process.argv.includes('--render')) {
    let previous=-1;
    await renderMedia({composition,serveUrl,puppeteerInstance:browser,codec:'h264',crf:18,muted:true,concurrency:4,outputLocation:resolve(cwd,'out/uniserve-product-silent.mp4'),
      onProgress:({progress})=>{const pct=Math.floor(progress*100);if(pct>=previous+5){previous=pct;console.log('RENDER',pct+'%');}}});
    console.log('FILM READY');
  }
} finally {await browser.close({silent:true});}
