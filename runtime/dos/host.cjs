'use strict';
// Only the checked WDOSBOX distribution is evaluated. Module code and guest data never become host script.
const fs=require('node:fs'),vm=require('node:vm'),z=require('node:zlib'),path=require('node:path')
const raw=z.gunzipSync(fs.readFileSync(path.join(__dirname,'dos.gz'))),n=4+raw.readUInt32LE(0)
const sessionId='offline'
const log=(...m)=>console.error(...m.map(x=>String(x).slice(0,160)))
let busy=false,pixels=null,width=0,height=0,start=0,rate=22050
const send=(op,a=0,b=0,buf=Buffer.alloc(0))=>{
 const header=Buffer.alloc(16)
 header.writeUInt32LE(op);header.writeUInt32LE(a,4);header.writeUInt32LE(b,8);header.writeUInt32LE(buf.length,12)
 const block=Buffer.concat([header,buf]); if(!process.stdout.write(block))busy=true
}
process.stdout.on('drain',()=>busy=false)
function tell(name,props={}){const e={data:{name:"wc-"+name,props:{...props,sessionId}}};env.onmessage(e);for(const listener of Array.from(listeners))listener(e)}
function file(name,data){
 const bytes=new Uint8Array(data).buffer
 for(const data of [bytes,null])tell('send-data-chunk',{chunk:{type:'file',name,data}})
}
let files=[],exe='',ready=false
function receive({name,props:p}){
 
 switch(name){
 case 'ws-sync-sleep':setImmediate(()=>tell('sync-sleep',p));break
 case 'ws-ready':
  for(const f of files)file(f[0],f[1])
  files=[]
  const cmd=exe||'echo SWME DOS READY\r\npause\r\necho KEYBOARD OK'
  file('.jsdos/dosbox.conf',Buffer.from('[sdl]\r\nautolock=false\r\n[dosbox]\r\nmemsize=32\r\n[cpu]\r\ncycles=auto\r\n[mixer]\r\nrate=22050\r\n[autoexec]\r\n@echo off\r\nmount c . >nul\r\nc:\r\n'+cmd+'\r\n'))
  start=performance.now();ready=true;tell('run');break
 case 'ws-frame-set-size':
  if(p.width<1||p.height<1||p.width>2048||p.height>1536)process.exit(3)
  width=p.width;height=p.height;pixels=Buffer.alloc(width*height*3);break
 case 'ws-update-lines':
  if(!pixels||p.width!==width||p.height!==height)return
  for(const line of p.lines){const pos=line.start*width*3;if(pos>=0&&pos+line.heapu8.length<=pixels.length)pixels.set(line.heapu8,pos)}
  dirty=true;break
 case 'ws-sound-init':rate=p.freq;break
 case 'ws-sound-push':if(!busy&&p.samples?.length&&rate>=8000&&rate<=96000)send(2,rate,0,Buffer.from(p.samples.buffer,p.samples.byteOffset,p.samples.byteLength));break
 case 'ws-stdout':if(p.message?.includes('KEYBOARD OK'))send(3);break
 case 'ws-exit':process.exit(0)
 case 'ws-err':if(p.tag==='panic')process.exit(3)
 }
}
let dirty=false
setInterval(()=>{if(!busy&&dirty&&pixels){dirty=false;send(1,width,height,pixels)}},34)
const listeners=new Set();const env={addEventListener(k,f){if(k==='message')listeners.add(f)},removeEventListener(k,f){listeners.delete(f)},importScripts(){throw Error('offline')},WorkerGlobalScope:true,location:{href:'file:///wdosbox.js'},postMessage:m=>setImmediate(receive,structuredClone(m)),TextEncoder,TextDecoder,console:{error:log,warn:log,log:log},setTimeout,clearTimeout,setInterval,clearInterval,performance,WebAssembly,crypto:globalThis.crypto,atob,btoa,URL,ArrayBuffer,Uint8Array,Uint32Array,Int32Array,Float32Array}
env.self=env
vm.runInNewContext(raw.subarray(4,n).toString(),env,{filename:'wdosbox.js',codeGeneration:{strings:false,wasm:true}})
function boot(){env.onmessage({data:{name:'wc-install',props:{module:new WebAssembly.Module(raw.subarray(n)),sessionId}}})}
let data=Buffer.alloc(0),booted=false,expected=-1,body=null,at=0
// Input starts with a bounded table of in-memory 8.3 files, then pairs of key/state words.
process.stdin.on('data',chunk=>{
 if(!booted){
  if(!body){
   data=Buffer.concat([data,chunk]);if(data.length<4)return
   expected=data.readUInt32LE(0);if(expected<1||expected>67110000)process.exit(1)
   body=Buffer.alloc(expected);chunk=data.subarray(4);data=Buffer.alloc(0)
  }
  let num=Math.min(expected-at,chunk.length);chunk.copy(body,at,0,num);at+=num
  if(at<expected)return
  chunk=chunk.subarray(num)
  let i=1;if(body[0]>48)process.exit(2)
  for(let k=0;k<body[0];k++){
   let len=body[i++],fileName=body.subarray(i,i+len).toString();i+=len
   if(!/^[A-Z0-9_]{1,8}\.(EXE|COM|WAD|CFG|DAT)$/.test(fileName)||files.some(f=>f[0]===fileName))process.exit(2)
   if(/\.(EXE|COM)$/.test(fileName)){if(exe)process.exit(2);exe=fileName}
   let size=body.readUInt32LE(i);i+=4
   if(!size||i+size>expected)process.exit(2)
   files.push([fileName,body.subarray(i,i+size)]);i+=size
  }
  if(i!==expected||(!exe&&files.length))process.exit(2)
  body=null;booted=true;boot()
 }
 data=Buffer.concat([data,chunk])
 while(data.length>=8){
  let key=data.readUInt32LE(0),pressed=!!data.readUInt32LE(4);data=data.subarray(8)
  if(key===0)process.exit(0)
  if(ready&&key<350)tell('add-key',{key,pressed,timeMs:Math.round(performance.now()-start)})
 }
})
process.stdin.on('end',()=>process.exit(0))
