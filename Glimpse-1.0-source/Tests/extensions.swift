import Foundation
@main struct ExtensionTests {
 static func main(){
    let expected:[PreviewKind:String] = [
       .document:"doc docx odt pages pdf",
       .web:"htm html shtml webarchive xht xhtml", .webLink:"webloc", .mime:"mhtml mht",
       .playlist:"m3u m3u8 pls", .archive:"cbz zip",
       .media:"mp3 m4a wav aiff aif flac caf aac alac ogg opus wma mp4 mov m4v avi mkv webm flv wmv mpg mpeg m2ts 3gp",
       .image:"dng cr2 cr3 orf raf arw nef rw2 raw psd svg jpg jpeg png gif bmp heic heif avif webp tiff tif icns ico",
       .info:"h5 hdf5 mat nc parquet pem cer crt der p12 pfx dat bin bak tmp cache dump blob exe dylib db sqlite",
       .design:"fig sketch",
       .quickLook:"xls xlsx xlsm ods numbers ppt pptx pps ppsx odp key ai eps cdr xcf psb indd afdesign afphoto dwg step stp iges igs skp 3mf usdz gltf glb fbx dae mobi azw azw3 fb2 cbr",
       .inspector:"mid midi musicxml csv tsv dcm dicom nii fits fit npy epub ics ical srt vtt ass ssa sub gpx geojson kml obj stl dxf ttf otf woff woff2 ttc json md markdown",
       .plain:"txt text log nfo tex rtf wpd wp"]
    var seen=Set<String>()
    for (kind,list) in expected {
        for ext in list.split(separator:" ").map(String.init) {
            precondition(seen.insert(ext).inserted)
            precondition(previewKind(ext)==kind && previewKind(ext.uppercased())==kind,ext)
        }
    }
    precondition(previewKind("") == .sniff && previewKind("unknown") == .sniff)
    print(seen.count,"named extensions and uppercase variants passed, plus unknown and extensionless")
 }
}
