import {Midi} from '@tonejs/midi'
import {unzipSync} from 'fflate'
import dicom from 'dicom-parser'
import Papa from 'papaparse'
import hljs from 'highlight.js/lib/common'
import {marked} from 'marked'
import DOMPurify from 'dompurify'
const root=document.querySelector('main')
const esc=v=>String(v??'').replace(/[&<>"']/g,x=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[x]))
const card=s=>'<section>'+s+'</section>', line=(a,b)=>'<div class="row"><b>'+esc(a)+'</b><span>'+esc(b)+'</span></div>'
const xml=s=>{let doc=new DOMParser().parseFromString(s,'application/xml');if(doc.querySelector('parsererror'))throw Error('Unreadable XML');return doc}
const all=(doc,key)=>Array.from(doc.getElementsByTagNameNS('*',key))
const first=(doc,key)=>all(doc,key)[0]?.textContent??''
const decode=a=>new TextDecoder(a[0]===255&&a[1]===254?'utf-16le':a[0]===254&&a[1]===255?'utf-16be':'utf-8').decode(a)
function pages(items,render,label='Page'){
 if(!items.length)throw Error('No readable entries')
 let i=0
 function draw(){
  const body=render(items[i],i)
  root.innerHTML=heading+'<nav><button id="prev" '+(i?'':'disabled')+'>←</button>'+esc(label)+' '+(i+1)+' / '+items.length+'<button id="next" '+(i+1===items.length?'disabled':'')+'>→</button></nav>'+body
  document.querySelector('#prev').onclick=()=>{if(i){i--;draw()}}
  document.querySelector('#next').onclick=()=>{if(i+1<items.length){i++;draw()}}
 }
 draw()
}
let heading=''
function columnLabel(n){
 let label=''
 while(n>0){label=String.fromCharCode(65+(n-1)%26)+label;n=Math.floor((n-1)/26)}
 return label
}
function table(rows,offset=0){
 const cols=rows.reduce((v,r)=>Math.max(v,r.length),0)
 const headers=Array.from({length:cols},(_,i)=>'<th>'+columnLabel(i+1)+'</th>').join('')
 let cells=0
 return card('<table><thead><tr><th></th>'+headers+'</tr></thead><tbody>'+rows.map((r,i)=>{
  cells+=r.length
  if(cells>500000)throw Error('Table is too large for the preview')
  return '<tr><th>'+(r.lineNumber||i+1+offset)+'</th>'+Array.from(r,x=>'<td>'+esc(x)+'</td>').join('')+'</tr>'
 }).join('')+'</tbody></table>')
}
function musicXML(data){
 const d=xml(decode(data)), midi=new Midi()
 for(const part of all(d,'part')){
  const track=midi.addTrack()
  let at=0,prev=0,division=1
  for(const measure of all(part,'measure'))for(const el of measure.children){
   if(el.localName==='attributes')division=Number(first(el,'divisions'))||division
   const durationTicks=Math.round(Number(first(el,'duration'))/division*midi.header.ppq)
   if(el.localName==='backup')at=Math.max(0,at-durationTicks)
   if(el.localName==='forward')at+=durationTicks
   if(el.localName!=='note')continue
   const chord=all(el,'chord').length>0
   const pitch=({C:0,D:2,E:4,F:5,G:7,A:9,B:11})[first(el,'step')]+12*(1+Number(first(el,'octave')))+Number(first(el,'alter'))
   if(pitch>=0&&pitch<=127)track.addNote({midi:pitch,ticks:chord?prev:at,durationTicks,velocity:.8})
   if(!chord){prev=at;at+=durationTicks}
  }
 }
 return midi
}
function score(data,isXML=false){
 const midi=isXML?musicXML(data):new Midi(data), ppq=midi.header.ppq
 const notes=midi.tracks.flatMap((t,i)=>t.notes.map(n=>({n,i}))).sort((a,b)=>a.n.ticks-b.n.ticks)
 if(!notes.length)throw Error('No note events')
 const groups=new Map()
 for(let {n,i} of notes){
  const k=Math.floor(n.ticks/(ppq*12))
  if(!groups.has(k)) groups.set(k,[])
  groups.get(k).push({n,i})
 }
 pages([...groups],([k,group])=>{
  let top=18,bottom=293
  for(const {n} of group){
   const m=n.midi,step=Math.floor(m/12)*7+[0,0,1,1,2,3,3,4,4,5,5,6][m%12]
   const y=(m>=60?124:244)-6*(step-(m>=60?37:25))
   top=Math.min(top,y-50);bottom=Math.max(bottom,y+25)
  }
  let svg='<svg style="min-width:580px" viewBox="0 '+top+' 960 '+(bottom-top)+'" xmlns="http://www.w3.org/2000/svg">' 
  for(let y of [76,196]){
   for(let j=0;j<5;j++)svg+='<path stroke="currentColor" opacity=".5" d="M22 '+(y+12*j)+'H940"/>'
   svg+='<text x="25" y="'+(y+40)+'" fill="currentColor" font-family="Apple Symbols,serif" font-size="60">'+(y===76?'𝄞':'𝄢')+'</text>'
  }
  for(let j=0;j<=12;j++)svg+='<path stroke="currentColor" opacity=".15" d="M'+(78+71*j)+' 76v168"/>'
  for(let {n,i} of group){
   const m=n.midi,x=86+(n.ticks/ppq-12*k)*71,step=Math.floor(m/12)*7+[0,0,1,1,2,3,3,4,4,5,5,6][m%12]
   const y=(m>=60?124:244)-6*(step-(m>=60?37:25)), base=m>=60?76:196
   const beats=n.durationTicks/ppq, color=['#238beb','#0fa48a','#b65fc9','#e17c2c'][i%4]
   svg+='<g stroke="'+color+'" fill="'+color+'" stroke-width="1.7"><title>'+esc(n.name)+' · '+beats.toFixed(2)+' beats</title>'
   for(let l=base-12;l>=y;l-=12)svg+='<path d="M'+(x-12)+' '+l+'h24"/>'
   for(let l=base+60;l<=y;l+=12)svg+='<path d="M'+(x-12)+' '+l+'h24"/>'
   if(n.name.includes('#'))svg+='<text stroke="none" font-size="19" x="'+(x-19)+'" y="'+(y+6)+'">♯</text>'
   svg+='<ellipse cx="'+x+'" cy="'+y+'" rx="7" ry="5" transform="rotate(-19 '+x+' '+y+')" fill="'+(beats>=2?'none':color)+'"/>'
   if(beats<4)svg+='<path d="M'+(x+6)+' '+(y-2)+'v-32'+(beats<1?'q12 8 6 15':'')+'" fill="none"/>'
   svg+='</g>'
  }
  return card('<b>'+notes.length+(notes.length===1?' note · ':' notes · ')+midi.tracks.length+(midi.tracks.length===1?' track · ':' tracks · ')+Math.round(midi.header.tempos[0]?.bpm||120)+' BPM</b>'+svg+'</svg>')+table([['Pitch','Start (s)','Length (s)','Track','Velocity'],...group.map(({n,i})=>[n.name,n.time.toFixed(3),n.duration.toFixed(3),i+1,Math.round(n.velocity*127)])])
 },'Staff')
}
function book(data,e){
 let total=0
 const files=unzipSync(data,{filter:f=>{
  if(!/\.(x?html?|xml|opf)$/i.test(f.name))return false
  total+=f.originalSize
  if(total>48e6||f.originalSize>16e6)throw Error('Document is too large for this preview')
  return true
 }})
 const keys=Object.keys(files).sort((a,b)=>a.localeCompare(b,'en',{numeric:true}))
 const read=k=>decode(files[k]), doc=k=>xml(read(k))
 if(e==='epub'){
  let chapters=keys.filter(x=>/\.x?html?$/i.test(x))
  const opf=keys.find(x=>x.endsWith('.opf'))
  if(opf){
   const d=doc(opf),items=new Map(all(d,'item').map(x=>[x.id,x.getAttribute('href')]))
   const spine=all(d,'itemref').map(x=>items.get(x.getAttribute('idref'))).filter(Boolean).map(h=>decodeURIComponent(new URL(h,'https://book.invalid/'+opf).pathname.slice(1))).filter(k=>files[k])
   if(spine.length)chapters=spine
  }
  pages(chapters,k=>'<article>'+esc(new DOMParser().parseFromString(read(k),'text/html').body.textContent.trim())+'</article>','Chapter')
 }else if(e==='pptx'||e==='odp'){
  const slides=e==='odp'?all(doc('content.xml'),'page'):keys.filter(k=>/^ppt\/slides\/slide\d+\.xml$/.test(k)).map(doc)
  pages(slides,d=>{let ps=all(d,'p').map(p=>p.textContent.trim()).filter(Boolean);return card('<div class="slide"><h2>'+esc(ps.shift()||'No slide text')+'</h2>'+ps.map(t=>'<p>'+esc(t)+'</p>').join('')+'</div>')},'Slide')
 }else if(e==='ods'){
  pages(all(doc('content.xml'),'table'),d=>table(all(d,'table-row').map(r=>all(r,'table-cell').map(c=>c.textContent))),'Sheet')
 }else{
  const shared=files['xl/sharedStrings.xml']?all(doc('xl/sharedStrings.xml'),'si').map(s=>s.textContent):[]
  pages(keys.filter(k=>/^xl\/worksheets\/sheet\d+\.xml$/.test(k)),k=>table(all(doc(k),'row').map(r=>{
   let row=[];row.lineNumber=Number(r.getAttribute("r"))||0
   for(const c of all(r,'c')){
    let col=0;for(const a of (c.getAttribute('r')||'').match(/[A-Z]/g)||[])col=col*26+a.charCodeAt(0)-64
    const v=first(c,'v'),t=c.getAttribute('t')
    row[Math.min(16383,col?col-1:row.length)]=t==='b'?(v==='1'?'TRUE':'FALSE'):t==='s'?shared[Number(v)]:t==='inlineStr'?first(c,'t'):v||first(c,'f')
   }return row
  })),'Sheet')
 }
}
function diagram(s,e,bytes){
 let paths=[]
 if(e==='geojson'||e==='json'){
  const walk=o=>{if(Array.isArray(o)){if(Array.isArray(o[0])&&typeof o[0][0]==='number')paths.push(o);else if(typeof o[0]==='number')paths.push([o]);else o.forEach(walk)}else if(o)walk(o.features||o.geometry||o.geometries||o.coordinates)}
  walk(JSON.parse(s))
 }else if(e==='gpx'||e==='kml'){
  const d=xml(s)
  if(e==='gpx')paths.push(['trkpt','rtept','wpt'].flatMap(k=>all(d,k)).map(p=>[+p.getAttribute('lon'),+p.getAttribute('lat')]))
  else paths=all(d,'coordinates').map(c=>c.textContent.trim().split(/\s+/).map(v=>v.split(',').map(Number)))
 }else if(e==='stl'&&bytes.length>=84&&84+new DataView(bytes.buffer).getUint32(80,true)*50===bytes.length){
  const view=new DataView(bytes.buffer)
  if(bytes.length>5000084)throw Error('Too many triangles')
  for(let offset=96;offset<bytes.length;offset+=50){
   const triangle=[0,12,24].map(d=>[view.getFloat32(offset+d,true),view.getFloat32(offset+d+4,true)])
   paths.push([...triangle,triangle[0]])
  }
 }else if(e==='obj'||e==='stl'){
  let vertices=[]
  for(const l of s.split(/\r?\n/)){
   const [op,...v]=l.trim().split(/\s+/)
   if(op==='v'||op==='vertex')vertices.push(v.map(Number))
   if(op==='vertex'&&vertices.length===3){paths.push([...vertices,vertices[0]]);vertices=[]}
   if(op==='f'||op==='l'){let p=v.map(x=>vertices[parseInt(x)-1]).filter(Boolean);if(p.length)paths.push([...p,p[0]])}
  }
 }else{
  const a=s.trim().split(/\r?\n/).map(x=>x.trim())
  let t='',r={}
  function finish(){
   if(t==='LINE')paths.push([[r[10],r[20]],[r[11],r[21]]])
   if(t==='CIRCLE')paths.push(Array.from({length:65},(_,i)=>[r[10]+r[40]*Math.cos(i*Math.PI/32),r[20]+r[40]*Math.sin(i*Math.PI/32)]))
  }
  for(let i=0;i<a.length;i+=2)if(a[i]==='0'){finish();t=a[i+1];r={}}else r[a[i]]=Number(a[i+1])
  finish()
 }
 let minX=Infinity,minY=Infinity,maxX=-Infinity,maxY=-Infinity,count=0
 paths=paths.map(p=>p.filter(([x,y])=>Number.isFinite(x)&&Number.isFinite(y))).filter(p=>p.length)
 for(const p of paths)for(const [x,y] of p){minX=Math.min(x,minX);minY=Math.min(y,minY);maxX=Math.max(x,maxX);maxY=Math.max(y,maxY);count++}
 if(!count)throw Error('No supported geometry')
 const scale=Math.min(840/(maxX-minX||1e-10),420/(maxY-minY||1e-10))
 const pos=([x,y])=>[450+(x-(minX+maxX)/2)*scale,240-(y-(maxY+minY)/2)*scale]
 return card('<b>'+count+(count===1?' point':' points')+' · XY projection</b><svg viewBox="0 0 900 480">'+paths.map(p=>{
 const [x,y]=pos(p[0]);return '<circle r="4" cx="'+x+'" cy="'+y+'" fill="#1c9e92"/><polyline stroke="#3387ec" fill="none" stroke-width="2" points="'+p.map(v=>pos(v).join(',')).join(' ')+'"/>'}).join('')+'</svg>')
}
function science(b,e){
 let v=new DataView(b.buffer,b.byteOffset,b.byteLength),offset=0,w,h,z=1,fmt,little=true,info='',inverse=false
 if(e==='dcm'||e==='dicom'){
  const d=dicom.parseDicom(b),p=d.elements.x7fe00010
  w=d.uint16('x00280011');h=d.uint16('x00280010')
  info=line('Modality',d.string('x00080060')||'Unspecified')+line('Dimensions',w+' × '+h)+line('Encoding',d.string('x00020010'))
  if(!p||p.encapsulatedPixelData||d.uint16('x00280002')!==1)return card(info+line('Preview','Only uncompressed grayscale pixels are supported'))
  little=d.string('x00020010')!=='1.2.840.10008.1.2.2'
  offset=p.dataOffset;fmt=(d.uint16('x00280103')?'i':'u')+d.uint16('x00280100')/8
  inverse=d.string('x00280004')==='MONOCHROME1';z=Number(d.string('x00280008')||1)
 }else if(e==='nii'){
  little=v.getInt32(0,true)===348
  if(v.getInt32(0,little)!==348)throw Error('Expected NIfTI-1')
  w=v.getInt16(42,little);h=v.getInt16(44,little);z=v.getInt16(46,little)||1
  fmt=({2:'u1',4:'i2',8:'i4',16:'f4',64:'f8',512:'u2'})[v.getInt16(70,little)]
  offset=v.getFloat32(108,little)
 }else if(e==='fits'||e==='fit'){
  const headers={}
  little=false
  for(;offset+80<=b.length;){let l=decode(b.subarray(offset,offset+80));offset+=80;let k=l.slice(0,8).trim();if(k==='END')break;headers[k]=parseFloat(l.slice(10))}
  offset=Math.ceil(offset/2880)*2880;w=headers.NAXIS1;h=headers.NAXIS2;z=headers.NAXIS3||1
  fmt=({8:'u1',16:'i2',32:'i4','-32':'f4','-64':'f8'})[headers.BITPIX]
 }else{
  offset=b[6]===1?10+v.getUint16(8,true):12+v.getUint32(8,true)
  const s=decode(b.slice(8,offset)),shape=s.match(/shape['"]\s*:\s*\(([^)]*)/)[1].split(',').map(Number).filter(Boolean)
  const m=s.match(/descr['"]\s*:\s*['"]([<>|])([iuf]\d)/);little=m[1]!=='>';fmt=m[2]
  w=shape.pop();h=shape.pop()||1;z=shape.pop()||1
 }
 const method=({u1:'getUint8',i1:'getInt8',u2:'getUint16',i2:'getInt16',i4:'getInt32',u4:'getUint32',f4:'getFloat32',f8:'getFloat64'})[fmt]
 if(!method||!(w>0&&h>0&&z>0&&w<=16384&&h<=16384&&w*h<=16000000&&offset>=0&&Number.isInteger(z))||offset+w*h*z*Number(fmt[1])>b.length)throw Error('Unsupported dimensions or pixel format')
 root.innerHTML+=card(info+line('Array',w+' × '+h+' × '+z+' · '+fmt)+'<nav><label id="slice"></label><input id="index" type="range" min="0" max="'+(z-1)+'" value="'+Math.floor(z/2)+'"></nav><canvas></canvas><div id="values"></div>')+(e==='dcm'||e==='dicom'||e==='nii'?'<p>Uncalibrated sample pixels · For file inspection only. Do not use for diagnosis.</p>':'')
 const canvas=root.querySelector('canvas'),input=root.querySelector('#index')
 canvas.width=w;canvas.height=h;canvas.style.width='min(100%, 660px)';canvas.style.imageRendering='pixelated'
 const draw=()=>{
 const ctx=canvas.getContext('2d'),image=ctx.createImageData(w,h),n=w*h
 const get=i=>v[method](offset+(+input.value*n+i)*Number(fmt[1]),little)
 let lo=Infinity,hi=-Infinity
 for(let i=0;i<n;i++){let x=get(i);if(Number.isFinite(x)){lo=Math.min(lo,x);hi=Math.max(hi,x)}}
 for(let i=0;i<n;i++){let c=255*(get(i)-lo)/(hi-lo||1);image.data.fill(inverse?255-c:c,4*i,4*i+3);image.data[4*i+3]=255}
 ctx.putImageData(image,0,0)
 root.querySelector('#slice').textContent='Slice '+(+input.value+1)+' of '+z+' · Range '+lo+' – '+hi
 root.querySelector('#values').innerHTML=n<=10000?table(Array.from({length:h},(_,r)=>Array.from({length:w},(_,c)=>get(r*w+c)))):''
 }
 input.oninput=draw;draw()
}
function fontSheet(bytes){
 if(decode(bytes.subarray(0,4))==='ttcf'){
  const source=new DataView(bytes.buffer)
  const start=source.getUint32(12),n=source.getUint16(start+4)
  const directory=12+n*16
  let cursor=directory
  const font=new Uint8Array(bytes.length+directory+4*n)
  const target=new DataView(font.buffer)
  font.set(bytes.subarray(start,start+directory))
  for(let i=0;i<n;i++){
   const slot=20+i*16,at=source.getUint32(start+slot),len=source.getUint32(start+slot+4)
   if(at+len>bytes.length||cursor+len>font.length)throw Error('Invalid font table')
   target.setUint32(slot,cursor)
   font.set(bytes.subarray(at,at+len),cursor)
   cursor+=Math.ceil(len/4)*4
  }
  bytes=font.slice(0,cursor)
 }
 let face=new FontFace('Specimen',bytes.buffer)
 document.fonts.clear();document.fonts.add(face)
 root.innerHTML+=card('<div style="font:clamp(32px,7vw,64px) Specimen">Aa Bb Cc 123</div><textarea aria-label="Type a sample" style="font:clamp(19px,3vw,32px) Specimen;width:100%;border:0;background:var(--bg);color:inherit;padding:8px;resize:vertical;border-radius:8px" rows="3">The quick brown fox jumps over the lazy dog.</textarea>'+
 '<div class="grid">'+Array.from({length:94},(_,i)=>'<div class="glyph"><div style="font:34px Specimen">'+esc(String.fromCharCode(i+33))+'</div><small>U+'+(i+33).toString(16).padStart(4,'0')+'</small></div>').join('')+'</div>')
 return face.load()
}
function code(s,e){
 const lang=({py:'python',js:'javascript',ts:'typescript',sh:'bash',zsh:'bash',rb:'ruby',yml:'yaml',ps1:'powershell',rs:'rust',cs:'csharp',h:'cpp',html:'xml',svg:'xml'})[e]||e
 const colored=hljs.getLanguage(lang)&&s.length<500000?hljs.highlight(s,{language:lang}).value:esc(s)
 return card('<b>'+esc(lang||'Plain text')+' · '+s.split('\n').length+' lines</b><pre>'+colored+'</pre>')
}
window.inspectFile=async function(payload){
 const {name,ext:e,data,rows,kind,wrap,size}=payload
 const raw=atob(data||''), b=new Uint8Array(raw.length)
 for(let i=0;i<raw.length;i++)b[i]=raw.charCodeAt(i)
 if(payload.reduceMotion)root.style.animation="none"
 document.body.style.fontSize=(size||15)+'px'
 heading='<small>GLIMPSE　/　'+esc((kind||e||'File').toUpperCase())+'</small><h1>'+esc(name)+'</h1>'
 root.innerHTML=heading
 try{
 let body
 if(rows){
 body=card(rows.map(([a,b],i)=>'<button class="row" data-index="'+i+'"><b>'+esc(a)+'</b>'+esc(b)+'</button>').join('')||'Empty folder')
 }else if(['mid','midi','musicxml'].includes(e)){score(b,e==='musicxml')}
 else if(['epub','pptx','odp','xlsx','xlsm','ods'].includes(e))book(b,e)
 else if(['dcm','dicom','nii','fits','fit','npy'].includes(e)){body=science(b,e)}
 else if(['woff','woff2','ttf','otf','ttc'].includes(e)){await fontSheet(b)}
 else if(kind==='Info')body=card(payload.details.map(x=>line(...x)).join(''))
 else {
 const s=decode(b)
 if(e==='csv'||e==='tsv'){
 const rows=Papa.parse(s,{delimiter:e==='tsv'?'\t':',',skipEmptyLines:true}).data
 pages(Array.from({length:Math.ceil(rows.length/250)},(_,i)=>rows.slice(i*250,(i+1)*250)),(rows,i)=>table(rows,i*250))
 }else if(['kml','gpx','geojson','obj','stl','dxf'].includes(e))body=diagram(s,e,b)
 else if(e==='ics'||e==='ical'){
 const events=s.replace(/\r?\n[ \t]/g,'').split('BEGIN:VEVENT').slice(1)
 if(!events.length)throw Error('No events')
 body=events.map(t=>{let fields=t.split('END:VEVENT')[0].split(/\r?\n/).map(l=>[l.split(/[;:]/)[0],l.slice(l.indexOf(':')+1)])
 return card('<h2>'+esc(fields.find(x=>x[0]==='SUMMARY')?.[1]||'Event')+'</h2>'+fields.filter(x=>['DTSTART','DTEND','LOCATION','DESCRIPTION','RRULE'].includes(x[0])).map(([k,v])=>line(({DTSTART:'Starts',DTEND:'Ends',LOCATION:'Location',DESCRIPTION:'Notes',RRULE:'Repeat'})[k],v.replace(/^(\d{4})(\d\d)(\d\d)(?:T(\d\d)(\d\d)(\d\d))?/,'$1-$2-$3 $4:$5:$6').replace(' ::',''))).join(''))}).join('')
 }else if(['srt','vtt','ass','ssa','sub'].includes(e)){
 const parts=s.replace(/\r/g,'').split(/\n{2,}/)
 body=card(e==='ass'||e==='ssa'?s.split('\n').filter(x=>x.startsWith('Dialogue:')).map(x=>line(x.split(',')[1],x.split(',').slice(9).join(','))).join(''):parts.map(p=>{let a=p.split('\n'),i=a.findIndex(l=>l.includes('-->'));return i<0?line('',p):line(a[i],a.slice(i+1).join(' '))}).join(''))
 }else if(['md','markdown'].includes(e))body=card(DOMPurify.sanitize(marked.parse(s),{ALLOWED_TAGS:['p','strong','em','h1','h2','h3','h4','ul','ol','li','blockquote','code','pre','table','tr','td','th','thead','tbody','br','hr'],ALLOWED_ATTR:[]}))
 else if(e==='json')body=code(JSON.stringify(JSON.parse(s),null,2),e)
 else body=code(s,e)
 }
 if(body)root.innerHTML+=body
 if(wrap)root.querySelectorAll('pre').forEach(p=>p.style.whiteSpace='pre-wrap')
 root.querySelectorAll('[data-index]').forEach(x=>x.onclick=()=>window.webkit.messageHandlers.selectItem.postMessage(+x.dataset.index))
 }catch(err){root.innerHTML=heading+card('<h2>Preview unavailable</h2><p>'+esc(err.message)+'</p>Use Source in the menu to inspect the original file.');root.dataset.failed='true'}
}
