import Foundation

enum ZipIssue: LocalizedError {
    case unreadable, unsafe, large
    var errorDescription: String? {
        switch self {
        case .unreadable: return "The ZIP is damaged, encrypted or uses an unsupported encoding."
        case .unsafe: return "This ZIP contains an unsafe path, link or special file."
        case .large: return "This ZIP exceeds 10,000 entries or 512 MiB uncompressed."
        }
    }
}

// Extract only into a newly created private directory. Never restore permissions,
// symbolic links or archive-supplied absolute paths.
func unzipPrivate(_ url: URL) throws -> URL {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("Glimpse-" + UUID().uuidString, isDirectory: true)
    try fm.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    var done = false
    defer { if !done { try? fm.removeItem(at: root) } }
    guard let a = archive_read_new() else { throw ZipIssue.unreadable }
    defer { _ = archive_read_free(a) }
    guard archive_read_support_format_zip(a) == 0, archive_read_open_filename(a, url.path, 65536) == 0 else { throw ZipIssue.unreadable }
    var entry: UnsafeMutableRawPointer?
    var count = 0, total = 0
    var buf = [UInt8](repeating: 0, count: 65536)
    while true {
        let status = archive_read_next_header(a, &entry)
        if status == 1 { break }
        guard status == 0, let item = entry, let raw = archive_entry_pathname(item),
              let name = String(validatingUTF8: raw) else { throw ZipIssue.unreadable }
        count += 1
        guard count <= 10000 else { throw ZipIssue.large }
        let parts = name.split(separator: "/").filter { $0 != "." }
        guard !name.hasPrefix("/"), !name.contains("\\"), !name.contains(":"),
              !parts.contains(".."), parts.count < 128, archive_entry_symlink(item) == nil,
              archive_entry_hardlink(item) == nil else { throw ZipIssue.unsafe }
        if parts.isEmpty { continue }
        let file = parts.reduce(root) { $0.appendingPathComponent(String($1)) }
        let kind = archive_entry_filetype(item) & 0o170000
        if kind == 0o040000 {
            try fm.createDirectory(at: file, withIntermediateDirectories: true)
            continue
        }
        guard kind == 0o100000 else { throw ZipIssue.unsafe }
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: file, options: .withoutOverwriting)
        let output = try FileHandle(forWritingTo: file)
        defer { try? output.close() }
        while true {
            let n = archive_read_data(a, &buf, 65536)
            if n == 0 { break }
            guard n > 0 else { throw ZipIssue.unreadable }
            total += n
            guard total <= 512 * 1024 * 1024 else { throw ZipIssue.large }
            try output.write(contentsOf: Data(buf.prefix(n)))
        }
    }
    done = true
    return root
}
