import Foundation
@main struct Tests {
 static func main() throws {
    let folder = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
    let expected = ["image":"png jpg gif bmp webp tiff svg psd dng", "design":"sketch","media":"wav mp3 flac m4a mov mp4","playlist":"m3u m3u8 pls","info":"crt der bin","plain":"txt","archive":"zip"]
    let files = try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
    for url in files {
        let ext = url.pathExtension
        let kind = previewKind(ext)
        let want = expected.first(where: { $0.value.split(separator:" ").contains(Substring(ext)) })?.key ?? "sniff"
        precondition(kind.rawValue == want)
        let data = try Data(contentsOf:url)
        precondition(!data.isEmpty)
        if kind == .playlist {
            let items = try playlistItems(url)
            precondition(items.map{$0.lastPathComponent} == ["tone.wav","tone.mp3"])
            precondition(items.allSatisfy{FileManager.default.fileExists(atPath:$0.path)})
        }
        if kind == .archive {
            let target = try unzipPrivate(url)
            let audio = try Data(contentsOf:target.appendingPathComponent("album/tone.wav"))
            let original = try Data(contentsOf:folder.appendingPathComponent("tone.wav"))
            precondition(audio == original)
            try FileManager.default.removeItem(at:target)
        }
        print("PASS",url.lastPathComponent,kind.rawValue)
    }
 }
}
