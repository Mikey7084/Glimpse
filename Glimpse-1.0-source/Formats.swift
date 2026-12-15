import Foundation

enum PreviewKind: String {
    case document, web, mime, webLink, archive, playlist, media, image, info, design, quickLook, inspector, plain, sniff
}

func previewKind(_ ext: String) -> PreviewKind {
    switch ext.lowercased() {
    case "pdf","pages","doc","docx","odt": return .document
    case "html","htm","xhtml","xht","shtml","webarchive": return .web
    case "mht","mhtml": return .mime
    case "webloc": return .webLink
    case "zip", "cbz": return .archive
    case "m3u", "m3u8", "pls": return .playlist
    case "mp4", "mov", "m4v", "avi", "mkv", "webm", "flv", "wmv", "mpg", "mpeg", "m2ts", "3gp", "mp3", "m4a", "wav", "aif", "aiff", "flac", "caf", "aac", "alac", "ogg", "opus", "wma": return .media
    case "jpg", "jpeg", "png", "gif", "bmp", "heic", "heif", "avif", "webp", "tiff", "tif", "icns", "ico", "svg", "psd", "dng", "cr2", "cr3", "orf", "raf", "arw", "nef", "rw2", "raw": return .image
    case "pem", "cer", "crt", "der", "p12", "pfx", "dat", "bin", "bak", "tmp", "cache", "dump", "blob", "exe", "dylib", "db", "sqlite", "h5", "hdf5", "mat", "nc", "parquet": return .info
    case "sketch", "fig": return .design
    case "xls", "xlsx", "xlsm", "ods", "numbers", "ppt", "pptx", "pps", "ppsx", "odp", "key", "ai", "eps", "cdr", "xcf", "psb", "indd", "afdesign", "afphoto", "dwg", "step", "stp", "iges", "igs", "skp", "3mf", "usdz", "gltf", "glb", "fbx", "dae", "mobi", "azw", "azw3", "fb2", "cbr": return .quickLook
    case "mid", "midi", "musicxml", "csv", "tsv", "dcm", "dicom", "nii", "fits", "fit", "npy", "epub", "ics", "ical", "srt", "vtt", "ass", "ssa", "sub", "gpx", "geojson", "kml", "obj", "stl", "dxf", "ttf", "otf", "woff", "woff2", "ttc", "json", "md", "markdown": return .inspector
    case "txt", "text", "log", "nfo", "tex", "rtf", "wpd", "wp": return .plain
    default: return .sniff
    }
}

func playlistItems(_ url: URL) throws -> [URL] {
        let lines = try String(contentsOf:url, encoding:.utf8).components(separatedBy:.newlines)
        let items: [URL] = lines.compactMap { raw in
            var s = raw.trimmingCharacters(in:.whitespacesAndNewlines)
            if s.isEmpty || s.hasPrefix("#") { return nil }
            if url.pathExtension.lowercased()=="pls" {
                guard s.lowercased().hasPrefix("file"), let eq = s.firstIndex(of:"=") else { return nil }
                s = String(s[s.index(after:eq)...])
            }
            if let u = URL(string:s), u.scheme != nil { return (["http","https"].contains(u.scheme?.lowercased() ?? "") && u.host != nil) || u.isFileURL ? u : nil }
            return URL(fileURLWithPath:s,relativeTo:url.deletingLastPathComponent()).absoluteURL
        }
    return items
}
