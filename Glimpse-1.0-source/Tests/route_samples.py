from pathlib import Path
import subprocess as sp,zipfile,sys,os
import numpy as np,tifffile
from PIL import Image
import cairosvg
folder=Path(sys.argv[1]).resolve()
folder.mkdir(parents=True,exist_ok=True)
png=Path('Glimpse/Preview.png').resolve()
os.chdir(folder)
def run(*args):
 sp.run(args,check=True,stdout=sp.DEVNULL,stderr=sp.PIPE)
for ext in 'png jpg gif bmp webp tiff'.split():
 with Image.open(png) as im:
  path='image.'+ext
  im.convert('RGB').save(path)
  Image.open(path).load()
run('convert','image.png','drawing.psd')
run('identify','drawing.psd')
Path('star.svg').write_text('<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><circle cx="16" cy="16" r="12" fill="teal"/></svg>')
assert cairosvg.svg2png(url='star.svg')[:4]==b'\x89PNG'
a=np.arange(32*32,dtype=np.uint16).reshape(32,32)
tifffile.imwrite('camera.dng',a,photometric=32803,metadata=None,extratags=[(50706,'B',4,(1,4,0,0),False),(50707,'B',4,(1,1,0,0),False),(33421,'H',2,(2,2),False),(33422,'B',4,(0,1,1,2),False),(50708,'s',0,'Test CFA',False)])
assert np.array_equal(tifffile.imread('camera.dng'),a)
for ext in ['wav','mp3','flac','m4a']:
 run('ffmpeg','-y','-f','lavfi','-i','sine=frequency=440:duration=0.4','tone.'+ext)
 run('ffmpeg','-v','error','-i','tone.'+ext,'-f','null','-')
for ext in ['mov','mp4']:
 run('ffmpeg','-y','-f','lavfi','-i','color=c=blue:s=160x90:d=0.25','-c:v','libx264','video.'+ext)
 run('ffmpeg','-v','error','-i','video.'+ext,'-f','null','-')
for ext in ['m3u','m3u8','pls']:
 Path('list.'+ext).write_text('[playlist]\nFile1=tone.wav\nFile2=tone.mp3' if ext=='pls' else '#EXTM3U\ntone.wav\ntone.mp3')
with zipfile.ZipFile('art.sketch','w') as z:z.write(png,'previews/preview.png')
with zipfile.ZipFile('art.sketch') as z:assert z.read('previews/preview.png')==png.read_bytes()
with zipfile.ZipFile('test.zip','w') as z:z.write('tone.wav','album/tone.wav')
with zipfile.ZipFile('test.zip') as z:assert z.testzip()==None
run('openssl','req','-x509','-newkey','ec','-pkeyopt','ec_paramgen_curve:P-256','-nodes','-keyout','/dev/null','-out','sample.crt','-subj','/CN=Glimpse Test','-days','1')
run('openssl','x509','-in','sample.crt','-outform','der','-out','sample.der')
run('openssl','x509','-inform','der','-in','sample.der','-noout')
Path('bytes.bin').write_bytes(bytes(range(256))*256)
Path('README').write_text('Hello')
Path('notes.txt').write_text('Hello')
print(len(list(folder.iterdir())),'sample inputs')
