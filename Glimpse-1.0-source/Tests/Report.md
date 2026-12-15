# Glimpse 1.0 validation

Version 1.0 uses internal build 14 and retains the features of the previous test build. The version numbers below refer to earlier development builds.

The 1.0 checks passed for 168 extension routes, unknown and extensionless files, 15 pane layouts, tab ordering and restoration, toolbar geometry and seven audio cues. Native macOS playback and UI behavior remain unverified.

# Glimpse 2.4.4 validation

Seven PCM cues passed duration, peak, RMS and endpoint tests. The original six actions now measure 6.6–13.8 dB lower in RMS than 2.4.3. The playback simulation, tab, layout and bar geometry checks passed.

On a Mac, compare Home, web and local file settings. Check layouts with one through four tabs, and switch back to one. Check the file drop overlay with Reduce Motion on and off. Listen for a single sweep per batch and a short click when switching tabs, then disable sounds and relaunch. Native timing, menu appearance and playback remain unverified on Linux.

# Glimpse 2.4.3 validation

All six WAVs passed Tests/sounds.py. A simulated player checked preload, rapid input, mute and re-enable. The universal disk image passed bundle and signature checks. Native macOS playback, timing and perceived loudness remain unverified. Check with speakers and headphones and relaunch with Sound effects off to verify persistence.

# Glimpse 2.4.2 validation

The Intel and Apple silicon builds passed disk image and bundle verification. Tab and pane tests passed. The toolbar geometry model passed both directions at four window heights, including intermediate starts. It checks the intended coverage and cannot measure actual compositing.

Native checks still needed on macOS

- Open and dismiss Settings repeatedly to check the 145 ms fade.
- Toggle the arrow during a 190 ms slide and check the bottom edge on a webpage, PDF and four-pane layout.
- Confirm that Reduce Motion skips both effects.

# Glimpse 2.4.1 validation

Tab and layout tests passed. Settings now reuses one premeasured panel with popover animation disabled. Native timing remains unverified on Linux.

On macOS, open Settings repeatedly with the hamburger and Command-comma. Check the toolbar checkbox after toggling compact mode. Switch between Home and local files of different types and verify that the Simple/Source controls reflect the selected tab. Repeat with four panes visible.

# Glimpse 2.4 validation

Built for Intel and Apple silicon. Verified the disk image, Finder layout, Applications link and embedded code hashes. Swift tests passed for all 15 presets, mixed proportions, edge selection, insertion, duplicate prevention, the four-pane cap, removals, swaps, tab reordering and session restoration. Chromium passed 127 previews and 9 malformed cases.

The Linux build environment cannot run AppKit. On macOS, test dragging tabs to each edge, cancelling with Escape, swapping panes, resizing dividers, changing presets and closing tabs. Check that dragging a fifth tab shows the limit and leaves the layout intact.

# Glimpse 2.2 validation

Both Intel and Apple silicon builds compiled and linked. I checked the HFS+ filesystem, Finder layout, background, Applications link, exact extracted bundle files and embedded hashes for both architectures. The app is ad-hoc signed and has no Apple notarization.

## Scope and limits

The test host runs Linux. I could not inspect native macOS windows, run the application there, verify the Finder drag gesture, measure native performance or confirm Apple framework output. The compiler warned about isolation on the WebKit delegates and deprecated AVFoundation capability APIs. Those warnings did not prevent linking. Native split view, keyboard handling, Find, presentation, automatic refresh, media visualization, export and preferences need a Mac for end-to-end testing.

Every explicitly named extension has a routing assertion. Routing checks which handler receives the file. No test verifies every possible file variant. The original proprietary applications, installed codecs and Quick Look extensions can affect fidelity. Unknown binary files and encrypted or unsupported formats may only have metadata and Source. Basic MIDI notation omits some rhythmic and performance details. Table and slide readers prioritize content over layout. Medical images are uncalibrated previews and unsuitable for diagnosis.

## Automated checks

- Swift model checks covered tab movement with duplicate URLs, independent histories, bulk insertion, closing tabs, session round-trip, selection, saved offsets, missing paths and excluded locations.
- 168 explicit extensions passed lower- and uppercase routing checks. Unknown and extensionless inputs followed the detection path.
- 25 sample files passed separate read and route checks. Playlists resolved local paths. ZIP extraction preserved nested content. Damaged archives, symbolic links and parent-directory paths were rejected.
- The browser suite used the bundled inspector in Chromium with reduced motion. It checked 63 cases twice at 1000 px in light mode and 320 px in dark mode, plus a binary STL case. Assertions covered expected content, overall page width, and selected interactions. I reviewed sample screenshots and adjusted the MIDI layout, table wrapping and font specimen. Internal horizontal scrolling is intentional on wide content.
- Nine malformed preview inputs displayed errors. The tests use synthetic examples, including medical samples. Extension aliases share data for some formats, including XLSM with XLSX data. Folder, playlist and metadata previews use supplied rows.

## Handler inventory

- **document** — pdf pages doc docx odt
- **web** — html htm xhtml xht shtml webarchive
- **mime** — mht mhtml
- **webLink** — webloc
- **archive** — zip cbz
- **playlist** — m3u m3u8 pls
- **media** — mp4 mov m4v avi mkv webm flv wmv mpg mpeg m2ts 3gp mp3 m4a wav aif aiff flac caf aac alac ogg opus wma
- **image** — jpg jpeg png gif bmp heic heif avif webp tiff tif icns ico svg psd dng cr2 cr3 orf raf arw nef rw2 raw
- **info** — pem cer crt der p12 pfx dat bin bak tmp cache dump blob exe dylib db sqlite h5 hdf5 mat nc parquet
- **design** — sketch fig
- **quickLook** — xls xlsx xlsm ods numbers ppt pptx pps ppsx odp key ai eps cdr xcf psb indd afdesign afphoto dwg step stp iges igs skp 3mf usdz gltf glb fbx dae mobi azw azw3 fb2 cbr
- **inspector** — mid midi musicxml csv tsv dcm dicom nii fits fit npy epub ics ical srt vtt ass ssa sub gpx geojson kml obj stl dxf ttf otf woff woff2 ttc json md markdown
- **plain** — txt text log nfo tex rtf wpd wp

## Read, route and archive log

~~~~
Tab, reorder and session tests passed
168 named extensions and uppercase variants passed, plus unknown and extensionless
25 sample inputs
PASS image.gif image
PASS sample.der info
PASS README sniff
PASS list.m3u playlist
PASS notes.txt plain
PASS star.svg image
PASS tone.wav media
PASS test.zip archive
PASS sample.crt info
PASS video.mp4 media
PASS drawing.psd image
PASS camera.dng image
PASS list.pls playlist
PASS tone.flac media
PASS bytes.bin info
PASS image.png image
PASS image.tiff image
PASS image.webp image
PASS video.mov media
PASS tone.mp3 media
PASS image.bmp image
PASS tone.m4a media
PASS list.m3u8 playlist
PASS image.jpg image
PASS art.sketch design
/tmp/ok.zip ["notes.txt"]
/tmp/nested.zip ["folder", "folder/welcome.txt"]
/tmp/unsafe.zip unsafe
/tmp/link.zip unsafe
/tmp/broken.zip unreadable
~~~~

## Browser log

~~~~
1000 light
npy PASS
nii PASS
fits PASS
dcm PASS
xlsx PASS
pptx PASS
ods PASS
odp PASS
mid PASS
epub PASS
musicxml PASS
ttf PASS
csv PASS
tsv PASS
ics PASS
srt PASS
vtt PASS
sub PASS
ass PASS
ssa PASS
gpx PASS
kml PASS
geojson PASS
obj PASS
stl PASS
dxf PASS
py PASS
sh PASS
js PASS
swift PASS
c PASS
cpp PASS
rb PASS
ts PASS
go PASS
rs PASS
java PASS
bash PASS
lua PASS
md PASS
xml PASS
sql PASS
yaml PASS
css PASS
r PASS
kt PASS
bat PASS
ps1 PASS
extensionless PASS
json PASS
folder PASS
playlist PASS
bin PASS
midi PASS
dicom PASS
fit PASS
ical PASS
markdown PASS
xlsm PASS
otf PASS
woff PASS
woff2 PASS
ttc PASS
320 dark
npy PASS
nii PASS
fits PASS
dcm PASS
xlsx PASS
pptx PASS
ods PASS
odp PASS
mid PASS
epub PASS
musicxml PASS
ttf PASS
csv PASS
tsv PASS
ics PASS
srt PASS
vtt PASS
sub PASS
ass PASS
ssa PASS
gpx PASS
kml PASS
geojson PASS
obj PASS
stl PASS
dxf PASS
py PASS
sh PASS
js PASS
swift PASS
c PASS
cpp PASS
rb PASS
ts PASS
go PASS
rs PASS
java PASS
bash PASS
lua PASS
md PASS
xml PASS
sql PASS
yaml PASS
css PASS
r PASS
kt PASS
bat PASS
ps1 PASS
extensionless PASS
json PASS
folder PASS
playlist PASS
bin PASS
midi PASS
dicom PASS
fit PASS
ical PASS
markdown PASS
xlsm PASS
otf PASS
woff PASS
woff2 PASS
ttc PASS
binary STL PASS
127 previews and 9 malformed cases. Failures []
~~~~
