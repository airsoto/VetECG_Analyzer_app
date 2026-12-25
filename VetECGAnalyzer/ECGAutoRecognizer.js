/* VetECG Auto Recognition v0.1: offline, unvalidated image trace reconstruction.
   All wave labels are proposals that require veterinary review. */
(function(global){
'use strict';
const clamp=(x,a,b)=>Math.max(a,Math.min(b,x));
const median=a=>{if(!a.length)return 0;const b=a.slice().sort((x,y)=>x-y);return b[Math.floor(b.length/2)]};
function smooth(values,r){
 const out=new Float64Array(values.length),sum=new Float64Array(values.length+1);
 for(let i=0;i<values.length;i++)sum[i+1]=sum[i]+values[i];
 for(let i=0;i<values.length;i++){const a=Math.max(0,i-r),b=Math.min(values.length,i+r+1);out[i]=(sum[b]-sum[a])/(b-a)}
 return out;
}
function ink(r,g,b,selected){
 const brightness=.2126*r+.7152*g+.0722*b;
 if(selected){
   const distance=Math.sqrt(Math.pow(r-selected[0],2)+Math.pow(g-selected[1],2)+Math.pow(b-selected[2],2));
   const contrast=clamp((245-brightness)/180,0,1);
   return Math.max(0,1-distance/88)*(.6+.4*contrast);
 }
 const redGrid=(r>g+18&&r>b+17&&r>115)?0.30:0;
 return Math.max(0,clamp((215-brightness)/160,0,1.25)-redGrid);
}
function traceImage(img,box,selectedColor){
 const width=Math.min(2800,Math.round(box.w)),height=Math.min(240,Math.round(box.h));
 if(width<100||height<16)throw Error('Select a larger lead-II strip.');
 const c=document.createElement('canvas');c.width=width;c.height=height;
 const ctx=c.getContext('2d',{willReadFrequently:true});
 ctx.drawImage(img,box.x,box.y,box.w,box.h,0,0,width,height);
 const rgba=ctx.getImageData(0,0,width,height).data;
 const prev=new Float32Array(height),next=new Float32Array(height);
 const left=new Float32Array(height),right=new Float32Array(height);
 const leftIdx=new Uint16Array(height),rightIdx=new Uint16Array(height);
 const back=new Uint16Array(width*height),scores=new Float32Array(width*height);
 const cost=.022;
 for(let x=0;x<width;x++){
   const off=x*height;
   for(let y=0;y<height;y++){const p=(y*width+x)*4;scores[off+y]=ink(rgba[p],rgba[p+1],rgba[p+2],selectedColor)}
   if(x===0){for(let y=0;y<height;y++)prev[y]=2*scores[y];continue}
   for(let y=0;y<height;y++){
     const a=prev[y],b=y>0?left[y-1]-cost:-Infinity;
     if(a>=b){left[y]=a;leftIdx[y]=y}else{left[y]=b;leftIdx[y]=leftIdx[y-1]}
   }
   for(let y=height-1;y>=0;y--){
     const a=prev[y],b=y<height-1?right[y+1]-cost:-Infinity;
     if(a>=b){right[y]=a;rightIdx[y]=y}else{right[y]=b;rightIdx[y]=rightIdx[y+1]}
   }
   for(let y=0;y<height;y++){
     const takeLeft=left[y]>=right[y];
     next[y]=2*scores[off+y]+(takeLeft?left[y]:right[y]);
     back[off+y]=takeLeft?leftIdx[y]:rightIdx[y];
   }
   prev.set(next);
 }
 let best=0;for(let y=1;y<height;y++)if(prev[y]>prev[best])best=y;
 const points=new Array(width);let reliable=0;
 for(let x=width-1;x>=0;x--){
   const value=scores[x*height+best];if(value>.34)reliable++;
   points[x]={x:box.x+(x+.5)*box.w/width,y:box.y+(best+.5)*box.h/height,score:value};
   if(x>0)best=back[x*height+best];
 }
 return {box:Object.assign({},box),points:points,quality:reliable/width,beats:[],edited:false,source:'experimental-local-viterbi'};
}

/** Reconstruct in small animation-frame batches so progress lights reflect genuine work.
 * The synchronous traceImage() remains for deterministic smoke tests.
 */
async function traceImageProgressive(img,box,selectedColor,onProgress,isCancelled){
 const width=Math.min(2800,Math.round(box.w)),height=Math.min(240,Math.round(box.h));
 if(width<100||height<16)throw Error('Select a larger lead-II strip.');
 const c=document.createElement('canvas');c.width=width;c.height=height;
 const ctx=c.getContext('2d',{willReadFrequently:true});
 ctx.drawImage(img,box.x,box.y,box.w,box.h,0,0,width,height);
 const rgba=ctx.getImageData(0,0,width,height).data;
 const prev=new Float32Array(height),next=new Float32Array(height);
 const left=new Float32Array(height),right=new Float32Array(height);
 const leftIdx=new Uint16Array(height),rightIdx=new Uint16Array(height);
 const back=new Uint16Array(width*height),scores=new Float32Array(width*height);
 const cost=.022;
 const yieldFrame=()=>new Promise(resolve=>{
   if(typeof requestAnimationFrame==='function')requestAnimationFrame(()=>resolve());
   else setTimeout(resolve,0);
 });
 for(let x=0;x<width;x++){
   if(isCancelled?.())return null;
   const off=x*height;
   for(let y=0;y<height;y++){
     const px=(y*width+x)*4;
     scores[off+y]=ink(rgba[px],rgba[px+1],rgba[px+2],selectedColor);
   }
   if(x===0){for(let y=0;y<height;y++)prev[y]=2*scores[y]}
   else{
     for(let y=0;y<height;y++){
       const a=prev[y],b=y>0?left[y-1]-cost:-Infinity;
       if(a>=b){left[y]=a;leftIdx[y]=y}else{left[y]=b;leftIdx[y]=leftIdx[y-1]}
     }
     for(let y=height-1;y>=0;y--){
       const a=prev[y],b=y<height-1?right[y+1]-cost:-Infinity;
       if(a>=b){right[y]=a;rightIdx[y]=y}else{right[y]=b;rightIdx[y]=rightIdx[y+1]}
     }
     for(let y=0;y<height;y++){
       const takeLeft=left[y]>=right[y];
       next[y]=2*scores[off+y]+(takeLeft?left[y]:right[y]);
       back[off+y]=takeLeft?leftIdx[y]:rightIdx[y];
     }
     prev.set(next);
   }
   if(x%36===0||x===width-1){
     let best=0;for(let y=1;y<height;y++)if(prev[y]>prev[best])best=y;
     onProgress?.({fraction:(x+1)/width,x:box.x+(x+.5)*box.w/width,y:box.y+(best+.5)*box.h/height});
     await yieldFrame();
   }
 }
 if(isCancelled?.())return null;
 let best=0;for(let y=1;y<height;y++)if(prev[y]>prev[best])best=y;
 const points=new Array(width);let reliable=0;
 for(let x=width-1;x>=0;x--){
   const value=scores[x*height+best];if(value>.34)reliable++;
   points[x]={x:box.x+(x+.5)*box.w/width,y:box.y+(best+.5)*box.h/height,score:value};
   if(x>0)best=back[x*height+best];
 }
 return {box:{...box},points,quality:reliable/width,beats:[],edited:false,
         signalConfirmed:false,wavesAnalyzed:false,wavesConfirmed:false,
         source:'experimental-local-viterbi'};
}

function findWave(y,lo,hi,minHeight){
 lo=Math.max(1,Math.floor(lo));hi=Math.min(y.length-2,Math.floor(hi));if(hi-lo<12)return null;
 const sm=smooth(y,Math.max(2,Math.round((hi-lo)/28)));
 // The baseline estimate uses the region median, not the photograph's center.
 const base=median(Array.from(sm.slice(lo,hi)).filter((_,j)=>j%3===0));
 let peak=-1,height=0;
 for(let i=lo+2;i<hi-2;i++){
   const h=Math.abs(sm[i]-base);
   if(h>height){peak=i;height=h}
 }
 if(peak<0||height<minHeight)return null;
 let on=peak,off=peak;
 while(on>lo&&Math.abs(sm[on]-base)>height*.20)on--;
 while(off<hi&&Math.abs(sm[off]-base)>height*.20)off++;
 return {on:on,peak:peak,off:off,height:height};
}
function delineate(result,pixelsPerSecond){
 const y=result.points.map(p=>p.y),n=y.length,step=result.box.w/n;
 const rate=Math.max(1,pixelsPerSecond/step);
 const samp=t=>Math.max(1,Math.round(rate*t));
 const short=smooth(y,samp(.010)),wide=smooth(y,samp(.042));
 const feature=new Float64Array(n),k=samp(.008);
 for(let i=k;i<n-k;i++){
   feature[i]=1.25*Math.abs(short[i+k]-short[i-k])/(2*k)+.33*Math.abs(short[i]-wide[i]);
 }
 const env=smooth(feature,Math.max(1,samp(.006)));
 const sample=[];let maximum=0;
 for(let i=0;i<n;i++){maximum=Math.max(maximum,env[i]);if(i%5===0)sample.push(env[i])}
 const m=median(sample),mad=median(sample.map(v=>Math.abs(v-m)));
 const limit=Math.max(maximum*.27,m+3.4*mad,.13),refractory=samp(.155);
 const candidates=[];
 for(let i=refractory;i<n-refractory;i++){
   if(env[i]<limit||env[i]<env[i-1]||env[i]<=env[i+1])continue;
   if(candidates.length&&i-candidates[candidates.length-1]<refractory){
     if(env[i]>env[candidates[candidates.length-1]])candidates[candidates.length-1]=i;
   }else candidates.push(i);
 }
 const beats=[];
 for(let j=0;j<candidates.length;j++){
   const center=candidates[j],window=samp(.042);
   const nearby=y.slice(Math.max(0,center-samp(.20)),Math.min(n,center+samp(.20)));
   const baseline=median(nearby.filter((_,idx)=>idx%3===0));
   let r=center,height=0;
   for(let i=Math.max(0,center-window);i<Math.min(n,center+window);i++){
     const h=Math.abs(short[i]-baseline);
     if(h>height){height=h;r=i}
   }
   if(height<1.6)continue;
   const ampLimit=.20*height,energyLimit=env[center]*.13;
   let qOn=r,qOff=r;
   while(qOn>Math.max(0,r-samp(.18))&&(Math.abs(short[qOn]-baseline)>ampLimit||env[qOn]>energyLimit))qOn--;
   while(qOff<Math.min(n-1,r+samp(.20))&&(Math.abs(short[qOff]-baseline)>ampLimit||env[qOff]>energyLimit))qOff++;
   if(qOff-qOn<samp(.016)){qOn=Math.max(0,r-samp(.023));qOff=Math.min(n-1,r+samp(.035))}
   const prior=candidates[j-1]||0,next=candidates[j+1]||n-1;
   const previousT=beats.length?beats[beats.length-1].tOff:null;
   const pLo=Math.max(prior+samp(.085),qOn-samp(.34),previousT!=null?previousT+samp(.05):0);
   const p=findWave(y,pLo,qOn-samp(.023),Math.max(1.7,height*.11));
   const t=findWave(y,qOff+samp(.028),Math.min(next-samp(.065),qOff+samp(.43)),Math.max(1.8,height*.13));
   beats.push({pOn:p?p.on:null,pPeak:p?p.peak:null,pOff:p?p.off:null,
     qOn:qOn,qPeak:r,qOff:qOff,tOn:t?t.on:null,tPeak:t?t.peak:null,tOff:t?t.off:null,
     quality:result.points[r].score,origin:'auto-candidate'});
 }
 return beats;
}
global.VetECGAuto={
 attach(api){
   const {$,state,calibrated,pxSec,svg,status,repaintOverview,refresh,scheduleAutoSave,pointFromEvent}=api;
   let data=null,selecting=false,drag=null,pickedColor=null,roi=null,processing=false,scan=null,jobVersion=0;
   const lang=(en,es)=>global.VetLang==='es'?es:en;
   const panel=document.createElement('section');
   panel.id='autoPanel';panel.className='multi-panel';
   panel.hidden=true;
   panel.innerHTML='<h3 id="autoTitle">Automatic ECG · Experimental</h3>'+
    '<p class="subtle" id="autoText">Select the whole lead-II strip. The turquoise overlay is the digitized trace; colored dots propose P, QRS and T boundaries.</p>'+
    '<div class="line" style="gap:6px;margin:9px 0;flex-wrap:wrap">'+
    '<button id="autoStart" class="primary">⌗ Select lead-II strip</button>'+ 
    '<button id="autoDetect" class="primary" disabled>◉ Detect signal</button>'+ 
    '<button id="autoConfirmSignal" disabled>✓ Confirm signal</button>'+ 
    '<button id="autoDetectWaves" disabled>⌁ Detect P/QRS/T</button>'+ 
    '<button id="autoConfirmWaves" disabled>✓ Confirm waves</button>'+  
    '<button id="autoInk">◉ Pick trace colour</button>'+ 
    '<button id="autoWaveEdit">✎ Correct trace</button>'+
    '<button id="autoFidEdit">◉ Correct waves</button>'+
    '<button id="autoRedetect">↻ Redetect waves</button>'+ 
    '<button id="autoReference">◎ Use manual reference</button>'+
    '<button id="autoClear">✕ Clear</button></div>'+
    '<div id="autoSummary" class="tags"></div>'+
    '<p id="autoFeedback" class="hint">No automatically reconstructed ECG yet.</p>'+
    '<p class="note">Research prototype, not clinically validated in dogs or cats. The detector proposes but does not diagnose P, QRS, T or arrhythmias. Incorrect or missing waves must be reviewed.</p>';
   $('viewer').parentElement.insertBefore(panel,$('viewer').nextSibling);
   const button=document.createElement('button');button.id='qAuto';
   button.title='Automatically digitize lead II';
   button.innerHTML='<span>⌁</span><small>Auto</small>';
   $('ecgQuickRail').insertBefore(button,$('ecgQuickRail').firstChild);
   const mini=document.createElement('nav');mini.id='autoMiniBar';mini.setAttribute('aria-label','Waveform correction tools');
   mini.innerHTML='<button id="autoMiniTrace">✎ Trace</button><button id="autoMiniWaves">◉ P/QRS/T</button><button id="autoMiniRedetect">↻</button>';
   $('viewer').parentElement.insertBefore(mini,$('viewer').nextSibling);
   const guide=document.createElement('section');
   guide.id='autoGuide';guide.hidden=true;guide.setAttribute('role','group');
   guide.innerHTML='<div class="auto-guide-message"><strong id="autoGuideStep"></strong><span id="autoGuideText"></span></div>'+
     '<button id="autoGuideAction" class="primary" type="button"></button>';
   $('viewer').parentElement.insertBefore(guide,$('viewer'));
   $('autoMiniTrace').onclick=()=>$('autoWaveEdit').click();
   $('autoMiniWaves').onclick=()=>$('autoFidEdit').click();
   $('autoMiniRedetect').onclick=()=>$('autoRedetect').click();
   const css=document.createElement('style');css.textContent=
    '#autoPanel{border-color:#278a91}#autoPanel .line button{flex:1;min-width:110px;font-size:12px}'+
    '#autoPanel button.active{background:#176e78;border-color:#5bf0e8}'+
    '#autoSummary{margin-top:8px}#autoFeedback{min-height:20px;line-height:1.55}'+
    '#autoMiniBar{display:none}'+
    '#autoGuide[hidden]{display:none!important}'+
    '#autoGuide{display:flex;align-items:center;gap:8px;justify-content:space-between;margin:5px 0;padding:7px 9px;'+
    'background:#103842;border:1px solid #2a898c;border-radius:10px;min-height:44px}'+
    '#autoGuide .auto-guide-message{display:grid;min-width:0;gap:2px;line-height:1.26}'+
    '#autoGuideStep{font-size:11px;color:#7af7e5}#autoGuideText{font-size:12px;color:#e3fcfc}'+
    '#autoGuideAction{flex:none;padding:7px 9px;font-size:12px;min-height:35px;max-width:45%;font-weight:650}'+
    '.auto-scan-beacon{animation:autoScanFlash .68s ease-in-out infinite alternate;'+
    'filter:drop-shadow(0 0 6px #67ffeb);pointer-events:none}'+
    '@keyframes autoScanFlash{from{opacity:.15}to{opacity:1}}'+
    '@media(prefers-reduced-motion:reduce){.auto-scan-beacon{animation:none;opacity:.85}}'+
    '@media(max-width:850px){body.ecg-loaded #viewer{height:calc(100dvh - 194px)}'+
    'body.ecg-loaded #ecgFocusHint{display:none}#autoGuide{padding:5px 7px;margin:3px 0;min-height:48px}'+
    '#autoGuideStep{font-size:10px}#autoGuideText{font-size:11px}'+
    '#autoGuideAction{min-height:39px;font-size:11px;max-width:41%}}'+
    '#autoMiniBar button.active{border-color:#5bf0e8;background:#176e78}'+
    '@media(max-width:850px){body.ecg-loaded #autoMiniBar.visible{display:flex;position:fixed;left:8px;right:75px;'+
    'bottom:calc(18px + env(safe-area-inset-bottom));z-index:44;align-items:center;gap:4px;'+
    'border:1px solid #347e84;border-radius:12px;padding:4px;background:#102d3ce8;backdrop-filter:blur(12px)}'+
    '#autoMiniBar button{font-size:11px;padding:5px 7px;min-height:38px;flex:1;white-space:nowrap}'+
    '#autoMiniBar button:last-child{flex:0 0 42px}}'+
    '@media(max-width:850px){body.ecg-loaded #ecgQuickRail{top:48%;gap:3px;padding:4px 2px;width:55px}'+
    'body.ecg-loaded #ecgQuickRail button{height:45px;min-height:45px;font-size:18px}'+
    '#autoPanel .line button{min-width:calc(50% - 6px)}}';
   document.head.append(css);
   const feedback=t=>$('autoFeedback').textContent=t;
   function getPoint(i){return data&&data.points[clamp(Math.round(i),0,data.points.length-1)]}

   /** One actionable instruction at a time; always visible above the ECG image. */
   function syncGuide(){
     guide.hidden=!state.image;
     if(!state.image)return;
     let number=0,title='',message='',action=null,label='',disabled=false;
     if(!calibrated()){
       number=2;title=lang('Calibrate 5 mm','Calibra 5 mm');
       message=lang('Zoom in if needed. Tap two vertical grid lines exactly 5 mm apart.',
         'Amplía si lo necesitas y toca dos líneas verticales de la retícula separadas 5 mm.');
       action='calibrate';label=lang('Calibrate','Calibrar');
     }else if(state.mode==='autoPickColor'){
       number=4;title=lang('Pick ECG ink colour','Selecciona el color del ECG');
       message=lang('Tap a dark point on the ECG trace, avoiding grid lines.',
         'Toca un punto oscuro de la línea ECG, evitando la cuadrícula.');
     }else if(processing){
       number=5;title=lang('Reading the ECG signal','Analizando la señal ECG');
       const percent=Math.round((scan?.fraction||0)*10)*10;
       message=lang('Flashing lights follow the ink while its path is reconstructed. '+percent+'% complete.',
         'Las luces intermitentes siguen la tinta mientras se reconstruye el trazado. '+percent+'% completado.');
       label=lang('● Analyzing','● Analizando');disabled=true;
     }else if(selecting){
       number=3;title=lang('Select lead-II strip','Selecciona la franja II');
       message=lang('Drag a rectangle around the entire strip, including the baseline.',
         'Arrastra un recuadro que abarque toda la franja, incluida la línea isoeléctrica.');
     }else if(!roi&&!data){
       number=3;title=lang('Choose lead II','Selecciona derivación II');
       message=lang('Check the lead selector, then mark the strip to analyze.',
         'Comprueba la derivación y delimita la franja que quieres analizar.');
       action='autoStart';label=lang('Select strip','Recuadrar');
     }else if(!data){
       number=4;title=lang('Ready to detect the signal','Listo para detectar la señal');
       message=lang('Optional: pick the ink colour. Then press Detect signal.',
         'Opcional: selecciona el color del trazado. Después pulsa Detectar señal.');
       action='autoDetect';label=lang('Detect signal','Detectar señal');
     }else if(!data.signalConfirmed){
       number=5;title=lang('Review the turquoise trace','Revisa la línea turquesa');
       message=lang('If the trace is wrong, use Correct trace or Pick ink colour. Confirm only when it follows the original.',
         'Si se desvía, utiliza Corregir señal o Elegir color. Confirma cuando coincida con el original.');
       action='autoConfirmSignal';label=lang('Confirm signal','Confirmar señal');
     }else if(!data.wavesAnalyzed){
       number=6;title=lang('Detect P, QRS and T','Detecta P, QRS y T');
       message=lang('The trace is confirmed. Now locate wave onsets, peaks and offsets.',
         'La señal está confirmada. Ahora localiza el comienzo, pico y final de cada onda.');
       action='autoDetectWaves';label=lang('Detect waves','Detectar ondas');
     }else if(!data.wavesConfirmed){
       number=7;title=lang('Correct detected waves','Corrige las ondas detectadas');
       message=lang('Review every P/QRS/T marker. Drag incorrect limits; use a manual reference if necessary.',
         'Revisa todos los puntos P/QRS/T. Corrige los límites y usa un complejo modelo si hace falta.');
       action='autoConfirmWaves';label=lang('Confirm waves','Confirmar ondas');
     }else{
       number=8;title=lang('Measurements ready for review','Mediciones listas para revisar');
       message=lang('Review provisional durations and heart rate; these results are not clinically validated.',
         'Revisa las duraciones y frecuencia provisionales; no son resultados validados clínicamente.');
       action='summary';label=lang('View measurements','Ver mediciones');
     }
     $('autoGuideStep').textContent=number+'/8 · '+title;
     $('autoGuideText').textContent=message;
     const c=$('autoGuideAction');
     c.hidden=!action&&!disabled;
     c.disabled=disabled;
     c.textContent=label;
     c.onclick=action==='summary'?()=>$('autoPanel').scrollIntoView({block:'start',behavior:'smooth'}):
       action?()=>$(action)?.click():null;
   }

   function summary(){
     $('autoPanel').hidden=!(state.image);
     button.disabled=!calibrated()||processing;
     $('autoStart').disabled=!calibrated()||processing;
     $('autoInk').disabled=!state.image||processing;
     $('autoDetect').disabled=!roi||!calibrated()||processing;
     $('autoConfirmSignal').disabled=!data||processing;
     $('autoDetectWaves').disabled=!data||!data.signalConfirmed||processing;
     $('autoConfirmWaves').disabled=!data?.wavesAnalyzed||processing;
     $('autoWaveEdit').disabled=!data||processing;
     $('autoFidEdit').disabled=!data?.wavesAnalyzed||processing;
     $('autoRedetect').disabled=!data?.signalConfirmed||processing;
     $('autoClear').disabled=(!data&&!roi)||processing;
     $('autoReference').disabled=!data?.wavesAnalyzed||processing||!state.marks.some(m=>m.confirmed&&m.type==='pqrst'&&m.lead==='II');
     $('autoWaveEdit').classList.toggle('active',state.mode==='autoTraceEdit');
     mini.classList.toggle('visible',!!data&&!processing);
     $('autoMiniWaves').disabled=!data?.wavesAnalyzed||processing;
     $('autoMiniRedetect').disabled=!data?.signalConfirmed||processing;
     $('autoMiniTrace').textContent=lang('✎ Trace','✎ Señal');
     $('autoMiniWaves').textContent=lang('◉ Waves','◉ Ondas');
     $('autoMiniTrace').classList.toggle('active',state.mode==='autoTraceEdit');
     $('autoMiniWaves').classList.toggle('active',state.mode==='autoFidEdit');
     $('autoFidEdit').classList.toggle('active',state.mode==='autoFidEdit');
     $('autoStart').textContent=lang('⌗ Select lead-II strip','⌗ Seleccionar franja de II');
     $('autoDetect').textContent=lang('◉ Detect signal','◉ Detectar señal');
     $('autoConfirmSignal').textContent=lang('✓ Confirm signal','✓ Confirmar señal');
     $('autoDetectWaves').textContent=lang('⌁ Detect P/QRS/T','⌁ Detectar P/QRS/T');
     $('autoConfirmWaves').textContent=lang('✓ Confirm waves','✓ Confirmar ondas');
     $('autoWaveEdit').textContent=lang('✎ Correct trace','✎ Corregir señal');
     $('autoInk').textContent=lang('◉ Pick trace colour','◉ Elegir color de señal');
     $('autoFidEdit').textContent=lang('◉ Correct waves','◉ Corregir ondas');
     $('autoRedetect').textContent=lang('↻ Redetect waves','↻ Redetectar ondas');
     $('autoReference').textContent=lang('◎ Use manual P–QRS–T','◎ Usar P–QRS–T manual');
     $('autoClear').textContent=lang('✕ Clear','✕ Borrar');
     $('autoTitle').textContent=lang('Automatic ECG · Experimental','ECG automático · Experimental');
     $('autoText').textContent=lang('Select a complete lead-II strip. Turquoise is the reconstructed trace; dots indicate candidate P, QRS and T boundaries.',
       'Selecciona toda una franja de II. Turquesa es la señal reconstruida; los puntos indican posibles límites de P, QRS y T.');
     $('autoSummary').replaceChildren();
     syncGuide();
     if(!data)return;
     const beats=data.beats,ps=pxSec()||1;
     const rr=[];for(let i=1;i<beats.length;i++)rr.push((beats[i].qPeak-beats[i-1].qPeak)*data.box.w/data.points.length/ps);
     const mean=rr.length?rr.reduce((a,b)=>a+b,0)/rr.length:null;
     const candidateSeconds=(start,end)=>{
       const vals=beats.map(b=>{
         if(b[start]==null||b[end]==null||b[end]<=b[start])return null;
         const value=(b[end]-b[start])*data.box.w/data.points.length/ps;
         return value>0&&value<.8?value:null;
       }).filter(x=>x!=null);
       return vals.length?(vals.reduce((a,b)=>a+b,0)/vals.length).toFixed(3)+' s (n='+vals.length+')':'—';
     };
     const items=[lang('Trace pixels','Píxeles trazados')+': '+data.points.length,
       lang('Signal','Señal')+': '+(data.signalConfirmed?
         lang('confirmed','confirmada'):lang('needs review','pendiente de revisión')),
       lang('QRS candidates','Candidatos QRS')+': '+beats.length,
       'P: '+beats.filter(b=>b.pPeak!=null).length+'/'+beats.length,
       'T: '+beats.filter(b=>b.tPeak!=null).length+'/'+beats.length,
       lang('Ink tracking quality','Calidad del seguimiento')+': '+(100*data.quality).toFixed(0)+'%',
       mean?lang('Candidate rate','Frecuencia candidata')+': '+(60/mean).toFixed(1)+' bpm':lang('RR unavailable','RR no disponible'),
       'P: '+candidateSeconds('pOn','pOff'),
       'PR: '+candidateSeconds('pOn','qOn'),
       'QRS: '+candidateSeconds('qOn','qOff'),
       'QT: '+candidateSeconds('qOn','tOff'),
       'T: '+candidateSeconds('tOn','tOff')];
     for(const item of (data.wavesAnalyzed?items:items.slice(0,2).concat(items.filter(x=>x.startsWith(lang('Ink tracking quality','Calidad del seguimiento')))))){const p=document.createElement('span');p.className='pill';p.textContent=item;$('autoSummary').appendChild(p)}
   }
   function render(root,lw){
     if(roi){
       svg('rect',{x:roi.x,y:roi.y,width:roi.w,height:roi.h,fill:'none',
         stroke:'#1bd8c9','stroke-opacity':'.48','stroke-dasharray':(8*lw)+' '+(6*lw),
         'stroke-width':Math.max(1.3,lw*1.7),'pointer-events':'none'},root);
     }
     if(scan){
       const trail=scan.trail||[];
       if(trail.length>1){
         const path=trail.map((p,i)=>(i?'L':'M')+p.x.toFixed(2)+' '+p.y.toFixed(2)).join(' ');
         svg('path',{d:path,stroke:'#6afee6','stroke-opacity':'.65',fill:'none',
           'stroke-width':3*lw,'stroke-linecap':'round','pointer-events':'none'},root);
       }
       for(let i=0;i<trail.length;i++){
         const p=trail[i],recent=trail.length-1-i;
         if(i%2!==0&&i!==trail.length-1)continue;
         svg('circle',{cx:p.x,cy:p.y,r:(4.4+Math.max(0,5-recent)*.8)*lw,
           fill:'#66ffee','fill-opacity':'.88',stroke:'#c5fff9','stroke-width':.5*lw,
           'class':'auto-scan-beacon','style':'animation-delay:-'+((recent%8)*.11).toFixed(2)+'s',
           'pointer-events':'none'},root);
       }
       if(trail.length){
         const p=trail[trail.length-1];
         svg('line',{x1:p.x,y1:roi.y,x2:p.x,y2:roi.y+roi.h,
           stroke:'#63ffee','stroke-width':1.2*lw,'stroke-opacity':'.52',
           'stroke-dasharray':(3*lw)+' '+(7*lw),'pointer-events':'none'},root);
       }
     }
     if(!data)return;
     const pts=data.points,stride=Math.max(1,Math.floor(pts.length/1600)),path=[];
     for(let i=0;i<pts.length;i+=stride)path.push((i?'L':'M')+pts[i].x.toFixed(2)+' '+pts[i].y.toFixed(2));
     const last=pts[pts.length-1];path.push('L'+last.x.toFixed(2)+' '+last.y.toFixed(2));
     svg('path',{d:path.join(' '),fill:'none',stroke:'#00d8cc','stroke-opacity':'.80',
       'stroke-width':Math.max(2,lw*2),'stroke-linecap':'round','pointer-events':'none'},root);
     const colors={p:'#95e098',q:'#ffd078',t:'#93b5ff'};
     const displayScale=Math.max(.07,(state.scale||1)*(state.zoom||1));
     const touchScale=clamp(1/displayScale,1,16);
     const fields=[['pOn','p',false],['pPeak','p',true],['pOff','p',false],
       ['qOn','q',false],['qPeak','q',true],['qOff','q',false],
       ['tOn','t',false],['tPeak','t',true],['tOff','t',false]];
     for(let bi=0;bi<data.beats.length;bi++){
       const beat=data.beats[bi];
       for(const entry of fields){
         const key=entry[0],value=beat[key];if(value==null)continue;
         const p=getPoint(value);if(!p)continue;
         svg('circle',{cx:p.x,cy:p.y,r:(entry[2]?4.2:2.7)*lw*touchScale,
           fill:colors[entry[1]],'fill-opacity':'.86',stroke:'#123242','stroke-width':.8*lw,
           'data-auto-beat':bi,'data-auto-field':key,
           'pointer-events':'none'},root);
         if(state.mode==='autoFidEdit'){
           svg('circle',{cx:p.x,cy:p.y,r:Math.max(14*lw*touchScale,7*lw),
             fill:'transparent','data-auto-beat':bi,'data-auto-field':key,
             'pointer-events':'all'},root);
         }
         if(entry[2]){
           const t=svg('text',{x:p.x,y:p.y-9*lw*touchScale,'text-anchor':'middle',fill:colors[entry[1]],
             'font-size':11*lw*touchScale,'font-weight':700,'pointer-events':'none'},root);
           t.textContent=entry[1]==='q'?'QRS':entry[1].toUpperCase();
         }
       }
     }
   }
   function nearest(x){return clamp(Math.round((x-data.box.x)/data.box.w*(data.points.length-1)),0,data.points.length-1)}
   function correctTrace(p){
     const idx=nearest(p.x),samples=data.points,dy=clamp(p.y-samples[idx].y,-data.box.h*.3,data.box.h*.3);
     const spread=Math.max(3,Math.round(.012*(pxSec()||1)*samples.length/data.box.w));
     for(let i=Math.max(0,idx-spread);i<Math.min(samples.length,idx+spread+1);i++){
       const weight=Math.exp(-.5*Math.pow((i-idx)/(spread*.5),2));
       samples[i].y=clamp(samples[i].y+dy*weight,data.box.y,data.box.y+data.box.h);
     }
     data.edited=true;data.signalConfirmed=false;data.wavesAnalyzed=false;
     data.wavesConfirmed=false;data.beats=[];repaintOverview();
   }
   function down(event,p){
     if(state.mode==='autoPickColor'&&state.image){
       event.preventDefault();event.stopPropagation();
       const sample=document.createElement('canvas');sample.width=5;sample.height=5;
       const context=sample.getContext('2d',{willReadFrequently:true});
       context.drawImage(state.image,p.x-2,p.y-2,5,5,0,0,5,5);
       const pix=context.getImageData(0,0,5,5).data;
       pickedColor=[pix[48],pix[49],pix[50]];
       state.mode='none';
       feedback(lang('Ink colour saved. Press Detect signal to reconstruct the selected strip.',
         'Color guardado. Pulsa Detectar señal para reconstruir la franja seleccionada.'));
       if(data){roi={...data.box};data=null}
       if(roi){summary();repaintOverview()}
       else start();
       return true;
     }
     if(!data)return false;
     const target=event.target.closest('[data-auto-field]');
     if(state.mode==='autoFidEdit'&&target){
       event.preventDefault();event.stopPropagation();
       drag={kind:'fid',beat:Number(target.dataset.autoBeat),field:target.dataset.autoField};
       $('overview').setPointerCapture(event.pointerId);return true;
     }
     if(state.mode==='autoTraceEdit'&&p.x>=data.box.x&&p.x<=data.box.x+data.box.w&&
       p.y>=data.box.y&&p.y<=data.box.y+data.box.h){
       event.preventDefault();event.stopPropagation();
       drag={kind:'trace'};$('overview').setPointerCapture(event.pointerId);correctTrace(p);return true;
     }
     return false;
   }
   function move(event,p){
     if(!drag)return false;if(!p)return true;
     if(drag.kind==='trace')correctTrace(p);
     else{
       const b=data.beats[drag.beat];if(b){b[drag.field]=nearest(p.x);b.origin='manually-corrected';data.wavesConfirmed=false}
       repaintOverview();
     }
     return true;
   }
   function up(){
     if(!drag)return false;drag=null;summary();scheduleAutoSave();return true;
   }
   function start(){
     if(processing)return;
     if(!calibrated()){
       const message=lang('Calibrate 5 mm first.','Primero calibra 5 mm.');
       feedback(message);status(message);return;
     }
     if($('lead').value!=='II'){
       const message=lang('Choose lead II in settings before selecting its strip.',
         'Selecciona la derivación II en Ajustes antes de recuadrar.');
       feedback(message);status(message);return;
     }
     ++jobVersion;selecting=true;roi=null;data=null;scan=null;state.mode='box';
     const msg=lang('Draw a rectangle around an entire lead-II strip, including its baseline.',
       'Recuadra una franja completa de II, incluida su línea isoeléctrica.');
     status(msg);feedback(msg);summary();repaintOverview();
   }
   function process(box){
     // The rectangle is selected, but no signal or waves are analyzed yet.
     ++jobVersion;selecting=false;processing=false;state.mode='none';
     roi={...box};data=null;scan=null;
     const msg=lang('Strip selected. Optionally pick the ink colour, then press Detect signal.',
       'Franja seleccionada. Puedes elegir el color de la tinta y después pulsar Detectar señal.');
     feedback(msg);status(msg);summary();repaintOverview();
   }
   async function detectSignal(){
     if(processing||!roi||!calibrated())return;
     const job=++jobVersion,sourceImage=state.image;
     processing=true;scan={box:{...roi},fraction:0,trail:[]};data=null;state.mode='none';
     const message=lang('Detecting signal: flashing lights indicate actual scanning progress.',
       'Detectando señal: las luces intermitentes indican el avance real del análisis.');
     feedback(message);status(message);summary();repaintOverview();
     try{
       const recognized=await traceImageProgressive(sourceImage,roi,pickedColor,(progress)=>{
         if(job!==jobVersion)return;
         scan.fraction=progress.fraction;
         scan.trail.push({x:progress.x,y:progress.y});
         if(scan.trail.length>22)scan.trail.shift();
         // The 36-column batches yield to WebKit before advancing, so lights visibly animate.
         repaintOverview();syncGuide();
       },()=>job!==jobVersion||state.image!==sourceImage);
       if(job!==jobVersion||!recognized)return;
       data=recognized;roi={...recognized.box};
       feedback(data.quality<.35?
         lang('LOW QUALITY: possible grid tracking. Select the ink colour or a narrower lead-II region, then Detect signal again.',
           'CALIDAD BAJA: podría estar siguiendo la cuadrícula. Selecciona la tinta o recorta mejor II y repite la detección.'):
         lang('Turquoise trace reconstructed. Correct any mismatch, then press Confirm signal. Wave detection has NOT started.',
           'Línea turquesa reconstruida. Corrige cualquier desviación y pulsa Confirmar señal. Las ondas AÚN NO se han detectado.'));
       status(lang('Trace ready: compare turquoise line with original ECG.',
         'Señal reconstruida: compara la línea turquesa con el ECG original.'));
     }catch(error){
       if(job!==jobVersion)return;
       data=null;
       feedback(lang('Could not reconstruct the selected strip: ',
         'No se pudo reconstruir la franja: ')+String(error?.message||error));
     }finally{
       if(job===jobVersion){processing=false;scan=null;summary();repaintOverview()}
     }
   }
   function confirmSignal(){
     if(!data||processing)return;
     data.signalConfirmed=true;
     data.wavesAnalyzed=false;data.wavesConfirmed=false;data.beats=[];
     state.mode='none';
     summary();repaintOverview();scheduleAutoSave();
     feedback(lang('Signal confirmed. Next: detect candidate P, QRS and T waves.',
       'Señal confirmada. Siguiente paso: detectar candidatos P, QRS y T.'));
   }
   function detectWaves(){
     if(!data?.signalConfirmed||processing)return;
     data.beats=delineate(data,pxSec());
     data.wavesAnalyzed=true;data.wavesConfirmed=false;
     state.mode='none';
     summary();repaintOverview();scheduleAutoSave();
     feedback(lang('Wave candidates identified. Review and correct P, QRS and T onsets, peaks and offsets.',
       'Ondas candidatas identificadas. Revisa y corrige comienzos, picos y finales de P, QRS y T.'));
   }
   function confirmWaves(){
     if(!data?.wavesAnalyzed||processing)return;
     if(!data.beats.length){
       feedback(lang('No QRS candidates were found. Correct the signal and retry before confirming.',
         'No se encontraron QRS. Corrige la señal y repite la detección antes de confirmar.'));return;
     }
     data.wavesConfirmed=true;state.mode='none';
     summary();repaintOverview();scheduleAutoSave();
     feedback(lang('Wave annotations marked as reviewed. Measurements are provisional and require veterinary validation.',
       'Ondas marcadas como revisadas. Las mediciones son provisionales y requieren validación veterinaria.'));
   }
   $('autoDetect').onclick=detectSignal;
   $('autoConfirmSignal').onclick=confirmSignal;
   $('autoDetectWaves').onclick=detectWaves;
   $('autoConfirmWaves').onclick=confirmWaves;
   button.onclick=start;$('autoStart').onclick=start;
   $('autoInk').onclick=()=>{
     if(!state.image){feedback(lang('Import an ECG first.','Primero importa un ECG.'));return}
     state.mode='autoPickColor';
     const msg=lang('Tap a dark ECG ink pixel (not the colored grid).',
       'Toca un píxel de la señal del ECG, no de la cuadrícula.');
     feedback(msg);status(msg);summary();repaintOverview();
   };
   $('autoWaveEdit').onclick=()=>{
     state.mode=state.mode==='autoTraceEdit'?'none':'autoTraceEdit';summary();repaintOverview();
     feedback(lang('Drag turquoise trace onto original ink; redetect waves after corrections.',
       'Arrastra la señal turquesa hacia el trazado original; después redetecta las ondas.'));
   };
   $('autoFidEdit').onclick=()=>{
     state.mode=state.mode==='autoFidEdit'?'none':'autoFidEdit';summary();repaintOverview();
     feedback(lang('Drag colored wave dots horizontally to correct onset, peak, end.',
       'Arrastra los puntos de las ondas horizontalmente para corregir sus límites y picos.'));
   };
   $('autoRedetect').onclick=()=>{
     if(!data?.signalConfirmed)return;
     detectWaves();
     feedback(lang('Wave candidates recalculated; earlier manual annotations were replaced.',
       'Ondas recalculadas; las correcciones anteriores de las marcas se han reemplazado.'));
   };

   $('autoReference').onclick=()=>{
     if(!data)return;
     const ref=state.marks.find(m=>m.confirmed&&m.type==='pqrst'&&m.lead==='II'&&
       m.x>=data.box.x&&m.x<=data.box.x+data.box.w);
     if(!ref){
       feedback(lang('Confirm a manual P–QRS–T within the selected lead-II strip first.',
         'Primero confirma un P–QRS–T manual en esta franja de derivación II.'));return;
     }
     const step=data.box.w/data.points.length,pps=pxSec()||1;
     const samplesPerSecond=pps/step;
     const s=t=>Math.max(1,Math.round(t*samplesPerSecond));
     const rp=ref.p||{},qx=ref.x+(rp.pW+rp.gap+rp.qW*.44)*pps;
     const referenceIndex=nearest(qx);
     const y=data.points.map(p=>p.y);
     const sampleOffsets=[];
     for(let sec=-.25;sec<=.37;sec+=.012)sampleOffsets.push(Math.round(sec*samplesPerSecond));
     const vector=(idx)=>sampleOffsets.map(d=>y[clamp(idx+d,0,y.length-1)]);
     const reference=vector(referenceIndex),norm=a=>{
       const mu=a.reduce((x,v)=>x+v,0)/a.length;
       const centered=a.map(v=>v-mu);
       const mag=Math.sqrt(centered.reduce((x,v)=>x+v*v,0));
       return mag>1?centered.map(v=>v/mag):null;
     };
     const refNorm=norm(reference);
     if(!refNorm){
       feedback(lang('The reference waveform is too flat to compare.',
         'El complejo de referencia tiene amplitud insuficiente para compararlo.'));return;
     }
     const shiftField=(beat,field,predicted,tol)=>{
       if(beat[field]==null||!Number.isFinite(predicted))return false;
       if(Math.abs(beat[field]-predicted)>tol)return false;
       beat[field]=clamp(Math.round(predicted),0,y.length-1);return true;
     };
     // Similar beats retain independent P/T absence decisions: no wave is invented.
     let matched=0,corrected=0;data.wavesConfirmed=false;
     for(const beat of data.beats){
       const wave=norm(vector(beat.qPeak));if(!wave)continue;
       const corr=refNorm.reduce((sum,v,i)=>sum+v*wave[i],0);
       if(corr<.82)continue;
       matched++;beat.referenceCorrelation=Math.round(corr*100)/100;
       const offset=beat.qPeak-referenceIndex;
       const expected=(secs)=>nearest(ref.x+secs*pps)+offset;
       const boundaries={
         pOn:expected(0),pPeak:expected(rp.pW*.47),pOff:expected(rp.pW),
         qOn:expected(rp.pW+rp.gap),qOff:expected(rp.pW+rp.gap+rp.qW),
         tOn:expected(rp.pW+rp.gap+rp.qW+rp.st),
         tPeak:expected(rp.pW+rp.gap+rp.qW+rp.st+rp.tW*.5),
         tOff:expected(rp.pW+rp.gap+rp.qW+rp.st+rp.tW)
       };
       for(const key of Object.keys(boundaries)){
         const tolerance=key.startsWith('q')?s(.045):s(.08);
         if(shiftField(beat,key,boundaries[key],tolerance))corrected++;
       }
       beat.origin='reference-assisted; review required';
     }
     repaintOverview();summary();scheduleAutoSave();
     feedback(lang('Reference matched '+matched+' beat(s); '+corrected+' existing boundaries refined. Missing P/T waves were NOT invented. Verify every result.',
       'Referencia coincidente en '+matched+' latido(s); '+corrected+' límites existentes ajustados. NO se han inventado ondas P/T ausentes. Revisa los resultados.'));
   };
   $('autoClear').onclick=()=>{
     ++jobVersion;data=null;roi=null;scan=null;processing=false;selecting=false;drag=null;
     if(['autoTraceEdit','autoFidEdit'].includes(state.mode))state.mode='none';
     summary();repaintOverview();scheduleAutoSave();
     feedback(lang('Automatic overlay cleared; manual annotations preserved.',
       'Se ha eliminado la superposición automática; se conservan las marcas manuales.'));
   };
   summary();
   return {get selecting(){return selecting},process:process,render:render,summary:summary,down:down,move:move,up:up,
     reset(){++jobVersion;data=null;roi=null;processing=false;scan=null;selecting=false;drag=null;pickedColor=null;summary()},
     serialize(){return data?JSON.parse(JSON.stringify(data)):null},
     restore(value){++jobVersion;processing=false;scan=null;selecting=false;
       data=value&&Array.isArray(value.points)?value:null;
       roi=data?.box?{...data.box}:null;summary()}};
 }
};
})(window);
