/* Synthetic smoke checks for the experimental offline ECG image parser.
   Usage: node scripts/test_ecg_auto_recognition.js
   Not a veterinary validation study. */
'use strict';
const fs=require('node:fs');
const path=require('node:path');
const assert=require('node:assert/strict');
const src=fs.readFileSync(path.join(__dirname,'../VetECGAnalyzer/ECGAutoRecognizer.js'),'utf8');
const internal=src.replace('global.VetECGAuto={','global.__test={traceImage,traceImageProgressive,delineate};global.VetECGAuto={');
const W=1000,H=170;
const gauss=(x,m,s)=>Math.exp(-Math.pow((x-m)/s,2));
function testcase(name,{polarity=1,p=true,t=true}={}){
 const bytes=new Uint8ClampedArray(W*H*4);
 for(let y=0;y<H;y++)for(let x=0;x<W;x++){
   const k=4*(y*W+x),grid=(x%25===0||y%25===0);
   bytes[k]=grid?226:249;bytes[k+1]=grid?193:246;bytes[k+2]=grid?203:243;bytes[k+3]=255;
 }
 function truth(x){
   let val=85;
   for(const r of [155,440,725]){
     if(p)val-=polarity*9*gauss(x,r-65,12);
     val+=polarity*9*gauss(x,r-12,5);
     val-=polarity*61*gauss(x,r,3.8);
     val+=polarity*24*gauss(x,r+11,5);
     if(t)val-=polarity*18*gauss(x,r+99,28);
   }
   return val;
 }
 for(let x=0;x<W;x++){
   const y0=Math.round(truth(x));
   for(let delta=-1;delta<=1;delta++){
     const y=y0+delta;if(y<0||y>=H)continue;
     const k=4*(y*W+x);bytes[k]=37;bytes[k+1]=43;bytes[k+2]=54;
   }
 }
 const doc={createElement(type){
   assert.equal(type,'canvas');
   return {getContext(){return {drawImage(){},getImageData(){return {data:bytes}}}}};
 }};
 const fakeWindow={};
 new Function('window','document',internal)(fakeWindow,doc);
 const trace=fakeWindow.__test.traceImage({}, {x:0,y:0,w:W,h:H});
 const beats=fakeWindow.__test.delineate(trace,500);
 const error=trace.points.reduce((sum,v,i)=>sum+Math.abs(v.y-truth(i)),0)/W;
 assert.equal(beats.length,3,name+': expected 3 candidate QRS');
 assert.ok(error<2,name+': expected reconstructed trace to follow ink');
 assert.ok(beats.every((v,i)=>Math.abs(v.qPeak-[155,440,725][i])<8),name+': wrong QRS locations');
 assert.equal(beats.filter(x=>x.pPeak!=null).length,p?3:0,name+': P-wave proposal mismatch');
 assert.equal(beats.filter(x=>x.tPeak!=null).length,t?3:0,name+': T-wave proposal mismatch');
 console.log('PASS '+name+'; mean trace error='+error.toFixed(2)+' px; P/QRS/T='+
   [beats.filter(x=>x.pPeak!=null).length,beats.length,beats.filter(x=>x.tPeak!=null).length].join('/'));
 return {fakeWindow,trace};
}
const first=testcase('regular P–QRS–T');
testcase('inverted P–QRS–T',{polarity:-1});
testcase('QRS–T without P',{p:false});
(async()=>{
 const events=[];
 const rebuilt=await first.fakeWindow.__test.traceImageProgressive(
   {},{x:0,y:0,w:W,h:H},null,p=>events.push(p),()=>false);
 assert.ok(events.length>5,'progressive scanner must yield incremental progress');
 assert.ok(events.every((p,i)=>i===0||p.fraction>=events[i-1].fraction),'scan progress must be monotonic');
 assert.equal(events.at(-1).fraction,1,'scan should reach the end of the ECG strip');
 assert.equal(rebuilt.points.length,first.trace.points.length);
 assert.ok(rebuilt.points.every((p,i)=>p.y===first.trace.points[i].y),
   'incremental and synchronous tracing must return identical image paths');
 assert.equal(rebuilt.signalConfirmed,false,'signal must require explicit confirmation');
 assert.equal(rebuilt.wavesAnalyzed,false,'P/QRS/T must NOT be detected before signal confirmation');
 const canceled=await first.fakeWindow.__test.traceImageProgressive(
   {},{x:0,y:0,w:W,h:H},null,null,()=>true);
 assert.equal(canceled,null,'canceled analysis should not complete');
 console.log('PASS animated real-work scanner: '+events.length+' progress updates and identical trace');
 console.log('Synthetic smoke tests passed. Clinical performance remains UNVALIDATED.');
})().catch(err=>{console.error(err);process.exitCode=1});
