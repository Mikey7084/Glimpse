# Glimpse 1.0

Glimpse is a file and web viewer for **macOS 14 or later** on Apple silicon and Intel Macs. Open files in tabs, compare up to four views side by side, or switch from a formatted preview to the underlying text or bytes.

## Install

1. Quit any older copy of Glimpse.
2. Open `Glimpse-1.0.dmg` and drag **Glimpse** into **Applications**.
3. Eject the disk image and open Glimpse from Applications.

This test build is ad hoc signed. Apple has not notarized it, so macOS may block it from opening. If you prefer to build locally, see [Build from source](#build-from-source).

## Try it in a minute

1. **Open a file** with **⌘O**, or drag several files or folders from Finder into the window. Each dropped item gets a new tab. To visit a website, press **⌘L**, enter a domain or URL, and press Return.
2. **Compare two files** by dragging a different tab onto the left, right, top, or bottom edge of the current view. Release when the highlighted area looks right. Press Escape to cancel.
3. **Inspect the source** of a local file with **⌘U**. Press it again to return to Simple view. Glimpse remembers this choice by extension.
4. **Make more room** with the top-right arrow or **⌘B**. The toolbar and tabs collapse to a narrow strip with file details. Click the arrow again to bring them back.

For a quick demo with the source download, open `Examples/Page.html` and `Examples/Notes.txt` side by side. The HTML page has an interactive button. The text file shows its tags literally.

## Tabs and split view

- Click **+** to open Home in a new tab. Click **×** to close a tab. Closing the last tab returns to Home.
- Drag along the tab strip to reorder tabs. Drag a visible tab onto another pane to swap positions. Drag a divider to resize panes.
- With two or more tabs open, click the **grid button** or press **⌥⌘L**. The menu shows the layouts available for your tab count. With four tabs, you can choose from all 15 arrangements, including four corners, rows, columns, and mixed layouts.
- Choose **Remove pane** or **Single pane** to simplify the layout while keeping the tabs open. Keyboard shortcuts act on the main pane.

## What can Glimpse open?

Glimpse recognizes **168 file extensions** by name. This count includes aliases such as `.jpg` and `.jpeg`. Glimpse also inspects unfamiliar and extensionless files, so there is no fixed total for everything it can display.

The preview depends on the file contents, installed codecs, and available macOS Quick Look extensions. Some files show a summary, text, or hexadecimal bytes. Recognition alone does not guarantee full rendering.

| What you open | What to expect |
|---|---|
| Web pages and saved sites | WebKit renders local HTML and websites. MHT and MHTML conversion requires Python 3 from Apple’s Command Line Tools. Complex frames and missing resources can affect saved pages. |
| PDFs and office documents | PDFKit displays PDFs. For DOC, DOCX, or ODT, try **Reader** if Quick Look misses text. **Embedded** can show a saved preview inside a Pages file. |
| Spreadsheets and slides | CSV and TSV open as tables. XLSX, XLSM, ODS, PPTX, and ODP have a Reader alternative to Quick Look. |
| Text, code, and Markdown | Read plain text, preview formatted Markdown, or inspect source. TeX opens without compiling. WordPerfect support is limited to basic unencrypted body text. |
| Images, design files, and fonts | View supported photos and graphics. Font previews include a specimen and Latin character grid. Proprietary formats may show only a saved preview. |
| Audio, video, and music | Play compatible media, select tracks from playlists, or inspect MIDI notes on a staff and timing table. |
| Folders and archives | Browse folders and open ZIP or CBZ contents in a temporary folder. Choose **Extract** to keep a copy. Archives are limited to 10,000 entries and 512 MiB expanded. |
| Maps, models, scientific and medical files | Depending on the format, Glimpse shows a visualization, metadata, or raw data. Medical previews are for inspection only and should never guide diagnosis. |

<details>
<summary>All 168 recognized extensions, grouped by preview method</summary>

| Preview method | Extensions |
|---|---|
| Documents | doc, docx, odt, pages, pdf |
| Web pages | htm, html, shtml, webarchive, xht, xhtml |
| Saved web pages | mht, mhtml |
| Web shortcuts | webloc |
| Archives | cbz, zip |
| Playlists | m3u, m3u8, pls |
| Audio and video | 3gp, aac, aif, aiff, alac, avi, caf, flac, flv, m2ts, m4a, m4v, mkv, mov, mp3, mp4, mpeg, mpg, ogg, opus, wav, webm, wma, wmv |
| Images and RAW photos | arw, avif, bmp, cr2, cr3, dng, gif, heic, heif, icns, ico, jpeg, jpg, nef, orf, png, psd, raf, raw, rw2, svg, tif, tiff, webp |
| File information | bak, bin, blob, cache, cer, crt, dat, db, der, dump, dylib, exe, h5, hdf5, mat, nc, p12, parquet, pem, pfx, sqlite, tmp |
| Design previews | fig, sketch |
| Quick Look and available alternatives | 3mf, afdesign, afphoto, ai, azw, azw3, cbr, cdr, dae, dwg, eps, fb2, fbx, glb, gltf, iges, igs, indd, key, mobi, numbers, odp, ods, pps, ppsx, ppt, pptx, psb, skp, step, stp, usdz, xcf, xls, xlsm, xlsx |
| Specialized previews | ass, csv, dcm, dicom, dxf, epub, fit, fits, geojson, gpx, ical, ics, json, kml, markdown, md, mid, midi, musicxml, nii, npy, obj, otf, srt, ssa, stl, sub, tsv, ttc, ttf, vtt, woff, woff2 |
| Text and basic document readers | log, nfo, rtf, tex, text, txt, wp, wpd |

</details>

## Settings and privacy

Open **☰** or press **⌘,**. The menu hides actions that do not apply to the current file or tab count.

- **Sound effects** controls seven short interface cues, including a click when switching tabs and a soft sweep when dropping files. It starts on and leaves media volume unchanged.
- **Reduce motion** turns off interface transitions. Glimpse also respects the macOS Reduce Motion setting.
- **Larger text** and **Wrap code lines** adjust reading comfort. **Default to source for new types** changes the starting view for extensions without a saved preference.
- **Auto-refresh local files** checks visible local files about every 1.5 seconds. A change can restart playback. Turn this off if you need a stable view while another app saves changes.
- **Audio visualizer** shows levels for supported local audio. It starts off.
- **Restore previous session** starts on. It saves eligible tab locations, order, selection, and available reading positions in local preferences. Turn it off to clear the saved session.

Session restoration skips Home, temporary extractions, missing local files, and web addresses containing credentials, queries, or fragments. It does not preserve split layouts, playback time, form entries, or navigation history. Switching tabs can reload content.

**Open trusted files and pages.** Web pages can run JavaScript and contact websites. Local HTML can read files in its folder and subfolders. Keep web projects separate from private files. Browsing data is temporary, but restoring tabs can reopen websites or local HTML.

## Export a copy

Choose **File → Export As…** or press **⇧⌘E**. Choose a format and save under a new name. Available formats depend on the current view.

| Current view | Possible output |
|---|---|
| Image | PNG, JPEG, TIFF |
| Text or imported document | TXT, RTF, HTML |
| PDF with selectable text | TXT |
| Web page | PDF, TXT |
| Compatible audio or video | M4A, MOV, MP4 |

Exporting from Source saves the displayed text representation. Check the exported copy before sharing it. Conversion can omit layers, formatting, metadata, animation, or inactive sheets.

## Keyboard shortcuts

| Action | Shortcut |
|---|---|
| Open a file or folder | ⌘O |
| Focus the address field | ⌘L |
| Reload | ⌘R |
| New tab / close active tab | ⌘T / ⌘W |
| Previous / next tab | ⇧⌘[ / ⇧⌘] |
| Move tab left / right | ⌥⌘[ / ⌥⌘] |
| Start or end split view | ⌥⌘S |
| Choose a pane layout | ⌥⌘L |
| Find in the main pane | ⌘F |
| Next / previous match | ⌘G / ⇧⌘G |
| Switch between Simple and Source | ⌘U |
| Collapse or expand the toolbar | ⌘B |
| Toggle presentation mode | ⇧⌘P |
| Leave presentation mode or cancel a tab drag | Esc |
| Export a copy | ⇧⌘E |
| Settings | ⌘, |

## Troubleshooting

- **A file opens as bytes.** Try **⌘U** to switch views. Some custom previews fall back to Source above 24 MiB. Use the arrow buttons to move through 32 KiB chunks.
- **Find misses a match.** Search covers the loaded page or chunk. If Quick Look exposes no searchable text, try Reader or Source.
- **A layout is missing.** Open one tab for each pane you want. Four corners requires four tabs.
- **An archive looks out of date.** Press **⌘R** to refresh its temporary copy. Glimpse removes temporary folders on normal quit.

## Build from source

Extract `Glimpse-1.0-source.zip` into a fresh folder. In the extracted Glimpse folder, double-click `Build.command` or run the following in Terminal from that folder.

```sh
bash Build.command
```

If prompted, install Apple’s Command Line Tools and run the script again. It compiles for your Mac, signs the app locally, verifies it, and opens it. Quit the app before moving it to Applications. If the build fails, check `Glimpse-build.log`.

The source package includes `Tests/Report.md` for test coverage and known limits. Extension tests check which viewer receives each file. They do not verify every file variant or native macOS preview.
