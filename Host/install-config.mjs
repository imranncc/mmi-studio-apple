import {readFile,writeFile,mkdir,chmod} from 'node:fs/promises';
import {createInterface} from 'node:readline';
import {randomBytes,createHash} from 'node:crypto';
import {homedir} from 'node:os';
import {join} from 'node:path';
// Input arrives over stdin with terminal echo disabled; never put secrets in argv.
const rl=createInterface({input:process.stdin});
for await(const line of rl){
 const input=JSON.parse(line),root=join(homedir(),'Library/Application Support/MMI Studio/host');
 await mkdir(root,{recursive:true,mode:0o700});await chmod(root,0o700);
 let old;try{old=JSON.parse(await readFile(join(root,'host.json'),'utf8'));}catch{}
 const secret=old?.secret||randomBytes(32).toString('hex');
 const config={origin:input.origin,siteToken:input.siteToken,secret,cwd:input.cwd,python:join(homedir(),'Library/Application Support/MMI Studio/speech-venv/bin/python'),speechModel:join(homedir(),'Library/Application Support/MMI Studio/speech-model')};
 await writeFile(join(root,'host.json'),JSON.stringify(config),{mode:0o600});
 console.log(JSON.stringify({configured:true,secretHash:createHash('sha256').update(secret).digest('hex')}));rl.close();break;
}
