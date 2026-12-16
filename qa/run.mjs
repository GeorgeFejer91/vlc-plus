import { spawn, execFileSync } from 'node:child_process';
import { readFile,writeFile,mkdir,readdir } from 'node:fs/promises';
import { dirname,resolve,join } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';
import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';
if(process.env.RUNNER_ENVIRONMENT!=='github-hosted') throw Error('Disposable CI only');
const exe=process.argv[2],vlc=exe.endsWith('vlc-experiment.exe');
const file=resolve('qa/study/ledger.json'),folder=dirname(file);
const hash=async p=>createHash('sha256').update(await readFile(p)).digest('hex');
const digest=await hash(file);
assert.equal(digest,'c7c351c600097a937fddacf2e121455c15a45cfc53e89a4e0319f807a03becca');
const profile=join(process.env.APPDATA,'io.github.georgefejer91.affecttracker.runner');
await mkdir(profile,{recursive:true});
if(!vlc)await writeFile(join(profile,'runner-previous-experiment.json'),JSON.stringify({version:1,path:file}),{flag:'wx'});
console.log('Study',digest,'installed',await hash(exe));
const port=9387;
const app=spawn(exe,vlc?[file]:[],{env:{...process.env, WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS:'--remote-debugging-address=127.0.0.1 --remote-debugging-port='+port},stdio:'ignore'});
let ws,evaluate;
const until=async(fn,why,n=180)=>{ for(let i=0;i<n;i++){if(app.exitCode!=null) throw Error('exit '+app.exitCode);const x=await fn();if(x)return x;await sleep(210);}throw Error(why);};
const summary=`({error:q('runner-error')?.innerText, launch:q('runner-launch-status')?.innerText,participant:q('runner-participant')?.value,variant:q('runner-variant')?.value,preflight:q('runner-preflight')?.innerText,input:q('runner-input-status')?.innerText,record:q('runner-record-status')?.innerText,view:document.body.innerText.slice(0,700)})`;
const keys=(s)=>execFileSync('pwsh',['-NoProfile','-File','qa/key.ps1','-Target',String(app.pid),'-Keys',s],{stdio:'inherit'});
try{
 const page=await until(async()=>{try{return (await (await fetch('http://127.0.0.1:'+port+'/json/list')).json()).find(x=>x.type==='page' && x.url.includes('tauri.localhost'));}catch{}},'WebView2 target');
 ws=new WebSocket(page.webSocketDebuggerUrl);
 await new Promise((ok,no)=>{ws.onopen=ok;ws.onerror=no;});
 let id=0;
 const rpc=(method,params)=>new Promise((ok,no)=>{
  const seq=++id;
  function msg(m){const r=JSON.parse(m.data); if(r.id!==seq)return;ws.removeEventListener('message',msg);if(r.error)no(Error(r.error.message));else ok(r.result)}
  ws.addEventListener('message',msg);ws.send(JSON.stringify({id:seq,method,params}));
 });
 evaluate=async s=>{const r=await rpc('Runtime.evaluate',{expression:'(async()=>{const q=id=>document.getElementById(id);return ('+s+');})()',awaitPromise:true,returnByValue:true});if(r.exceptionDetails)throw Error(r.exceptionDetails.exception?.description??r.exceptionDetails.text);return r.result.value;};
 const wait=(s,m)=>until(()=>evaluate(s),m);
 const click=async name=>{await wait("q('"+name+"')&&!q('"+name+"').disabled",name);await evaluate("q('"+name+"').click()");};
 await wait("q('runner-variant')?.options.length>1&&q('runner-participant').value",'automatic recipe load');
 await click('runner-variant-button');
 await evaluate("document.querySelector('[data-variant-index=\"0\"]').click()");
 await wait("q('runner-variant').value==='variant-3'",'variant');
 console.log('Selected',await evaluate(summary));
 await click('runner-settings');
 await click('runner-record-start');
 await wait("!q('runner-record-stop').disabled",'own XDF armed');
 await evaluate("q('runner-settings-dialog').querySelector('[data-close-dialog]').click()");
 await click('runner-launch');
 await wait("!q('runner-participant-view').hidden&&!q('runner-preparation').hidden",'fullscreen');
 for(let i=0;i<2;i++){
  await wait("q('runner-language').querySelector('[data-language-option]')!=null",'language');
  console.log('Language',await evaluate("q('runner-language').querySelector('[data-language-option]').innerText"));
  await evaluate("q('runner-language').querySelector('[data-language-option]').click()");
  await sleep(350);
 }
 await wait("q('runner-error').textContent.includes('fresh test')",'media and layout preflight');
 console.log('Preflight',await evaluate(summary));
 await click('runner-preparation-settings');await click('runner-test');
 const invoke=cmd=>"await window.__TAURI_INTERNALS__.invoke('"+cmd+"')";
 await wait("("+invoke('research_input_status')+").phase==='testing'",'input testing');
 keys('38,39,40,37');
 await wait("q('runner-input-status').textContent.includes('Input ready')",'4 directions');
 await evaluate("q('runner-settings-dialog').querySelector('[data-close-dialog]').click()");
 await click('runner-prepare');
 const state=()=>evaluate(invoke('research_runner_master_status'));
 let last='',paused=false;const seen=new Set(),forms=new Set();
 const done=await until(async()=>{
  const s=await state();
  const key=s.position+'/'+s.phase;
  if(last!==key){console.log('Observed',key,s.completedStepCount,s.failureCode);last=key;}
  if(s.failureCode||s.result?.status==='failed')throw Error('failed '+s.failureCode);
  if(s.result?.status==='completed')return s;
  if(s.phase==='questionnaire'){
   forms.add(s.position);
   const answer=await evaluate(`(()=>{const box=q('runner-questionnaire-items');const nav=[...box.querySelectorAll('button,input[type=button],input[type=submit]')].find(x=>x.offsetWidth&&/^(Next|Complete|Done|Finish|Submit)$/i.test((x.value||x.innerText).trim()));if(nav){nav.click();return true}return false})()`);
   if(!answer&&await evaluate("!q('runner-questionnaire-submit').hidden"))await click('runner-questionnaire-submit');
   await sleep(350);
  }
  if(s.phase==='playing'&&!seen.has(s.position)){
   const view=await evaluate(`['run-native-video-host','.run-feedback-stage'].map(k=>{const e=q(k)||document.querySelector(k),b=e.getBoundingClientRect();return [b.x,b.y,b.width,b.height,e.hidden]})`);
   console.log('Windows video and feedback',view); assert(view.every(b=>b[2]>0&&b[3]>0&&!b[4]));
   seen.add(s.position);keys('39');
   if(!paused){await click('runner-session-menu');await click('runner-pause');await until(async()=> (await state()).phase==='paused','pause');await sleep(450);await click('runner-pause');await until(async()=> (await state()).phase==='playing','resume');await evaluate("q('runner-session-dialog').querySelector('[data-close-dialog]').click()");paused=true;}
  }
  return false;
 },'attempt deadline',560);
 console.log('Completed',done.completedStepCount,seen.size,forms.size);
 assert.equal(seen.size,3);assert.equal(forms.size,3);assert(paused);
 await sleep(1000);
 if(await evaluate("!q('runner-record-stop').disabled"))await click('runner-record-stop');
 await sleep(2200);
 assert.equal(await hash(file),digest);
 console.log('Synthetic output files', (await readdir(folder,{recursive:true})).filter(x=>x.includes('outputs')).slice(-26));
}catch(error){if(evaluate)console.log('UI state',await evaluate(summary).catch(()=>null));throw error}
finally{
 ws?.close();
 if(app.exitCode===null)execFileSync('pwsh',['-NoProfile','-Command',"$p=Get-Process -Id "+app.pid+"; if(!$p.CloseMainWindow() -or !$p.WaitForExit(30000)){throw 'no clean exit'}"],{stdio:'inherit'});
}
