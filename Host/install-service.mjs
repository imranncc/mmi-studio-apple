import {mkdir,cp,writeFile,chmod} from 'node:fs/promises';
import {execFileSync} from 'node:child_process';
import {homedir} from 'node:os';
import {dirname,join} from 'node:path';
import {fileURLToPath} from 'node:url';
const home=homedir(),root=join(home,'Library/Application Support/MMI Studio/host'),here=dirname(fileURLToPath(import.meta.url));
await mkdir(root,{recursive:true,mode:0o700});await chmod(root,0o700);
await mkdir(join(root,'runtime'),{recursive:true,mode:0o700});
for(const file of ['host.mjs','codex.mjs','delivery.mjs','transcription.mjs','transcribe.py'])await cp(join(here,file),join(root,'runtime',file));
const label='com.example.mmistudio.tutor',plist=join(home,'Library/LaunchAgents',label+'.plist');
await mkdir(dirname(plist),{recursive:true});
const escape=s=>s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;');
await writeFile(plist,`<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>Label</key><string>${label}</string><key>ProgramArguments</key><array>${[process.execPath,join(root,'runtime/host.mjs'),join(root,'host.json')].map(s=>'<string>'+escape(s)+'</string>').join('')}</array><key>WorkingDirectory</key><string>${escape(root)}</string><key>RunAtLoad</key><true/><key>KeepAlive</key><true/><key>ThrottleInterval</key><integer>15</integer><key>StandardOutPath</key><string>${escape(join(root,'host.log'))}</string><key>StandardErrorPath</key><string>${escape(join(root,'host-error.log'))}</string><key>EnvironmentVariables</key><dict><key>PATH</key><string>/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin</string></dict></dict></plist>`,{mode:0o600});
const domain='gui/'+process.getuid();
try{execFileSync('/bin/launchctl',['bootout',domain+'/'+label],{stdio:'ignore'});}catch{}
let started=false;
for(let n=0;n<10;n++){try{execFileSync('/bin/launchctl',['bootstrap',domain,plist],{stdio:'ignore'});started=true;break;}catch{await new Promise(r=>setTimeout(r,500));}}
if(!started)throw new Error('The personal host could not be registered. Check the user LaunchAgent status.');
console.log('Installed personal Mac tutor host. It starts when this user signs into the Mac.');
