from pathlib import Path
import base64,io,struct,threading,http.server,zipfile,sys
import numpy as np
import mido,openpyxl,pptx,pydicom
from playwright.sync_api import sync_playwright
from odf.opendocument import OpenDocumentSpreadsheet,OpenDocumentPresentation
from odf import text,table,draw
from pydicom.uid import ExplicitVRLittleEndian
samples={}
def add(ext,value,expected):
 samples[ext]=(value.encode() if isinstance(value,str) else value,expected)
def binary(ext,obj,expected):
 f=io.BytesIO();obj.save(f);add(ext,f.getvalue(),expected)
a=np.arange(64,dtype='<i2').reshape(8,8)
f=io.BytesIO();np.save(f,a);add('npy',f.getvalue(),'0 – 63')
h=bytearray(352)
struct.pack_into('<i',h,0,348);struct.pack_into('<4h',h,40,3,8,8,1);struct.pack_into('<2h',h,70,4,16);struct.pack_into('<f',h,108,352);h[344:348]=b'n+1\0'
add('nii',h+a.tobytes(),'0 – 63')
h=''.join(x.ljust(80) for x in ['SIMPLE  = T','BITPIX  = 16','NAXIS   = 2','NAXIS1  = 8','NAXIS2  = 8','END']).ljust(2880)
add('fits',h.encode()+a.astype('>i2').tobytes().ljust(2880,b'\0'),'0 – 63')
d=pydicom.Dataset();d.file_meta=pydicom.dataset.FileMetaDataset();d.file_meta.TransferSyntaxUID=ExplicitVRLittleEndian
d.SOPClassUID=pydicom.uid.SecondaryCaptureImageStorage;d.SOPInstanceUID=pydicom.uid.generate_uid()
d.Rows=d.Columns=8;d.SamplesPerPixel=1;d.PhotometricInterpretation='MONOCHROME2';d.BitsAllocated=d.BitsStored=16;d.HighBit=15;d.PixelRepresentation=0;d.PixelData=a.tobytes()
f=io.BytesIO();d.save_as(f,enforce_file_format=True);add('dcm',f.getvalue(),'0 – 63')
w=openpyxl.Workbook();w.active['B2']='Orchard';w.create_sheet()['A1']='Second';binary('xlsx',w,'Orchard')
p=pptx.Presentation();slide=p.slides.add_slide(p.slide_layouts[0]);slide.shapes.title.text='Orchard';binary('pptx',p,'Orchard')
o=OpenDocumentSpreadsheet();tab=table.Table(name='Data');r=table.TableRow();c=table.TableCell();c.addElement(text.P(text='Orchard'));r.addElement(c);tab.addElement(r);o.spreadsheet.addElement(tab);binary('ods',o,'Orchard')
o=OpenDocumentPresentation();page=draw.Page(name='Slide',masterpagename='Default');frame=draw.Frame();box=draw.TextBox();box.addElement(text.P(text='Orchard'));frame.addElement(box);page.addElement(frame);o.presentation.addElement(page);binary('odp',o,'Orchard')
m=mido.MidiFile();tr=m.add_track()
for n in (48,60,61,64,67,72):
 tr.append(mido.Message('note_on',note=n));tr.append(mido.Message('note_off',note=n,time=480))
f=io.BytesIO();m.save(file=f);add('mid',f.getvalue(),'6 notes')
f=io.BytesIO()
with zipfile.ZipFile(f,'w') as z:
 z.writestr('mimetype','application/epub+zip');z.writestr('OPS/book.opf','<package><manifest><item id="ch" href="ch.xhtml"/></manifest><spine><itemref idref="ch"/></spine></package>');z.writestr('OPS/ch.xhtml','<html><body><p>Orchard</p></body></html>')
add('epub',f.getvalue(),'Orchard')
add("musicxml","<score-partwise><part><measure><note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration></note></measure></part></score-partwise>","C4")
add('ttf',next(Path('/usr/share/fonts').rglob('*.ttf')).read_bytes(),'U+0021')
add('csv','Fruit,Value\n"Apple, pear",3','Apple, pear');add('tsv','Fruit\tValue\nPear\t30','Pear')
add('ics','BEGIN:VCALENDAR\nBEGIN:VEVENT\nDTSTART:20261215T090000Z\nSUMMARY:Orchard\nEND:VEVENT\nEND:VCALENDAR','2026-12-15')
for k in ['srt','vtt','sub']:add(k,'1\n00:00:00,000 --> 00:00:01,000\nOrchard','Orchard')
for k in ['ass','ssa']:add(k,'Dialogue: 0,0:00:03.00,0:00:05.00,Default,,0,0,0,,Orchard','Orchard')
add('gpx','<gpx><trkpt lon="1" lat="2"/><trkpt lon="3" lat="4"/></gpx>','2 points')
add('kml','<kml><coordinates>2,3 4,5</coordinates></kml>','2 points')
add('geojson','{"type":"Point","coordinates":[5,4]}','1 point')
add('obj','v 0 0 0\nv 1 0 0\nv 1 1 0\nf 1 2 3','4 points')
add('stl','solid\nvertex 0 0 0\nvertex 1 0 0\nvertex 1 1 0\nendsolid','4 points')
add('dxf','0\nSECTION\n2\nENTITIES\n0\nLINE\n10\n1\n20\n2\n11\n3\n21\n4\n0\nENDSEC\n0\nEOF','2 points')
for k in ['py','sh','js','swift','c','cpp','rb','ts','go','rs','java','bash','lua','md','xml','sql','yaml','css','r','kt','bat','ps1','']:add(k,'# Orchard\n','Orchard')
add('json','{"fruit":"Pear"}','Pear')
add('folder',b'','sample.folder');add('playlist',b'','song.wav');add('bin',b'','Bytes')
from fontTools.ttLib import TTFont,TTCollection
for ext,src in [('midi','mid'),('dicom','dcm'),('fit','fits'),('ical','ics'),('markdown','md'),('xlsm','xlsx')]:
 samples[ext]=samples[src]
add('otf',Path('/usr/share/fonts/opentype/urw-base35/C059-Roman.otf').read_bytes(),'U+0021')
for flavour in ['woff','woff2']:
 font=TTFont(io.BytesIO(samples['ttf'][0]));font.flavor=flavour
 binary(flavour,font,'U+0021')
collection=TTCollection()
collection.fonts=[TTFont(io.BytesIO(samples['ttf'][0]))]
binary('ttc',collection,'U+0021')
srv=http.server.ThreadingHTTPServer(('127.0.0.1',0),http.server.SimpleHTTPRequestHandler)
threading.Thread(target=srv.serve_forever,daemon=True).start()
bad=[]
with sync_playwright() as p:
 b=p.chromium.launch(executable_path='/usr/bin/chromium')
 t=b.new_page()
 t.on('pageerror',lambda e:bad.append(str(e)))
 t.goto(f'http://127.0.0.1:{srv.server_port}/Glimpse/Inspector/index.html')
 for width,scheme in [(1000,'light'),(320,'dark')]:
  t.set_viewport_size({'width':width,'height':700})
  t.emulate_media(color_scheme=scheme,reduced_motion='reduce')
  print(width,scheme)
  for ext,(data,expected) in samples.items():
   payload=dict(name='sample.'+ext,ext=ext,data=base64.b64encode(data).decode())
   if ext in ['folder','playlist']:payload.update(rows=[['File','song.wav']])
   if ext=='bin':payload.update(kind='Info',details=[['Bytes','00 FF']])
   t.evaluate('async p=>{delete document.querySelector("main").dataset.failed; await inspectFile(p)}',payload)
   main=t.locator('main');s=main.inner_text()
   ok=expected in s and not main.get_attribute('data-failed')
   if ext=='xlsx':
    t.locator('#next').click();ok=ok and 'Second' in main.inner_text()
   if ext=="mid":
    ok=ok and t.locator("ellipse").count()==6
    t.wait_for_timeout(250);t.screenshot(path="/tmp/score.png")
   if ext=='folder':ok=ok and t.locator('button.row').count()==1
   ok=ok and t.evaluate('document.documentElement.scrollWidth<=innerWidth+1')
   if ext=='xlsx':ok=ok and t.locator('tbody th').first.inner_text()=='1'
   if ext in ['ics','mid','xlsx','pptx','csv','py','md','gpx','ttf','dcm','srt','folder','epub']:
    t.screenshot(path=f'/tmp/render-{width}-{ext}.png')
   print(ext or 'extensionless', 'PASS' if ok else 'FAIL '+s[:180])
   if not ok:bad.append(ext)
 binary_stl=bytes(80)+struct.pack('<I12fH',1,0,0,1,0,0,0,1,0,0,1,1,0,0)
 t.evaluate('data=>inspectFile({ext:"stl",name:"triangle.stl",data})',base64.b64encode(binary_stl).decode())
 assert '4 points' in t.locator('main').inner_text()
 print('binary STL PASS')
 for ext in ['mid','xlsx' ,'npy','nii','dcm','epub','geojson','kml','fits']:
  t.evaluate('async ext=>{delete document.querySelector("main").dataset.failed;await inspectFile({ext,name:"broken",data:"AAE="})}',ext)
  if not t.locator('main').get_attribute('data-failed'):bad.append('corrupt '+ext)
 print(len(samples)*2+1,'previews and 9 malformed cases. Failures',bad)
 b.close()
sys.exit(bool(bad))
