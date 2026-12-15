import Foundation

struct TabBook {
    struct Tab {
        let id = UUID()
        var url: URL
        var back: [URL] = []
    }
    private(set) var items: [Tab] = []
    private(set) var index = 0
    var current: URL? { items.isEmpty ? nil : items[index].url }

    // Batch inserts preserve Finder order and never deduplicate equal URLs.
    mutating func append(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        index = items.count
        items.append(contentsOf: urls.map { Tab(url: $0) })
    }
    mutating func select(_ i: Int) {
        if items.indices.contains(i) { index = i }
    }
    mutating func navigate(_ url: URL) {
        guard let old = current else { append([url]); return }
        if old != url {
            items[index].back.append(old)
            items[index].url = url
        }
    }
    mutating func goBack() -> Bool {
        guard !items.isEmpty, let url = items[index].back.popLast() else { return false }
        items[index].url = url
        return true
    }
    mutating func close(_ i: Int) {
        guard items.indices.contains(i) else { return }
        items.remove(at: i)
        if i < index || index == items.count { index = max(0, index - 1) }
    }
}

extension TabBook {
    mutating func move(from: Int, to: Int) {
        guard items.indices.contains(from), items.indices.contains(to), from != to else { return }
        let selected = items[index].id
        let moved = items.remove(at: from)
        items.insert(moved, at: to)
        index = items.firstIndex { $0.id == selected } ?? 0
    }
    struct Session: Codable {
        var urls: [URL]
        var selected: Int
        var offsets: [Double]
    }
    func session(excluding home: URL, temporary: [URL], positions: [UUID:Double]) -> Session {
        var result = Session(urls: [], selected: 0, offsets: [])
        for (i,item) in items.enumerated() {
            let u = item.url
            guard u != home, !temporary.contains(where: { u.pathComponents.starts(with: $0.pathComponents) }),
                  u.isFileURL || (["http","https"].contains(u.scheme ?? "") && u.user == nil &&
                  u.password == nil && u.query == nil && u.fragment == nil) else { continue }
            if i == index { result.selected = result.urls.count }
            result.urls.append(u)
            result.offsets.append(positions[item.id] ?? 0)
        }
        return result
    }
    mutating func restore(_ snapshot: Session, exists: (URL)->Bool) -> [UUID:Double] {
        self = TabBook()
        var positions = [UUID:Double]()
        var selected = 0
        for (i,url) in snapshot.urls.enumerated() {
            guard url.isFileURL ? exists(url) : ["http","https"].contains(url.scheme ?? "") else { continue }
            if i == snapshot.selected { selected = items.count }
            let tab = Tab(url:url)
            items.append(tab)
            if snapshot.offsets.indices.contains(i) { positions[tab.id] = snapshot.offsets[i] }
        }
        select(selected)
        return positions
    }
}
