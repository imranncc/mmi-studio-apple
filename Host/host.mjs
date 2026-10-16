import {readFile,writeFile,mkdir,rm,rename} from 'node:fs/promises';
import {join,dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {Codex,TUTOR} from './codex.mjs';
import {deliverJob} from './delivery.mjs';
import {runTranscription} from './transcription.mjs';
const configPath=process.argv[2];
if(!configPath)throw new Error('A private host configuration path is required.');
const config=JSON.parse(await readFile(configPath,'utf8'));
const origin=new URL(config.origin);
if(origin.protocol!=='https:'&&!(config.qa&&origin.hostname==='127.0.0.1'))throw new Error('The studio must use HTTPS.');
const root=dirname(configPath),here=dirname(fileURLToPath(import.meta.url));
await mkdir(root,{recursive:true,mode:0o700});
let client,thread,status='connecting',busy=false,processing=false,stopping=false;
const log=(event,details={})=>console.log(JSON.stringify({at:new Date().toISOString(),event,...details}));
async function request(body,path='/api/tutor-host',extra={}){
 const r=await fetch(new URL(path,origin),{method:body?'POST':'GET',redirect:'error',headers:{'Content-Type':'application/json','X-MMI-Host':config.secret,...(config.siteToken?{'OAI-Sites-Authorization':'Bearer '+config.siteToken}:{}),...extra},body:body?JSON.stringify(body):undefined,signal:AbortSignal.timeout(30000)});
 if(!r.ok){const e=new Error(`Studio connection HTTP ${r.status}`);e.status=r.status;throw e;}return r;
}
async function persist(name,value){const target=join(root,name);await writeFile(target+'.tmp',JSON.stringify(value),{mode:0o600});await rename(target+'.tmp',target);}
async function heartbeat(){try{await request({action:'heartbeat',status});await persist('status.json',{status,busy:processing,updatedAt:Date.now(),qa:!!config.qa});}catch{log('heartbeat_unavailable');}}
async function connect(){
 await client?.close();client=await new Codex({cwd:root}).open();
 const connection=client;client.once('closed',()=>{if(client===connection){status='error';thread=null;}});
 status=await client.ready()?'ready':'limit';
 // Production resumes the existing tutor; QA uses an ephemeral copy.
 thread=await client.tutor({threadId:config.threadId||TUTOR,ephemeral:!!config.qa,cwd:config.cwd});
 await rm(join(root,'connection-error.json'),{force:true});log(config.qa?'qa_tutor_connected':'existing_tutor_connected');
}
async function transcribe(job){
 if(!config.python||!config.speechModel)throw new Error('Local transcription is not installed.');
 const folder=join(root,'audio-'+job.id);await mkdir(folder,{mode:0o700});
 const file=join(folder,'recording');
 try{
  const response=await request(null,'/api/tutor-host?job='+encodeURIComponent(job.id),{'X-MMI-Lease':job.lease});
  if(Number(response.headers.get('content-length'))>26_214_400)throw new Error('Recording is too large.');
  const audio=new Uint8Array(await response.arrayBuffer());if(audio.length>26_214_400)throw new Error('Recording is too large.');await writeFile(file,audio,{mode:0o600});
  return await runTranscription(config.python,[join(here,'transcribe.py'),config.speechModel,file]);
 }finally{await rm(folder,{recursive:true,force:true});}
}
async function deliver(saved){
 const result=await deliverJob(saved,{request,removePending:()=>rm(join(root,'pending-result.json'),{force:true})});
 const action=saved.action||'unknown';
 if(result.state==='completed')log('request_completed',{action});
 else if(result.state==='failed')log('request_failed',{action});
 else if(result.state==='rejected'){
  log('result_rejected',{action,httpStatus:result.status});
  await persist('last-error.json',{at:Date.now(),action,message:'The studio rejected this result; the queued request has been closed.',httpStatus:result.status});
 }
 return result;
}
async function tick(){
 if(busy||stopping)return;busy=true;
 try{
  let pending;try{pending=JSON.parse(await readFile(join(root,'pending-result.json'),'utf8'));}catch{}
  if(pending){await deliver(pending);return;}
  if(!thread)await connect();
  status=await client.ready()?'ready':'limit';await heartbeat();
  const {job}=await (await request({action:'claim'})).json();if(!job)return;
  processing=true;const started=Date.now();
  await persist('active-job.json',{id:job.id,lease:job.lease,action:job.action,startedAt:started});
  log('request_started',{action:job.action});
  try{
   let text;
   if(job.action==='transcribe')text=await transcribe(job);
   else{
    if(status!=='ready')throw new Error('included_usage_unavailable');
    const target=job.action==='feedback'?await client.tutor({threadId:config.threadId||TUTOR,ephemeral:true,cwd:config.cwd}):thread;
    text=await client.answer(target,job.work,job.id);
   }
   const saved={id:job.id,lease:job.lease,action:job.action,text};await persist('pending-result.json',saved);await deliver(saved);
  }catch(e){if(e.message==='included_usage_unavailable')status='limit';const failure={kind:'failure',id:job.id,lease:job.lease,action:job.action,reason:status==='limit'?'limit':'error'};await persist('pending-result.json',failure);await deliver(failure);await persist('last-error.json',{at:Date.now(),action:job.action,message:String(e.message).slice(0,800)});}
  finally{processing=false;log('request_finished',{action:job.action,elapsedMs:Date.now()-started});await rm(join(root,'active-job.json'),{force:true});}
 }catch(e){status='error';thread=null;log('connection_retry');await persist('connection-error.json',{at:Date.now(),message:String(e.message).slice(0,800),homeSet:!!process.env.HOME});}finally{processing=false;busy=false;}
}
// A crash must never silently replay a model call. Completed results retry safely.
try{const active=JSON.parse(await readFile(join(root,'active-job.json'),'utf8'));try{await readFile(join(root,'pending-result.json'));}catch{await persist('pending-result.json',{kind:'failure',id:active.id,lease:active.lease,action:active.action,reason:'interrupted'});}await rm(join(root,'active-job.json'),{force:true});}catch{}
const timer=setInterval(tick,4000),pulse=setInterval(heartbeat,12000);await tick();
for(const signal of ['SIGTERM','SIGINT'])process.on(signal,async()=>{stopping=true;clearInterval(timer);clearInterval(pulse);await client?.close();process.exit(0);});
