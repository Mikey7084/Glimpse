import AppKit
import QuartzCore
import AVKit
import AVFoundation
import UniformTypeIdentifiers
import Security
import CryptoKit
import PDFKit
import QuickLookUI
import WebKit

// Keep decoding and audio device startup off the animation thread.
private final class InterfaceSounds {
    enum Cue: String, CaseIterable { case lift, settle, touch, dock, expand, fold, receive }
    static let shared = InterfaceSounds()
    static let key = "interfaceSounds"
    private let queue = DispatchQueue(label:"Glimpse.sounds",qos:.userInitiated)
    private var players: [Cue:AVAudioPlayer] = [:]
    private var lastPlay = -1.0

    func preload() {
        queue.async {
            guard UserDefaults.standard.bool(forKey:Self.key) else { return }
            for cue in Cue.allCases where self.players[cue] == nil {
                if let url = Bundle.main.url(forResource:cue.rawValue,withExtension:"wav",subdirectory:"Sounds") {
                    self.players[cue] = try? AVAudioPlayer(contentsOf:url)
                }
            }
        }
    }

    func play(_ cue:Cue) {
        guard UserDefaults.standard.bool(forKey:Self.key) else { return }
        let time = ProcessInfo.processInfo.systemUptime
        queue.async {
            guard UserDefaults.standard.bool(forKey:Self.key),
                  time - self.lastPlay >= 0.095,
                  ProcessInfo.processInfo.systemUptime - time < 0.15,
                  let player = self.players[cue], !player.isPlaying else { return }
            player.currentTime = 0
            if player.play() { self.lastPlay = time }
        }
    }

    func preferenceChanged() {
        if UserDefaults.standard.bool(forKey:Self.key) {
            preload()
            play(.touch)
        } else {
            queue.async {
                self.players.values.forEach { $0.stop() }
                self.players.removeAll()
                self.lastPlay = -1
            }
        }
    }
}

// The overlay stays above WebKit, PDFKit and Quick Look. Ordinary pointer
// events pass through to the document underneath.
final class FileDropSurface: NSView {
    var receive: (([URL]) -> Void)?
    private let badge = NSTextField(labelWithString: "")
    private let plate = NSView()
    private var hovering = false

    init() {
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL])
        wantsLayer = true
        layer?.cornerRadius = 12
        badge.font = .systemFont(ofSize: 14, weight: .medium)
        badge.textColor = .white
        badge.alignment = .center
        plate.wantsLayer = true
        plate.layer?.cornerRadius = 12
        plate.layer?.cornerCurve = .continuous
        plate.layer?.backgroundColor = NSColor(calibratedWhite:0.11,alpha:0.92).cgColor
        plate.isHidden = true
        plate.addSubview(badge)
        addSubview(plate)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, frame.contains(point) else { return nil }
        if hovering { return self }
        // Do not intercept normal mouse-downs, even after a file drag.
        if NSEvent.pressedMouseButtons != 0, NSApp.currentEvent?.type != .leftMouseDown,
           NSPasteboard(name: .drag).availableType(from: [.fileURL]) != nil { return self }
        return nil
    }
    private func urls(_ sender: NSDraggingInfo) -> [URL] {
        let objects = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return objects.filter { $0.isFileURL }
    }
    private func highlight(_ count: Int) {
        hovering = count > 0
        let accent = NSColor.controlAccentColor
        layer?.borderWidth = hovering ? 2 : 0
        layer?.borderColor = accent.cgColor
        layer?.backgroundColor = accent.withAlphaComponent(hovering ? 0.08 : 0).cgColor
        plate.isHidden = !hovering
        guard hovering else { return }
        badge.stringValue = count == 1 ? "Drop to open in a new tab" : "Drop to open in \(count) new tabs"
        badge.sizeToFit()
        let size = NSSize(width:badge.frame.width+36,height:badge.frame.height+22)
        plate.frame = NSRect(x:round(bounds.midX-size.width/2),y:round(bounds.midY-size.height/2),
                             width:size.width,height:size.height)
        badge.frame.origin = NSPoint(x:18,y:11)
        if !UserDefaults.standard.bool(forKey:"reduceMotion") && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let fade = CABasicAnimation(keyPath:"opacity")
            fade.fromValue = 0
            fade.toValue = 1
            fade.duration = 0.12
            fade.timingFunction = CAMediaTimingFunction(name:.easeOut)
            plate.layer?.add(fade,forKey:"dropFade")
        }
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingSourceOperationMask.contains(.copy) else { return [] }
        highlight(urls(sender).count)
        return hovering ? .copy : []
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { hovering ? .copy : [] }
    override func draggingExited(_ sender: NSDraggingInfo?) { highlight(0) }
    override func draggingEnded(_ sender: NSDraggingInfo) { highlight(0) }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let files = urls(sender)
        highlight(0)
        guard !files.isEmpty else { return false }
        receive?(files)
        return true
    }
}

final class MovingTab: NSButton {
    var moveTo: ((CGFloat) -> Void)?
    var dragPane: ((NSPoint,Bool) -> Bool)?
    override func mouseDown(with event: NSEvent) {
        guard let window = window, let cell = superview, let strip = cell.superview else { return }
        let start = event.locationInWindow
        let initial = cell.frame.origin
        var moving = false
        defer { cell.alphaValue = 1; cell.frame.origin = initial }
        while let e = window.nextEvent(matching: [.leftMouseDragged,.leftMouseUp,.keyDown]) {
            if e.type == .keyDown {
                if e.keyCode == 53 { _ = dragPane?(NSPoint(x:-1,y:-1),true); return }
                continue
            }
            let p = e.locationInWindow
            if hypot(p.x-start.x,p.y-start.y) > 4 { moving = true }
            let finished = e.type == .leftMouseUp
            if !moving {
                if finished { if bounds.contains(convert(p,from:nil)) { performClick(nil) }; return }
                continue
            }
            if dragPane?(p,finished) == true {
                cell.frame.origin = initial
                cell.alphaValue = 0.55
                if finished { return }
                continue
            }
            let location = strip.convert(p,from:nil)
            if finished {
                if location.y >= -5 && location.y <= strip.bounds.maxY+5 && window.contentView?.bounds.contains(p) == true {
                    moveTo?(location.x)
                }
                return
            }
            strip.autoscroll(with:e)
            cell.alphaValue = 0.8
            cell.frame.origin.x = location.x-cell.bounds.width/2
        }
    }
}

// Decode a short PCM window at the actual playhead. Never decode the whole
// track just to draw the meter, and skip ticks while a read is pending.
final class WaveMeter: NSView {
    private let queue = DispatchQueue(label:"Glimpse.wave",qos:.userInitiated)
    private var pending = false
    private var levels = [CGFloat](repeating:0,count:64)
    private var token: Any?
    private var player: AVPlayer?
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    func stop() {
        if let token = token { player?.removeTimeObserver(token) }
        token = nil
        player = nil
    }
    func follow(_ player: AVPlayer, file: URL) {
        self.player = player
        guard let audio = try? AVAudioFile(forReading:file),
              let buffer = AVAudioPCMBuffer(pcmFormat:audio.processingFormat,frameCapacity:4096) else { return }
        token = player.addPeriodicTimeObserver(forInterval: CMTime(value:1,timescale:24),queue:.main) { [weak self] time in
            guard let self = self, !self.pending, time.seconds.isFinite, time.seconds >= 0 else { return }
            let sample = time.seconds * audio.processingFormat.sampleRate
            guard sample < Double(audio.length) else { return }
            self.pending = true
            self.queue.async {
                audio.framePosition = AVAudioFramePosition(sample)
                buffer.frameLength = 0
                try? audio.read(into:buffer,frameCount:4096)
                var values = [CGFloat](repeating:0,count:64)
                if let channel = buffer.floatChannelData?[0] {
                    for i in 0..<Int(buffer.frameLength) {
                        values[i/64] = max(values[i/64], min(1, CGFloat(abs(channel[i]))))
                    }
                }
                let result = values
                DispatchQueue.main.async {
                    self.pending = false
                    self.levels = result
                    self.needsDisplay = true
                }
            }
        }
    }
    override func draw(_ dirtyRect: NSRect) {
        let pitch = bounds.width / CGFloat(levels.count)
        for (i,value) in levels.enumerated() {
            let h = max(3, sqrt(value) * bounds.height)
            NSColor(calibratedHue:0.48+CGFloat(i)*0.0026,saturation:0.68,brightness:0.98,alpha:1).setFill()
            NSBezierPath(roundedRect:NSRect(x:CGFloat(i)*pitch,y:(bounds.height-h)/2,width:pitch*0.64,height:h),xRadius:3,yRadius:3).fill()
        }
    }
}

@MainActor
final class Viewer: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate, NSMenuDelegate {
    private let metadata = NSTextField(labelWithString:"")
    private let split = NSSplitView()
    private let pane = NSView()
    private var secondary = false
    private var wave: WaveMeter?
    private var presenting = false
    private var usedFullScreen = false
    private var burgerY: NSLayoutConstraint!
    private var drawnIDs = [UUID]()
    private var drawnURLs = [URL]()
    private var drawnIndex = -1
    private var tabWidth: CGFloat = 0
    private var previousStamp: Date?
    private var refreshTimer: Timer?
    private var savedState: Data?
    private var positions = [UUID:Double]()
    private var activeID: UUID?
    private var lastQuery = ""
    private var match: PDFSelection?
    private let search = NSSearchField(frame:NSRect(x:0,y:0,width:235,height:26))
    private let findPanel = NSPopover()
    private let searchStatus = NSTextField(labelWithString:"")
    private var selectedID: UUID? { book.items.indices.contains(book.index) ? book.items[book.index].id : nil }

    private func rememberPosition() {
        guard let id = activeID else { return }
        if let pdf = documentView as? PDFView, let p = pdf.currentPage, let doc = pdf.document {
            positions[id] = Double(doc.index(for:p))
        } else if !scroll.isHidden {
            positions[id] = Double(scroll.contentView.bounds.minY)
        } else if let web = (documentView as? WKWebView) ?? (page.isHidden ? nil : page) {
            web.evaluateJavaScript("window.scrollY") { [weak self] value,_ in
                if let y = value as? Double { self?.positions[id] = y }
            }
        }
    }
    private func restorePosition() {
        guard let id = selectedID, let y = positions[id], y > 0, y.isFinite, y < 1e10 else { return }
        if let pdf = documentView as? PDFView, let p = pdf.document?.page(at:Int(y)) {
            pdf.go(to:p)
        } else if !scroll.isHidden {
            if let container = reader.textContainer { reader.layoutManager?.ensureLayout(for:container) }
            scroll.contentView.scroll(to:NSPoint(x:0,y:y))
            scroll.reflectScrolledClipView(scroll.contentView)
        } else if let web = (documentView as? WKWebView) ?? (page.isHidden ? nil : page) {
            web.evaluateJavaScript("window.scrollTo(0,\(y))")
        }
    }
    private func saveSession() {
        guard !secondary else { return }
        guard prefs.bool(forKey:"restore") else { prefs.removeObject(forKey:"sessionV3"); savedState = nil; return }
        let snapshot = book.session(excluding:home,temporary:tempFolders,positions:positions)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(snapshot), data != savedState {
            savedState = data
            prefs.set(data,forKey:"sessionV3")
        }
    }
    private func restoreSession() {
        guard prefs.bool(forKey:"restore"), let data = prefs.data(forKey:"sessionV3"),
              let snapshot = try? JSONDecoder().decode(TabBook.Session.self,from:data) else { return }
        positions = book.restore(snapshot) { FileManager.default.fileExists(atPath:$0.path) }
    }
    private func updateMetadata() {
        guard let url = current else { return }
        if url == home { metadata.stringValue = "Glimpse"; return }
        guard url.isFileURL else { metadata.stringValue = url.host ?? "Website"; return }
        let values = try? url.resourceValues(forKeys:[.fileSizeKey,.contentModificationDateKey,.contentTypeKey])
        let size = values?.fileSize.map { ByteCountFormatter.string(fromByteCount:Int64($0),countStyle:.file) }
        let date = values?.contentModificationDate.map { DateFormatter.localizedString(from:$0,dateStyle:.short,timeStyle:.short) }
        metadata.stringValue = [url.lastPathComponent,values?.contentType?.localizedDescription,url.hasDirectoryPath ? nil : size,date].compactMap{$0}.joined(separator:"   ·   ")
        metadata.toolTip = metadata.stringValue
    }
    private func stamp() -> Date? {
        guard let url = current, url.isFileURL, url != home else { return nil }
        return try? url.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate
    }
    @objc private func tick() {
        if prefs.bool(forKey:"autoRefresh") && window.attachedSheet == nil {
            for viewer in [self] + companions.values.map({$0.viewer}) {
                if let date = viewer.stamp(), date != viewer.previousStamp {
                    viewer.previousStamp = date
                    viewer.refresh()
                }
            }
        }
        if prefs.bool(forKey:"restore") && window.isVisible { rememberPosition(); saveSession() }
    }
    private func installReader(in host: NSView) {
        for v in [page as NSView,scroll as NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            host.addSubview(v)
            NSLayoutConstraint.activate([
                v.leadingAnchor.constraint(equalTo:host.leadingAnchor),
                v.trailingAnchor.constraint(equalTo:host.trailingAnchor),
                v.topAnchor.constraint(equalTo:host.topAnchor),
                v.bottomAnchor.constraint(equalTo:host.bottomAnchor)])
        }
        reader.isEditable = false
        reader.isSelectable = true
        reader.textContainerInset = NSSize(width:16,height:12)
        reader.usesFindBar = true
        scroll.isHidden = true
    }
    private struct Companion {
        let tab: UUID
        let viewer: Viewer
    }
    private var companions: [Int:Companion] = [:]
    private var layout = PaneLayout.slot(0)
    private let layoutButton = NSButton()
    private let dropHint = NSView()
    private let hintLabel = NSTextField(labelWithString:"")

    private func slotFor(_ id:UUID) -> Int? {
        if selectedID == id { return 0 }
        return companions.first { $0.value.tab == id }?.key
    }

    private func attach(_ tab: TabBook.Tab, at slot:Int) {
        let other = Viewer()
        other.secondary = true
        other.window = window
        other.pane.frame = split.bounds
        other.installReader(in:other.pane)
        companions[slot] = Companion(tab:tab.id,viewer:other)
        other.load(tab.url)
    }
    private func detach(_ slot:Int) {
        guard let other = companions.removeValue(forKey:slot)?.viewer else { return }
        other.clearDocument()
        other.page.stopLoading()
        other.page.pauseAllMediaPlayback()
        other.cleanup()
        other.pane.removeFromSuperview()
        layout = layout.removing(slot) ?? .slot(0)
    }
    private func rebuildPanes() {
        // Detach the leaves before replacing the divider tree so a changed
        // arrangement keeps the live document views and their scroll positions.
        pane.removeFromSuperview()
        for c in companions.values { c.viewer.pane.removeFromSuperview() }
        for view in split.arrangedSubviews { view.removeFromSuperview() }
        func build(_ tree:PaneLayout, in box:NSSplitView) {
            let nodes:[PaneLayout]
            switch tree {
            case .slot: nodes = [tree]; box.isVertical = true
            case .group(let cols, let list): nodes = list; box.isVertical = cols
            }
            box.dividerStyle = .thin
            let length = box.isVertical ? box.bounds.width : box.bounds.height
            let available = max(1,length - CGFloat(nodes.count-1)*box.dividerThickness)
            let fractions = tree.fractions
            var start: CGFloat = 0
            for (i,node) in nodes.enumerated() {
                let view:NSView
                switch node {
                case .slot(let slot):
                    guard let leaf = slot == 0 ? pane : companions[slot]?.viewer.pane else { continue }
                    view = leaf
                case .group: view = NSSplitView()
                }
                let step = available * fractions[i]
                defer { start += step + box.dividerThickness }
                view.frame = box.isVertical
                    ? NSRect(x:start,y:0,width:step,height:box.bounds.height)
                    : NSRect(x:0,y:start,width:box.bounds.width,height:step)
                view.autoresizingMask = [.width,.height]
                box.addArrangedSubview(view)
                if let nested = view as? NSSplitView { build(node,in:nested) }
            }
            box.adjustSubviews()
        }
        build(layout,in:split)
        layoutButton.contentTintColor = companions.isEmpty ? .secondaryLabelColor : .controlAccentColor
        drawnIndex = -1
        updateTabs()
    }

    private func chooseTab(_ i:Int) {
        guard book.items.indices.contains(i), i != book.index else { return }
        sounds.play(.touch)
        let incoming = book.items[i]
        if let slot = slotFor(incoming.id), slot != 0 {
            let old = book.items[book.index]
            let swapped = layout.swapping(0,slot)
            detach(slot)
            attach(old,at:slot)
            layout = swapped
            rebuildPanes()
        }
        book.select(i)
        redisplay()
    }

    @objc private func toggleSplit() {
        popup.performClose(nil)
        if !companions.isEmpty { endSplit(); return }
        if book.items.count < 2 { choose(); if book.items.count < 2 { return } }
        sounds.play(.dock)
        let pin = book.items[book.index]
        book.select(book.index == 0 ? 1 : book.index-1)
        attach(pin,at:1)
        layout = .group(columns:true,children:[.slot(0),.slot(1)])
        rebuildPanes()
        redisplay()
    }
    @objc private func endSplit() {
        if !companions.isEmpty { sounds.play(.settle) }
        for slot in Array(companions.keys) { detach(slot) }
        layout = .slot(0)
        rebuildPanes()
    }
    @objc private func removePane(_ sender:NSMenuItem) {
        sounds.play(.settle)
        detach(sender.tag)
        rebuildPanes()
    }
    @objc private func layoutMenu() {
        popup.performClose(nil)
        guard book.items.count > 1 else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        if !companions.isEmpty {
            menu.addItem(withTitle:"Single pane", action:#selector(endSplit), keyEquivalent:"").target = self
        }
        var previous = 0
        for (index,preset) in PanePreset.allCases.enumerated() where preset.count <= book.items.count {
            if previous != preset.count {
                if menu.numberOfItems > 0 { menu.addItem(.separator()) }
                previous = preset.count
            }
            let entry = menu.addItem(withTitle:preset.rawValue,action:#selector(useLayout(_:)),keyEquivalent:"")
            entry.tag = index
            entry.target = self
            entry.state = preset.layout(layout.slots) == layout ? .on : .off
        }
        if !companions.isEmpty {
            menu.addItem(.separator())
            for slot in layout.slots where slot != 0 {
                guard let side = companions[slot],let file = side.viewer.current else { continue }
                let name = file.isFileURL ? file.lastPathComponent : (file.host ?? "Website")
                let item = menu.addItem(withTitle:"Remove pane · " + String(name.prefix(36)),action:#selector(removePane(_:)),keyEquivalent:"")
                item.target = self
                item.tag = slot
            }
        }
        let anchor = layoutButton.isHiddenOrHasHiddenAncestor ? burger : layoutButton
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:anchor.bounds.minY),in:anchor)
    }
    @objc private func useLayout(_ sender:NSMenuItem) {
        let preset = PanePreset.allCases[sender.tag]
        var slots = layout.slots
        while slots.count > preset.count, let extra = slots.last(where: { $0 != 0 }) {
            detach(extra)
            slots.removeAll { $0 == extra }
        }
        for tab in book.items where slots.count < preset.count && slotFor(tab.id) == nil {
            guard let free = (1..<PaneLayout.limit).first(where:{ companions[$0] == nil }) else { break }
            attach(tab,at:free)
            slots.append(free)
        }
        if let tree = preset.layout(slots) {
            if layout != tree { sounds.play(.dock) }
            layout = tree
            rebuildPanes()
        }
    }

    private func showHint(_ rect:NSRect,_ label:String,blocked:Bool = false) {
        let color:NSColor = blocked ? .systemOrange : .controlAccentColor
        if dropHint.superview == nil {
            dropHint.wantsLayer = true
            dropHint.layer?.cornerRadius = 10
            dropHint.layer?.borderWidth = 2
            hintLabel.alignment = .center
            hintLabel.lineBreakMode = .byTruncatingTail
            hintLabel.font = .systemFont(ofSize:13,weight:.semibold)
            hintLabel.textColor = .white
            hintLabel.wantsLayer = true
            hintLabel.layer?.cornerRadius = 8
            dropHint.addSubview(hintLabel)
            dropSurface.addSubview(dropHint)
        }
        dropHint.isHidden = false
        dropHint.frame = rect.insetBy(dx:min(4,rect.width/4),dy:min(4,rect.height/4))
        dropHint.layer?.borderColor = color.cgColor
        dropHint.layer?.backgroundColor = color.withAlphaComponent(0.16).cgColor
        hintLabel.stringValue = label
        hintLabel.layer?.backgroundColor = NSColor(calibratedWhite:0.12,alpha:0.91).cgColor
        let w = min(hintLabel.intrinsicContentSize.width+24,max(0,dropHint.bounds.width-8))
        hintLabel.frame = NSRect(x:dropHint.bounds.midX-w/2,y:dropHint.bounds.midY-12,width:w,height:24)
    }

    private func handleTabDrag(_ id:UUID, point:NSPoint, finish:Bool) -> Bool {
        dropHint.isHidden = true
        guard split.bounds.contains(split.convert(point,from:nil)) else { return false }
        for target in layout.slots {
            guard let view = target == 0 ? pane : companions[target]?.viewer.pane else { continue }
            let rect = view.convert(view.bounds,to:dropSurface)
            let pos = dropSurface.convert(point,from:nil)
            guard rect.contains(pos), rect.width > 0, rect.height > 0 else { continue }
            if let origin = slotFor(id) {
                if origin != target {
                    if finish { sounds.play(.dock); layout = layout.swapping(origin,target); rebuildPanes() }
                    else { showHint(rect,"Swap panes") }
                }
                return true
            }
            guard let free = (1..<PaneLayout.limit).first(where:{ companions[$0] == nil }) else {
                if !finish { showHint(rect,"Four-pane limit",blocked:true) }
                return true
            }
            let edge = PaneEdge.nearest(x:(pos.x-rect.minX)/rect.width,y:(rect.maxY-pos.y)/rect.height)
            if finish {
                guard let tab = book.items.first(where:{$0.id == id}) else { return true }
                sounds.play(.dock)
                attach(tab,at:free)
                layout = layout.inserting(free,at:target,edge:edge)
                rebuildPanes()
            } else {
                let cut:CGRectEdge
                switch edge {
                case .left: cut = .minXEdge
                case .right: cut = .maxXEdge
                case .top: cut = .maxYEdge
                case .bottom: cut = .minYEdge
                }
                let half = rect.divided(atDistance:(edge.columns ? rect.width : rect.height)/2,from:cut).slice
                showHint(half,"Split " + edge.rawValue)
            }
            return true
        }
        return true
    }
    @objc private func togglePresentation() {
        popup.performClose(nil)
        presenting.toggle()
        if presenting { findPanel.performClose(nil); usedFullScreen = !window.styleMask.contains(.fullScreen) }
        updateBar(prefs.bool(forKey:"compact"))
        if usedFullScreen && presenting != window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
    }
    @objc private func didExitScreen(_ n: Notification) {
        if presenting { presenting = false; updateBar(prefs.bool(forKey:"compact")) }
    }
    @objc private func nextTab() { shiftSelection(1) }
    @objc private func previousTab() { shiftSelection(-1) }
    private func shiftSelection(_ step:Int) {
        guard book.items.count > 1 else { return }
        chooseTab((book.index+step+book.items.count)%book.items.count)
    }
    @objc private func moveLeft() { reorder(book.index,book.index-1) }
    @objc private func moveRight() { reorder(book.index,book.index+1) }
    private func reorder(_ from:Int,_ to:Int) {
        drawnIndex = -1
        if from != to && book.items.indices.contains(to) { sounds.play(.dock) }
        book.move(from:from,to:to)
        updateTabs()
        saveSession()
    }
    @objc private func toggleSource() {
        guard canChooseView else { return }
        prefs.set(!source,forKey:"source."+family)
        redisplay()
    }
    @objc private func find() {
        popup.performClose(nil)
        if !scroll.isHidden {
            window.makeFirstResponder(reader)
            let item = NSMenuItem()
            item.tag = NSTextFinder.Action.showFindInterface.rawValue
            reader.performTextFinderAction(item)
            return
        }
        if findPanel.isShown { window.makeFirstResponder(search); search.selectText(nil); return }
        search.placeholderString = "Find in this view"
        search.target = self
        search.action = #selector(findNext)
        search.sendsSearchStringImmediately = false
        search.sendsWholeSearchString = true
        search.widthAnchor.constraint(greaterThanOrEqualToConstant:200).isActive = true
        searchStatus.stringValue = ""
        searchStatus.font = .systemFont(ofSize:11)
        searchStatus.textColor = .secondaryLabelColor
        let controls = NSStackView(views:[search,icon("chevron.up","Previous match",#selector(findPrevious)),icon("chevron.down","Next match",#selector(findNext))])
        let box = NSStackView(views:[controls,searchStatus])
        box.orientation = .vertical
        box.alignment = .leading
        box.edgeInsets = .init(top:10,left:12,bottom:8,right:12)
        let vc = NSViewController()
        vc.view = box
        findPanel.contentViewController = vc
        findPanel.contentSize = box.fittingSize
        findPanel.behavior = .transient
        findPanel.animates = false
        findPanel.show(relativeTo:NSRect(x:pane.bounds.midX,y:pane.bounds.maxY-8,width:1,height:1),of:pane,preferredEdge:.minY)
        search.window?.makeFirstResponder(search)
        search.selectText(nil)
    }
    @objc private func findPrevious() { searchView(backwards:true) }
    @objc private func findNext() { searchView(backwards:false) }
    private func searchView(backwards:Bool) {
        if !scroll.isHidden {
            let item = NSMenuItem()
            item.tag = (backwards ? NSTextFinder.Action.previousMatch : NSTextFinder.Action.nextMatch).rawValue
            reader.performTextFinderAction(item)
            return
        }
        let q = search.stringValue
        guard !q.isEmpty else { if !findPanel.isShown { find() }; return }
        if q != lastQuery { match = nil; lastQuery = q }
        if let pdf = documentView as? PDFView, let doc = pdf.document {
            let opts: NSString.CompareOptions = backwards ? [.caseInsensitive,.backwards] : [.caseInsensitive]
            match = doc.findString(q,fromSelection:match,withOptions:opts) ?? doc.findString(q,fromSelection:nil,withOptions:opts)
            if let hit = match { pdf.setCurrentSelection(hit,animate:animate); pdf.go(to:hit) }
            searchStatus.stringValue = match == nil ? "No matches" : "Match selected"
        } else if let web = (documentView as? WKWebView) ?? (page.isHidden ? nil : page) {
            let options = WKFindConfiguration()
            options.backwards = backwards
            options.wraps = true
            web.find(q,configuration:options) { [weak self] result in
                self?.searchStatus.stringValue = result.matchFound ? "Match selected" : "No matches in this view"
            }
        } else { searchStatus.stringValue = "Switch to Reader or Source to find text." }
    }

    @objc private func convertFile() {
        popup.performClose(nil)
        guard let original = current, original != home else { return }
        let pic = (documentView as? NSImageView)?.image
        let pdf = (documentView as? PDFView)?.document
        let media = (documentView as? AVPlayerView)?.player?.currentItem?.asset
        let web = (documentView as? WKWebView) ?? (page.isHidden ? nil : page)
        var formats: [String] = []
        if pic != nil { formats = ["png","jpg","tiff"] }
        else if !scroll.isHidden && prior.isHidden && more.isHidden { formats = ["txt","rtf","html"] }
        else if let asset = media {
            let presets = AVAssetExportSession.exportPresets(compatibleWith:asset)
            if presets.contains(AVAssetExportPresetAppleM4A) { formats.append("m4a") }
            if presets.contains(AVAssetExportPresetHighestQuality),
               let video = AVAssetExportSession(asset:asset,presetName:AVAssetExportPresetHighestQuality) {
                if video.supportedFileTypes.contains(.mp4) { formats.append("mp4") }
                if video.supportedFileTypes.contains(.mov) { formats.append("mov") }
            }
        }
        else if pdf != nil { formats = ["txt"] }
        else if web != nil { formats = ["pdf","txt"] }
        else if officeTypes[original.pathExtension.lowercased()] != nil { formats = ["txt","rtf","html"] }
        guard !formats.isEmpty else { showError("Choose a picture, a PDF with text, or an open text, Reader or web preview to export."); return }
        let choice = NSAlert()
        choice.messageText = "Export a copy"
        choice.informativeText = web != nil ? "Exports the currently displayed page." : "Choose the output format."
        let format = NSPopUpButton(frame:NSRect(x:0,y:0,width:200,height:27))
        format.addItems(withTitles:formats.map{$0.uppercased()})
        choice.accessoryView = format
        choice.addButton(withTitle:"Continue")
        choice.addButton(withTitle:"Cancel")
        guard choice.runModal() == .alertFirstButtonReturn else { return }
        let ext = formats[format.indexOfSelectedItem]
        let panel = NSSavePanel()
        if let type = UTType(filenameExtension:ext) { panel.allowedContentTypes = [type] }
        panel.nameFieldStringValue = original.deletingPathExtension().lastPathComponent + " copy." + ext
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        guard dest.resolvingSymlinksInPath() != original.resolvingSymlinksInPath() else {
            showError("Choose a new name to preserve the original file."); return
        }
        func save(_ data:Data?) {
            guard let data = data, !data.isEmpty else { showError("No readable content to export."); return }
            do { try data.write(to:dest,options:.atomic) } catch { showError(error.localizedDescription) }
        }
        if let asset = media {
            let preset = ext == "m4a" ? AVAssetExportPresetAppleM4A : AVAssetExportPresetHighestQuality
            guard let task = AVAssetExportSession(asset:asset,presetName:preset) else { showError("This media format cannot be converted."); return }
            let work = dest.deletingLastPathComponent().appendingPathComponent("." + UUID().uuidString + "." + ext)
            task.outputURL = work
            task.outputFileType = ext == "m4a" ? .m4a : (ext == "mov" ? .mov : .mp4)
            window.title = "Exporting " + dest.lastPathComponent + "…"
            task.exportAsynchronously { [weak self] in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    defer { try? FileManager.default.removeItem(at:work) }
                    if let file = self.current { self.identify(file) }
                    do {
                        guard task.status == .completed else { throw task.error ?? CocoaError(.fileWriteUnknown) }
                        if FileManager.default.fileExists(atPath:dest.path) {
                            _ = try FileManager.default.replaceItemAt(dest,withItemAt:work)
                        } else { try FileManager.default.moveItem(at:work,to:dest) }
                        NSWorkspace.shared.activateFileViewerSelecting([dest])
                    } catch { self.showError(error.localizedDescription) }
                }
            }
        } else if let pic = pic, let tiff = pic.tiffRepresentation, let bitmap = NSBitmapImageRep(data:tiff) {
            save(bitmap.representation(using:ext=="png" ? .png : (ext=="jpg" ? .jpeg : .tiff),properties:[.compressionFactor:0.94]))
        } else if let doc = pdf {
            save(doc.string?.data(using:.utf8))
        } else if let web = web {
            if ext == "pdf" {
                web.createPDF { result in save(try? result.get()) }
            } else {
                web.evaluateJavaScript("document.body.innerText") { value,_ in save((value as? String)?.data(using:.utf8)) }
            }
        } else {
            do {
                let text:NSAttributedString
                if !scroll.isHidden { text = reader.attributedString() }
                else if let type = officeTypes[original.pathExtension.lowercased()] {
                    text = try NSAttributedString(url:original,options:[.documentType:type],documentAttributes:nil)
                } else { throw CocoaError(.fileReadCorruptFile) }
                if ext == "txt" { save(text.string.data(using:.utf8)) }
                else {
                    let type:NSAttributedString.DocumentType = ext == "rtf" ? .rtf : .html
                    save(try text.data(from:NSRange(location:0,length:text.length),documentAttributes:[.documentType:type]))
                }
            } catch { showError(error.localizedDescription) }
        }
    }

    private let sounds = InterfaceSounds.shared
    private let prefs = UserDefaults.standard
    private let burger = NSButton()
    private let toolbar = NSStackView()
    private let tabs = NSScrollView()
    private let addTab = NSButton()
    private let arrow = NSButton()
    private let dropSurface = FileDropSurface()
    private let popup = NSPopover()
    private var topSpace: NSLayoutConstraint!
    private var book = TabBook()
    private var current: URL? { book.current }
    private var actionItems: [URL] = []
    private var tempFolders: [URL] = []
    private var sourceOffset = 0
    private var sourceSize = 0
    private let more = NSButton()
    private let prior = NSButton()
    private var zipCache: [URL:URL] = [:]
    private var zipFolder: URL?
    private var midi: AVMIDIPlayer?
    private var family: String {
        guard let url = current, url.isFileURL, !url.hasDirectoryPath else { return "Default" }
        return url.pathExtension.isEmpty ? "Extensionless" : url.pathExtension.lowercased()
    }
    private var source: Bool {
        let key = "source." + family
        return prefs.object(forKey: key) == nil ? prefs.bool(forKey: "defaultSource") : prefs.bool(forKey: key)
    }
    private func icon(_ name: String, _ label: String, _ action: Selector, _ existing: NSButton? = nil) -> NSButton {
        let button = existing ?? NSButton()
        button.title = ""
        button.image = NSImage(systemSymbolName: name, accessibilityDescription: label)
        button.imagePosition = .imageOnly
        button.toolTip = label
        button.bezelStyle = .texturedRounded
        button.isBordered = false
        button.target = self
        button.action = action
        button.widthAnchor.constraint(equalToConstant: 30).isActive = true
        return button
    }

    private var canChooseView: Bool {
        current != home && current?.isFileURL == true && current?.hasDirectoryPath == false
    }
    private var canExport: Bool {
        guard let url = current, url != home else { return false }
        return (documentView as? NSImageView)?.image != nil ||
            (!scroll.isHidden && prior.isHidden && more.isHidden) ||
            (documentView as? AVPlayerView)?.player?.currentItem != nil ||
            (documentView as? PDFView)?.document != nil ||
            documentView is WKWebView || !page.isHidden ||
            officeTypes[url.pathExtension.lowercased()] != nil
    }

    func menuNeedsUpdate(_ menu:NSMenu) {
        let multiple = book.items.count > 1
        for item in menu.items {
            if item.isSeparatorItem { item.isHidden = !multiple; continue }
            guard let action = item.action else { continue }
            switch action {
            case #selector(convertFile): item.isHidden = !canExport
            case #selector(toggleSource): item.isHidden = !canChooseView
            case #selector(layoutMenu), #selector(previousTab), #selector(nextTab): item.isHidden = !multiple
            case #selector(moveLeft): item.isHidden = book.index <= 0
            case #selector(moveRight): item.isHidden = book.index + 1 >= book.items.count
            default: break
            }
        }
    }

    private lazy var layoutAction = NSButton(title:"Layouts", target:self, action:#selector(layoutMenu))
    private lazy var exportAction = NSButton(title:"Export…", target:self, action:#selector(convertFile))
    private lazy var toolbarOption = NSButton(checkboxWithTitle:"Show toolbar and tabs", target:self, action:#selector(toggleBar))
    private lazy var viewChoice = NSSegmentedControl(labels:["Simple", "Source"], trackingMode:.selectOne, target:self, action:#selector(changeView(_:)))
    private lazy var familyLabel = NSTextField(labelWithString:"Remember view for Default")
    private var preferenceBoxes: [NSButton] = []

    // Build and measure once on the main viewer. Split panes never need a menu.
    private func prepareSettings() {
        guard popup.contentViewController == nil else { return }
        let panel = NSViewController()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
        let title = NSTextField(labelWithString: "Settings")
        title.font = .boldSystemFont(ofSize: 17)
        stack.addArrangedSubview(title)
        stack.addArrangedSubview(toolbarOption)
        familyLabel.lineBreakMode = .byTruncatingTail
        familyLabel.widthAnchor.constraint(equalToConstant: 280).isActive = true
        stack.addArrangedSubview(familyLabel)
        stack.addArrangedSubview(viewChoice)
        for (i,label) in ["Default to source for new types","Larger text","Wrap code lines","Show hidden files","Reduce motion","Restore previous session","Auto-refresh local files","Audio visualizer","Sound effects"].enumerated() {
            let box = NSButton(checkboxWithTitle:label, target:self, action:#selector(changeOption(_:)))
            preferenceBoxes.append(box)
            box.tag = i
            stack.addArrangedSubview(box)
        }
        stack.addArrangedSubview(NSButton(title: "Open file or folder…", target: self, action: #selector(choose)))
        let actions = NSStackView(views:[layoutAction, NSButton(title:"Present",target:self,action:#selector(togglePresentation)), exportAction])
        actions.detachesHiddenViews = true
        stack.detachesHiddenViews = true
        stack.addArrangedSubview(actions)
        panel.view = stack
        popup.behavior = .transient
        popup.animates = false
        popup.contentViewController = panel
        popup.contentSize = stack.fittingSize
        stack.layoutSubtreeIfNeeded()
    }

    @objc private func settings() {
        if popup.isShown { popup.performClose(nil); return }
        prepareSettings()
        toolbarOption.state = prefs.bool(forKey:"compact") ? .off : .on
        let label = "Remember view for " + String(family.uppercased().prefix(22))
        if familyLabel.stringValue != label { familyLabel.stringValue = label }
        viewChoice.selectedSegment = source ? 1 : 0
        let hideChoice = !canChooseView
        let hideLayouts = book.items.count < 2
        let hideExport = !canExport
        if viewChoice.isHidden != hideChoice || layoutAction.isHidden != hideLayouts || exportAction.isHidden != hideExport {
            familyLabel.isHidden = hideChoice
            viewChoice.isHidden = hideChoice
            layoutAction.isHidden = hideLayouts
            exportAction.isHidden = hideExport
            if let stack = popup.contentViewController?.view {
                stack.layoutSubtreeIfNeeded()
                popup.contentSize = stack.fittingSize
            }
        }
        for box in preferenceBoxes {
            box.state = prefs.bool(forKey:keys[box.tag]) ? .on : .off
        }
        sounds.play(.touch)
        popup.show(relativeTo: burger.bounds, of: burger, preferredEdge: .minY)
        // Fade the complete popover, including its background and shadow.
        guard let host = popup.contentViewController?.view.window, host !== window else { return }
        host.alphaValue = animate ? 0 : 1
        if animate {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.145
                context.timingFunction = easing
                host.animator().alphaValue = 1
            }
        }
    }
    private let keys = ["defaultSource","largeText","wrap","hiddenFiles","reduceMotion","restore","autoRefresh","wave",InterfaceSounds.key]
    private var animate: Bool { !prefs.bool(forKey: "reduceMotion") && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    @objc private func changeOption(_ sender: NSButton) {
        prefs.set(sender.state == .on, forKey: keys[sender.tag])
        if keys[sender.tag] == InterfaceSounds.key { sounds.preferenceChanged() }
        if sender.tag == 5 { saveSession() }
        if sender.tag < 4 || (sender.tag == 7 && documentView is AVPlayerView) { popup.performClose(nil); redisplay() }
    }
    @objc private func changeView(_ sender: NSSegmentedControl) {
        popup.performClose(nil)
        prefs.set(sender.selectedSegment == 1, forKey: "source." + family)
        redisplay()
    }
    @objc private func toggleBar() {
        popup.performClose(nil)
        let hide = !prefs.bool(forKey: "compact")
        prefs.set(hide, forKey: "compact")
        sounds.play(hide ? .fold : .expand)
        updateBar(hide)
    }
    private var barGeneration = 0
    private var lastCompact: Bool?
    private let easing = CAMediaTimingFunction(controlPoints: 0.24, 0.8, 0.28, 1)

    private func updateBar(_ hide: Bool) {
        guard let content = window.contentView else { return }
        barGeneration += 1
        let generation = barGeneration
        let target: CGFloat = presenting ? 0 : (hide ? 26 : 68)
        let moving = animate && !presenting && lastCompact != nil && lastCompact != hide && topSpace.constant > 0
        lastCompact = hide
        let duration = 0.19
        let controls: [NSView] = [toolbar, tabs, addTab]
        let previous = topSpace.constant
        // Sample an interrupted slide before changing the layout. Position is
        // measured in the parent layer's coordinates, including flipped hosts.
        let down: CGFloat = content.isFlipped ? 1 : -1
        let layer = split.layer
        var start = previous
        if let layer = layer, layer.animation(forKey:"barSlide") != nil,
           let visible = layer.presentation() {
            start += down * (visible.position.y - layer.position.y)
        }
        start = min(68,max(26,start))
        layer?.removeAnimation(forKey:"barSlide")
        burger.isHidden = presenting
        arrow.isHidden = presenting
        let label = hide ? "Show toolbar and tabs" : "Hide toolbar and tabs"
        arrow.toolTip = label + " (⌘B)"
        arrow.setAccessibilityLabel(label)
        arrow.image = NSImage(systemSymbolName: hide ? "chevron.down" : "chevron.up", accessibilityDescription: label)
        let slide = moving && layer != nil
        // Keep a full-height, bottom-covering surface throughout the slide.
        // Only commit the shorter viewport when the expanded bar is in place.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            context.allowsImplicitAnimation = false
            self.burgerY.constant = hide ? 13 : 18
            self.topSpace.constant = slide ? 26 : target
            content.layoutSubtreeIfNeeded()
        }
        for view in controls + [metadata] {
            let show = !presenting && (view === metadata ? hide : !hide)
            let opacity = view.isHidden ? Float(0) : (view.layer?.presentation()?.opacity ?? 1)
            view.layer?.removeAnimation(forKey:"barFade")
            view.isHidden = !show && !slide
            if slide {
                let fade = CABasicAnimation(keyPath:"opacity")
                fade.fromValue = opacity
                fade.toValue = show ? 1 : 0
                fade.duration = show ? duration : 0.09
                fade.timingFunction = easing
                fade.fillMode = .forwards
                fade.isRemovedOnCompletion = false
                view.layer?.add(fade,forKey:"barFade")
            }
        }
        for button in [arrow,burger] {
            button.layer?.removeAnimation(forKey:"barShift")
            if slide {
                let shift = CABasicAnimation(keyPath:"position.y")
                shift.isAdditive = true
                shift.fromValue = down * (start-target) * 5 / 42
                shift.toValue = 0
                shift.duration = duration
                shift.timingFunction = easing
                button.layer?.add(shift,forKey:"barShift")
            }
        }
        arrow.layer?.removeAnimation(forKey:"barTurn")
        guard slide, let surface = layer else { return }
        let turn = CABasicAnimation(keyPath:"transform.rotation.z")
        turn.fromValue = hide ? Double.pi : -Double.pi
        turn.toValue = 0
        turn.duration = duration
        turn.timingFunction = easing
        arrow.layer?.add(turn,forKey:"barTurn")

        let motion = CABasicAnimation(keyPath:"position.y")
        motion.isAdditive = true
        motion.fromValue = down * (start-26)
        motion.toValue = down * (target-26)
        motion.duration = duration
        motion.timingFunction = easing
        motion.fillMode = .forwards
        motion.isRemovedOnCompletion = false
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self = self, self.barGeneration == generation else { return }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0
                context.allowsImplicitAnimation = false
                self.topSpace.constant = target
                self.window.contentView?.layoutSubtreeIfNeeded()
                self.split.layer?.removeAnimation(forKey:"barSlide")
                for view in [self.toolbar as NSView,self.tabs,self.addTab,self.metadata] {
                    view.isHidden = view === self.metadata ? !hide : hide
                    view.layer?.removeAnimation(forKey:"barFade")
                }
            }
        }
        surface.add(motion,forKey:"barSlide")
        CATransaction.commit()
    }
    @objc private func resized(_ note: Notification) { updateTabs(resizing:true) }

    private func updateTabs(resizing:Bool = false) {
        guard !secondary else { return }
        let count = book.items.count
        layoutButton.isHidden = count < 2
        let width = max(136, min(202, floor((window.contentView!.bounds.width - 60) / CGFloat(max(1,count)))))
        if width == tabWidth && (resizing || (drawnIndex == book.index && drawnIDs == book.items.map({$0.id}) && drawnURLs == book.items.map({$0.url}))) { return }
        drawnIDs = book.items.map { $0.id }
        drawnURLs = book.items.map { $0.url }
        drawnIndex = book.index
        tabWidth = width
        let strip = NSView(frame: NSRect(x: 0, y: 0, width: width * CGFloat(count), height: 31))
        for (i, tab) in book.items.enumerated() {
            let file = tab.url
            let active = i == book.index
            let name = file == home ? "Home" : (file.isFileURL ? file.lastPathComponent : file.host ?? file.absoluteString)
            let cell = NSView(frame: NSRect(x: CGFloat(i) * width, y: 1, width: width - 5, height: 29))
            cell.wantsLayer = true
            cell.layer?.cornerRadius = 8
            cell.layer?.backgroundColor = (active ? NSColor.controlAccentColor.withAlphaComponent(0.15) : NSColor.labelColor.withAlphaComponent(0.055)).cgColor
            let button = MovingTab(title: name, target: self, action: #selector(pickTab(_:)))
            button.dragPane = { [weak self] point,finish in
                self?.handleTabDrag(tab.id,point:point,finish:finish) ?? false
            }
            if !active && slotFor(tab.id) != nil {
                cell.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.6).cgColor
                cell.layer?.borderWidth = 1
            }
            button.moveTo = { [weak self] x in self?.reorder(i, max(0,min(count-1,Int(x/width)))) }
            button.isBordered = false
            button.alignment = .left
            button.lineBreakMode = .byTruncatingMiddle
            button.font = .systemFont(ofSize: 12, weight: active ? .semibold : .regular)
            button.contentTintColor = active ? .controlAccentColor : .secondaryLabelColor
            button.toolTip = file.isFileURL ? file.path : file.absoluteString
            button.frame = NSRect(x: 9, y: 1, width: width - 45, height: 27)
            button.tag = i
            let close = NSButton()
            close.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close " + name)
            close.imagePosition = .imageOnly
            close.isBordered = false
            close.contentTintColor = .secondaryLabelColor
            close.toolTip = "Close " + name
            close.target = self
            close.action = #selector(closeOne(_:))
            close.tag = i
            close.frame = NSRect(x: width - 34, y: 2, width: 25, height: 25)
            cell.addSubview(button)
            cell.addSubview(close)
            strip.addSubview(cell)
        }
        tabs.documentView = strip
        if count > 0 { strip.scrollToVisible(strip.subviews[book.index].frame) }
    }
    private var home: URL { Bundle.main.url(forResource: "Welcome", withExtension: "html")! }
    @objc private func pickTab(_ sender: NSButton) {
        chooseTab(sender.tag)
    }
    @objc private func newTab() {
        popup.performClose(nil)
        findPanel.performClose(nil)
        if presenting { togglePresentation() }
        sounds.play(.lift)
        openFiles([home])
        focusAddress()
    }
    @objc private func closeOne(_ sender: NSButton) { closeAt(sender.tag) }
    @objc private func closeTab() { closeAt(book.index) }
    private func closeAt(_ index: Int) {
        guard book.items.indices.contains(index) else { return }
        sounds.play(.settle)
        let active = index == book.index
        if let slot = slotFor(book.items[index].id), slot != 0 {
            detach(slot)
            rebuildPanes()
        }
        book.close(index)
        if active, let next = selectedID, let slot = companions.first(where:{$0.value.tab == next})?.key {
            detach(slot)
            rebuildPanes()
        }
        if !active { updateTabs(); saveSession(); return }
        if book.current == nil { book.append([home]) }
        redisplay()
    }
    private func openFiles(_ urls: [URL]) {
        let files = urls.filter { $0.isFileURL || isWeb($0) }
        guard !files.isEmpty else { return }
        book.append(files)
        redisplay()
    }
    private func redisplay() { if let url = current { load(url, remember: false) } }
    @objc private func pageForward() { sourceOffset += 32768; showSource() }
    @objc private func pageBack() { sourceOffset = max(0, sourceOffset - 32768); showSource() }
    private func showSource() {
        guard let file = current else { return }
        page.pauseAllMediaPlayback()
        page.stopLoading()
        do {
            let f = try FileHandle(forReadingFrom: file)
            defer { try? f.close() }
            sourceSize = Int(try f.seekToEnd())
            try f.seek(toOffset: UInt64(sourceOffset))
            let data = try f.read(upToCount: 32768) ?? Data()
            var value = ""
            if !data.contains(0), let text = String(data: data, encoding: .utf8) {
                value = text
            } else {
                for i in stride(from: 0, to: data.count, by: 16) {
                    let row = data[i..<min(i+16,data.count)]
                    let hex = row.map { String(format:"%02X", $0) }.joined(separator:" ")
                    let ascii = String(row.map { (32...126).contains($0) ? Character(UnicodeScalar($0)) : "." })
                    value += String(format:"%010llX  ", Int64(sourceOffset+i)) + hex.padding(toLength: 49, withPad:" ", startingAt:0) + ascii + "\n"
                }
            }
            clearDocument()
            textFile = file
            page.isHidden = true
            scroll.isHidden = false
            reader.string = value
            reader.font = .monospacedSystemFont(ofSize: prefs.bool(forKey:"largeText") ? 17 : 13, weight: .regular)
            reader.textColor = .textColor
            reader.scrollToBeginningOfDocument(nil)
            more.isHidden = sourceOffset + data.count >= sourceSize
            prior.isHidden = sourceOffset == 0
            identify(file)
            window.title += " · Source   \(sourceOffset)–\(sourceOffset + data.count) / \(sourceSize) bytes"
        } catch { showError(error.localizedDescription) }
    }
    private var inspectorPayload: [String:Any]?
    private func inspect(_ url: URL, kind: String = "", rows: [[String]]? = nil, details: [[String]]? = nil) throws {
        var payload: [String:Any] = ["name":url.lastPathComponent, "ext":url.pathExtension.lowercased(),
           "size":prefs.bool(forKey:"largeText") ? 18 : 15, "wrap":prefs.bool(forKey:"wrap"), "kind":kind]
        payload["reduceMotion"] = !animate
        if let rows = rows { payload["rows"] = rows }
        else if let details = details { payload["details"] = details }
        else {
            guard (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0) <= 24 * 1024 * 1024 else {
                showSource()
                return
            }
            payload["data"] = try Data(contentsOf:url).base64EncodedString()
        }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        if rows != nil { config.userContentController.add(self, name:"selectItem") }
        let view = WKWebView(frame:page.bounds, configuration:config)
        view.navigationDelegate = self
        presentDocument(view,url:url)
        inspectorPayload = payload
        let index = Bundle.main.resourceURL!.appendingPathComponent("Inspector/index.html")
        view.loadFileURL(index, allowingReadAccessTo:index.deletingLastPathComponent())
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.webView === documentView, message.frameInfo.isMainFrame,
              let i = message.body as? Int, actionItems.indices.contains(i) else { return }
        let target = actionItems[i]
        if target.isFileURL || isWeb(target) { load(target) }
    }

    private func listFolder(_ folder: URL, original: URL? = nil) throws {
        let entries = try FileManager.default.contentsOfDirectory(at:folder, includingPropertiesForKeys:[.isDirectoryKey],
            options:prefs.bool(forKey:"hiddenFiles") ? [] : [.skipsHiddenFiles])
        let sorted = entries.sorted { a,b in
            if a.hasDirectoryPath != b.hasDirectoryPath { return a.hasDirectoryPath }
            return a.lastPathComponent.localizedStandardCompare(b.lastPathComponent) == .orderedAscending
        }
        var files = sorted
        var labels = sorted.map { [$0.hasDirectoryPath ? "▸  Folder" : ($0.pathExtension.isEmpty ? "File" : $0.pathExtension.uppercased()), $0.lastPathComponent] }
        if original == nil && folder.path != "/" {
            files.insert(folder.deletingLastPathComponent(),at:0)
            labels.insert(["↑  Up","Parent folder"],at:0)
        }
        try inspect(original ?? folder,kind:original == nil ? "Folder" : "ZIP archive",rows:labels)
        actionItems = files
        if original != nil { zipFolder = folder; mode.title = "Extract…"; mode.isHidden = false }
    }

    private func extract(_ folder: URL) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Extract here"
        if panel.runModal() == .OK, let parent = panel.url {
            let name = current?.deletingPathExtension().lastPathComponent ?? "Archive"
            let dest = parent.appendingPathComponent(name + " extracted", isDirectory:true)
            do { try FileManager.default.copyItem(at:folder,to:dest); load(dest) }
            catch { showError(error.localizedDescription) }
        }
    }

    private func playlist(_ url: URL) throws {
        let items = try playlistItems(url)
        try inspect(url,kind:"Playlist",rows:items.enumerated().map { ["▶  \($0.offset+1)", $0.element.lastPathComponent] })
        actionItems = items
    }

    private func info(_ url: URL) throws {
        let a = try url.resourceValues(forKeys:[.contentTypeKey,.fileSizeKey,.contentModificationDateKey])
        var rows = [["Format",a.contentType?.localizedDescription ?? "Unknown"],
                    ["Size","\(a.fileSize ?? 0) bytes"],["Modified",a.contentModificationDate?.description ?? "—"]]
        if ["pem","cer","crt","der"].contains(url.pathExtension.lowercased()) {
            var data = try Data(contentsOf:url)
            if let pem = String(data:data,encoding:.ascii), let start = pem.range(of:"-----BEGIN CERTIFICATE-----"),
               let end = pem.range(of:"-----END CERTIFICATE-----"), start.upperBound < end.lowerBound,
               let decoded = Data(base64Encoded:String(pem[start.upperBound..<end.lowerBound]),options:.ignoreUnknownCharacters) { data = decoded }
            if let cert = SecCertificateCreateWithData(nil,data as CFData) {
                rows.insert(["Subject",SecCertificateCopySubjectSummary(cert) as String? ?? "—"],at:0)
                rows.append(["SHA-256",SHA256.hash(data:data).map{String(format:"%02X",$0)}.joined(separator:":")])
                rows.append(["Trust","Not evaluated"])
            } else { rows.append(["Certificate","No readable X.509 certificate"]) }
        }
        let handle = try FileHandle(forReadingFrom:url)
        defer { try? handle.close() }
        let prefix = try handle.read(upToCount:64) ?? Data()
        rows.append(["First bytes",prefix.map{String(format:"%02X",$0)}.joined(separator:" ")])
        rows.append(["Inspect","Use Source in the menu to read all bytes."])
        try inspect(url,kind:"Info",details:rows)
    }

    private func extended(_ file: URL) throws {
        let ext = file.pathExtension.lowercased()
        func matches(_ items: String) -> Bool { items.split(separator:" ").contains(Substring(ext)) }
        let kind = previewKind(ext)
        if kind == .archive {
            if let cached = zipCache[file] {
                try listFolder(cached,original:file)
            } else {
                let folder = try unzipPrivate(file)
                tempFolders.append(folder)
                zipCache[file] = folder
                try listFolder(folder,original:file)
            }
        } else if kind == .playlist { try playlist(file) }
        else if kind == .media {
            let asset = AVURLAsset(url:file)
            if asset.isPlayable {
                let v = AVPlayerView(frame:page.bounds)
                v.controlsStyle = .inline
                v.player = AVPlayer(playerItem:AVPlayerItem(asset:asset))
                presentDocument(v,url:file)
                if prefs.bool(forKey:"wave"), let player = v.player, ["mp3","wav","m4a","flac","aif","aiff","caf","aac","alac"].contains(ext) {
                    let meter = WaveMeter()
                    meter.translatesAutoresizingMaskIntoConstraints = false
                    v.addSubview(meter)
                    NSLayoutConstraint.activate([meter.centerXAnchor.constraint(equalTo:v.centerXAnchor),meter.centerYAnchor.constraint(equalTo:v.centerYAnchor),meter.widthAnchor.constraint(equalTo:v.widthAnchor,multiplier:0.78),meter.heightAnchor.constraint(equalTo:v.heightAnchor,multiplier:0.42)])
                    meter.follow(player,file:file)
                    wave = meter
                }
            } else { try previewDocument(file) }
        } else if kind == .image {
            if let image = NSImage(contentsOf:file) {
                let v = NSImageView(image:image)
                v.imageScaling = .scaleProportionallyUpOrDown
                v.animates = true
                presentDocument(v,url:file)
            } else { try previewDocument(file) }
        } else if kind == .info {
            try info(file)
        } else if kind == .design {
            for entry in ["previews/preview.png", "thumbnail.png", "preview.png"] {
                if let data = try? embeddedPreview(file,name:entry), let image = NSImage(data:data) {
                    let view = NSImageView(image:image)
                    view.imageScaling = .scaleProportionallyUpOrDown
                    presentDocument(view,url:file)
                    window.title += " · Embedded preview"
                    return
                }
            }
            try previewDocument(file)
        } else if ext == "ai", let pdf = PDFDocument(url:file) {
            let view = PDFView(frame:page.bounds)
            view.document = pdf
            view.autoScales = true
            presentDocument(view,url:file)
        } else if kind == .quickLook {
            try previewDocument(file)
            if matches("xlsx xlsm ods pptx odp") { mode.title = "Reader"; mode.isHidden = false }
        } else if kind == .inspector {
            try inspect(file)
            if matches("mid midi") { mode.title = "Play"; mode.isHidden = false }
        } else if kind == .plain { try displayText(file) }
        else {
            let handle = try FileHandle(forReadingFrom:file)
            defer { try? handle.close() }
            let prefix = try handle.read(upToCount:8192) ?? Data()
            if prefix.starts(with: [0x25,0x50,0x44,0x46,0x2d]) { try previewDocument(file, forcePDF:true) }
            else if prefix.starts(with:[255,254]) || prefix.starts(with:[254,255]) { try displayText(file) }
            else if prefix.contains(0) {
                if let image = NSImage(contentsOf:file) { presentDocument(NSImageView(image:image),url:file) }
                else { try info(file) }
            } else { try inspect(file) }
        }
    }
    private lazy var window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 960, height: 680),
        styleMask: [.titled, .closable, .miniaturizable, .resizable],
        backing: .buffered, defer: false)
    private lazy var page: WKWebView = {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = self
        view.allowsBackForwardNavigationGestures = true
        return view
    }()
    private let address = NSTextField(string: "")
    private let scroll = NSTextView.scrollableTextView()
    private var reader: NSTextView { scroll.documentView as! NSTextView }
    private var textFile: URL?
    private var originals: [URL: URL] = [:]
    private var root: URL?
    private var folders: [URL: URL] = [:]
    private var pending: [URL] = []
    private var ready = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let child = NSMenu(title: title)
            menu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = child
            return child
        }
        let mainMenu = submenu("Glimpse")
        mainMenu.addItem(withTitle:"Settings…",action:#selector(settings),keyEquivalent:",").target = self
        mainMenu.addItem(withTitle:"Toggle Toolbar",action:#selector(toggleBar),keyEquivalent:"b").target = self
        mainMenu.addItem(withTitle: "Quit Glimpse", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let file = submenu("File")
        file.delegate = self
        file.addItem(withTitle:"New Tab",action:#selector(newTab),keyEquivalent:"t").target = self
        file.addItem(withTitle: "Open…", action: #selector(choose), keyEquivalent: "o").target = self
        file.addItem(withTitle: "Reload", action: #selector(refresh), keyEquivalent: "r").target = self
        file.addItem(withTitle:"Close Tab",action:#selector(closeTab),keyEquivalent:"w").target = self
        file.addItem(withTitle: "Open Location…", action: #selector(focusAddress), keyEquivalent: "l").target = self
        let edit = submenu("Edit")
        for (title, action, key) in [("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
                                     ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        func command(_ m:NSMenu,_ label:String,_ action:Selector,_ key:String,_ flags:NSEvent.ModifierFlags = .command) {
            let item = m.addItem(withTitle:label,action:action,keyEquivalent:key)
            item.target = self
            item.keyEquivalentModifierMask = flags
            item.allowsKeyEquivalentWhenHidden = true
        }
        command(file,"Export As…",#selector(convertFile),"e",[.command,.shift])
        command(edit,"Find…",#selector(find),"f")
        command(edit,"Find Next",#selector(findNext),"g")
        command(edit,"Find Previous",#selector(findPrevious),"g",[.command,.shift])
        let view = submenu("View")
        view.delegate = self
        command(view,"Pane Layouts…",#selector(layoutMenu),"l",[.command,.option])
        command(view,"Toggle Split View",#selector(toggleSplit),"s",[.command,.option])
        command(view,"Toggle Presentation",#selector(togglePresentation),"p",[.command,.shift])
        command(view,"Toggle Simple / Source",#selector(toggleSource),"u")
        view.addItem(.separator())
        command(view,"Previous Tab",#selector(previousTab),"[",[.command,.shift])
        command(view,"Next Tab",#selector(nextTab),"]",[.command,.shift])
        command(view,"Move Tab Left",#selector(moveLeft),"[",[.command,.option])
        command(view,"Move Tab Right",#selector(moveRight),"]",[.command,.option])
        NSApp.mainMenu = menu

        let open = NSButton(title: "Open…", target: self, action: #selector(choose))
        let reload = NSButton(title: "Reload", target: self, action: #selector(refresh))
        let back = NSButton(title: "Back", target: self, action: #selector(previous))
        address.placeholderString = "Enter a web address"
        address.target = self
        address.action = #selector(visit)
        address.cell?.sendsActionOnEndEditing = false
        address.setContentHuggingPriority(.defaultLow, for: .horizontal)
        address.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        mode.target = self
        mode.action = #selector(switchMode)
        mode.isHidden = true
        prefs.register(defaults:["wrap":true,"restore":true,"autoRefresh":true,InterfaceSounds.key:true])
        sounds.preload()
        _ = icon("line.3.horizontal","Menu and settings",#selector(settings),burger)
        _ = icon("arrow.clockwise","Reload",#selector(refresh),reload)
        _ = icon("chevron.left","Back",#selector(previous),back)
        _ = icon("chevron.right.circle","Next bytes",#selector(pageForward),more)
        _ = icon("chevron.left.circle","Previous bytes",#selector(pageBack),prior)
        prior.isHidden = true
        more.isHidden = true
        let bar = toolbar
        bar.orientation = .horizontal
        let compare = icon("rectangle.split.2x2","Pane layouts (⌥⌘L)",#selector(layoutMenu),layoutButton)
        for b in [open,back,reload,mode,prior,more,address,compare] as [NSView] { bar.addArrangedSubview(b) }
        _ = icon("chevron.up", "Hide toolbar and tabs", #selector(toggleBar), arrow)
        _ = icon("plus","New Tab (⌘T)",#selector(newTab),addTab)
        addTab.setAccessibilityLabel("New Tab")
        addTab.contentTintColor = .controlAccentColor
        tabs.drawsBackground = false
        tabs.borderType = .noBorder
        tabs.scrollerStyle = .overlay
        tabs.hasHorizontalScroller = true
        tabs.autohidesScrollers = true
        tabs.horizontalScrollElasticity = .allowed
        bar.distribution = .fill
        bar.spacing = 5
        let content = window.contentView!
        content.wantsLayer = true
        content.layer?.masksToBounds = true
        metadata.font = .systemFont(ofSize:11,weight:.medium)
        metadata.textColor = .secondaryLabelColor
        metadata.alignment = .center
        metadata.lineBreakMode = .byTruncatingMiddle
        metadata.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        split.isVertical = true
        split.dividerStyle = .thin
        pane.frame = content.bounds
        split.addArrangedSubview(pane)
        installReader(in:pane)
        for view in [bar, tabs, addTab, split, burger, arrow, metadata, dropSurface] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        dropSurface.receive = { [weak self] files in
            self?.sounds.play(.receive)
            self?.openFiles(files)
        }
        burgerY = burger.centerYAnchor.constraint(equalTo:content.topAnchor,constant:18)
        topSpace = split.topAnchor.constraint(equalTo:content.topAnchor,constant:68)
        NSLayoutConstraint.activate([
            dropSurface.topAnchor.constraint(equalTo:content.topAnchor),
            dropSurface.bottomAnchor.constraint(equalTo:content.bottomAnchor),
            dropSurface.leadingAnchor.constraint(equalTo:content.leadingAnchor),
            dropSurface.trailingAnchor.constraint(equalTo:content.trailingAnchor),
            arrow.trailingAnchor.constraint(equalTo:content.trailingAnchor,constant:-9),
            arrow.centerYAnchor.constraint(equalTo:burger.centerYAnchor),
            tabs.heightAnchor.constraint(equalToConstant:31),
            tabs.trailingAnchor.constraint(equalTo:addTab.leadingAnchor,constant:-4),
            addTab.centerYAnchor.constraint(equalTo:tabs.centerYAnchor),
            addTab.trailingAnchor.constraint(equalTo:content.trailingAnchor,constant:-9),
            addTab.heightAnchor.constraint(equalToConstant:28),
            burger.leadingAnchor.constraint(equalTo:content.leadingAnchor,constant:9),
            burgerY,
            metadata.leadingAnchor.constraint(equalTo:burger.trailingAnchor,constant:6),
            metadata.trailingAnchor.constraint(equalTo:arrow.leadingAnchor,constant:-6),
            metadata.centerYAnchor.constraint(equalTo:burger.centerYAnchor),
            tabs.leadingAnchor.constraint(equalTo:content.leadingAnchor,constant:12),
            tabs.topAnchor.constraint(equalTo:content.topAnchor,constant:34),
            bar.trailingAnchor.constraint(equalTo:arrow.leadingAnchor,constant:-5),
            bar.leadingAnchor.constraint(equalTo:burger.trailingAnchor,constant:5),
            bar.centerYAnchor.constraint(equalTo:content.topAnchor,constant:18),
            topSpace,
            split.leadingAnchor.constraint(equalTo:content.leadingAnchor),
            split.trailingAnchor.constraint(equalTo:content.trailingAnchor),
            split.bottomAnchor.constraint(equalTo:content.bottomAnchor)
        ])
        window.title = "Glimpse"
        window.minSize = NSSize(width: 520, height: 280)
        window.isReleasedWhenClosed = false
        NotificationCenter.default.addObserver(self, selector:#selector(resized(_:)), name:NSWindow.didResizeNotification, object:window)
        NotificationCenter.default.addObserver(self, selector:#selector(didExitScreen(_:)), name:NSWindow.didExitFullScreenNotification, object:window)
        NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
            if event.keyCode == 53, let self = self, self.presenting, event.window == self.window {
                self.togglePresentation()
                return nil
            }
            return event
        }
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        ready = true
        DispatchQueue.main.async { [weak self] in self?.prepareSettings() }
        restoreSession()
        refreshTimer = Timer.scheduledTimer(timeInterval:1.5,target:self,selector:#selector(tick),userInfo:nil,repeats:true)
        refreshTimer?.tolerance = 0.3
        updateBar(prefs.bool(forKey:"compact"))
        if !pending.isEmpty {
            openFiles(pending)
            pending.removeAll()
        } else if current != nil { redisplay() }
        else if let welcome = Bundle.main.url(forResource: "Welcome", withExtension: "html") {
            load(welcome)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func application(_ application: NSApplication, open urls: [URL]) {
        if ready { window.makeKeyAndOrderFront(nil); sounds.play(.receive); openFiles(urls) } else { pending.append(contentsOf:urls) }
    }

    @objc private func choose() {
        popup.performClose(nil)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.showsHiddenFiles = prefs.bool(forKey:"hiddenFiles")
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK {
            sounds.play(.receive)
            if current == home, panel.urls.count == 1, let file = panel.url {
                load(file)
            } else {
                openFiles(panel.urls)
            }
        }
    }

    @objc private func focusAddress() {
        if prefs.bool(forKey:"compact") { toggleBar() }
        window.makeFirstResponder(address)
        address.selectText(nil)
    }

    @objc private func visit() {
        var value = address.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.contains("://") { value = "https://" + value }
        guard let url = URL(string: value), isWeb(url) else {
            showError("Enter a valid HTTP or HTTPS address.")
            return
        }
        window.makeFirstResponder(page)
        load(url)
    }

    private func isWeb(_ url: URL) -> Bool {
        ["http", "https"].contains(url.scheme?.lowercased() ?? "") && !(url.host ?? "").isEmpty
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Glimpse couldn’t open this page or file"
        alert.informativeText = message
        alert.beginSheetModal(for: window, completionHandler: nil)
    }

    private func convertArchive(_ source: URL) throws -> URL {
        guard let script = Bundle.main.url(forResource: "archive", withExtension: "py") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + ".webarchive")
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        task.arguments = ["-I", script.path, source.path, output.path]
        try task.run()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { throw CocoaError(.fileReadCorruptFile) }
        originals[output] = source
        return output
    }

    func applicationWillTerminate(_ notification: Notification) {
        refreshTimer?.invalidate()
        rememberPosition()
        saveSession()
        for c in companions.values { c.viewer.cleanup() }
        cleanup()
    }
    private func cleanup() {
        for folder in tempFolders { try? FileManager.default.removeItem(at:folder) }
        for file in originals.keys { try? FileManager.default.removeItem(at: file) }
    }

    private var documentView: NSView?
    private let mode = NSButton(title: "Reader", target: nil, action: nil)
    private let officeTypes: [String: NSAttributedString.DocumentType] = [
        "doc": .docFormat, "docx": .officeOpenXML, "odt": .openDocument
    ]

    private func clearDocument() {
        wave?.stop()
        wave = nil
        (documentView as? AVPlayerView)?.player?.pause()
        (documentView as? WKWebView)?.configuration.userContentController.removeScriptMessageHandler(forName:"selectItem")
        actionItems = []
        inspectorPayload = nil
        midi?.stop()
        midi = nil
        zipFolder = nil
        more.isHidden = true
        prior.isHidden = true
        (documentView as? QLPreviewView)?.previewItem = nil
        documentView?.removeFromSuperview()
        documentView = nil
        mode.isHidden = true
    }

    private func presentDocument(_ view: NSView, url: URL) {
        clearDocument()
        page.pauseAllMediaPlayback()
        page.stopLoading()
        textFile = url
        page.isHidden = true
        scroll.isHidden = true
        documentView = view
        pane.addSubview(view)
        view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: page.topAnchor),
            view.bottomAnchor.constraint(equalTo: page.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: page.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: page.trailingAnchor)
        ])
        let ext = url.pathExtension.lowercased()
        mode.title = ext == "pages" ? "Embedded" : "Reader"
        mode.isHidden = ext != "pages" && officeTypes[ext] == nil
        identify(url)
    }

    private func previewDocument(_ url: URL, forcePDF: Bool = false) throws {
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw CocoaError(.fileReadNoPermission)
        }
        if forcePDF || url.pathExtension.lowercased() == "pdf" {
            guard let pdf = PDFDocument(url: url) else { throw CocoaError(.fileReadCorruptFile) }
            let view = PDFView(frame: page.bounds)
            view.displayMode = .singlePageContinuous
            view.document = pdf
            view.autoScales = true
            presentDocument(view, url: url)
        } else {
            let preview: QLPreviewView? = QLPreviewView(frame: page.bounds, style: .normal)
            guard let view = preview else {
                if url.pathExtension.lowercased() == "pages" { return try showEmbeddedPages(url) }
                if officeTypes[url.pathExtension.lowercased()] != nil { return try displayText(url) }
                throw CocoaError(.fileReadUnknown)
            }
            presentDocument(view, url: url)
            view.previewItem = url as NSURL
        }
    }

    // Pages stores a PDF in older packages and a first-page image in newer ones.
    // Only read known preview entries, never unpack arbitrary archive paths.
    private func embeddedPreview(_ url: URL, name: String) throws -> Data? {
        let limit = 32 * 1024 * 1024
        if url.hasDirectoryPath {
            let item = url.appendingPathComponent(name).resolvingSymlinksInPath()
            guard item.pathComponents.starts(with: url.pathComponents),
                  let info = try? item.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                  info.isRegularFile == true, (info.fileSize ?? Int.max) <= limit else { return nil }
            return try Data(contentsOf: item)
        }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        task.arguments = ["-p", url.path, name]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardInput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try task.run()
        let handle = pipe.fileHandleForReading
        defer { try? handle.close() }
        var data = Data()
        while let block = try handle.read(upToCount: 65536), !block.isEmpty {
            if data.count + block.count > limit {
                if task.isRunning { task.terminate() }
                return nil
            }
            data.append(block)
        }
        task.waitUntilExit()
        return task.terminationStatus == 0 ? data : nil
    }

    private func showEmbeddedPages(_ url: URL) throws {
        if let bytes = try embeddedPreview(url, name: "QuickLook/Preview.pdf"),
           let pdf = PDFDocument(data: bytes) {
            let view = PDFView(frame: page.bounds)
            view.document = pdf
            view.autoScales = true
            presentDocument(view, url: url)
        } else {
            var image: NSImage?
            for name in ["preview.jpg", "preview.png", "QuickLook/Thumbnail.jpg"] {
                if let bytes = try embeddedPreview(url, name: name), let decoded = NSImage(data: bytes) {
                    image = decoded
                    break
                }
            }
            guard let image = image else {
                showError("This Pages file has no usable embedded preview. Try exporting it as PDF.")
                return
            }
            let view = NSImageView(image: image)
            view.imageScaling = .scaleProportionallyUpOrDown
            presentDocument(view, url: url)
            window.title += " · First page only"
        }
        mode.title = "Quick Look"
    }

    @objc private func switchMode() {
        guard let file = textFile else { return }
        if let folder = zipFolder { extract(folder); return }
        do {
            if ["mid","midi"].contains(file.pathExtension.lowercased()) {
                if midi?.isPlaying == true { midi?.stop(); mode.title = "Play"; return }
                midi = try AVMIDIPlayer(contentsOf:file,soundBankURL:nil)
                midi?.play { [weak self] in DispatchQueue.main.async {
                    if self?.textFile == file && self?.midi?.isPlaying != true { self?.mode.title = "Play" }
                } }
                mode.title = "Stop"
                return
            }
            if ["pptx","odp","xlsx","xlsm","ods"].contains(file.pathExtension.lowercased()) {
                if documentView is QLPreviewView {
                    try inspect(file)
                    if documentView is WKWebView { mode.title = "Preview"; mode.isHidden = false }
                } else { try extended(file) }
                return
            }
            if file.pathExtension.lowercased() == "pages" && documentView is QLPreviewView {
                try showEmbeddedPages(file)
            } else if documentView == nil || file.pathExtension.lowercased() == "pages" { try previewDocument(file) }
            else { try displayText(file) }
        } catch { showError(error.localizedDescription) }
    }

    private func displayText(_ url: URL) throws {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let document: NSAttributedString
        let ext = url.pathExtension.lowercased()
        if let type = officeTypes[ext] {
            document = try NSAttributedString(data: data, options: [.documentType: type], documentAttributes: nil)
        } else if ext == "wpd" || ext == "wp" {
            document = NSAttributedString(string: try wordPerfectText(data), attributes: [
                .font: NSFont.systemFont(ofSize: 16), .foregroundColor: NSColor.textColor
            ])
        } else if ext == "rtf" {
            document = try NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil)
        } else {
            var encoding: String.Encoding = .utf8
            if data.starts(with: [0xFF,0xFE,0,0]) || data.starts(with: [0,0,0xFE,0xFF]) {
                encoding = .utf32
            } else if data.starts(with: [0xFF,0xFE]) || data.starts(with: [0xFE,0xFF]) {
                encoding = .utf16
            } else if data.contains(0) {
                throw CocoaError(.fileReadUnknownStringEncoding)
            }
            guard let string = String(data: data, encoding: encoding) ?? String(data: data, encoding: .isoLatin1) else {
                throw CocoaError(.fileReadUnknownStringEncoding)
            }
            document = NSAttributedString(string: string, attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: prefs.bool(forKey:"largeText") ? 18 : 14, weight: .regular),
                .foregroundColor: NSColor.textColor
            ])
        }
        page.pauseAllMediaPlayback()
        page.stopLoading()
        textFile = url
        clearDocument()
        mode.title = "Preview"
        mode.isHidden = officeTypes[ext] == nil
        reader.textStorage?.setAttributedString(document)
        reader.scrollRangeToVisible(NSRange(location: 0, length: 0))
        page.isHidden = true
        scroll.isHidden = false
        window.makeFirstResponder(reader)
        identify(url)
        if ext == "tex" { window.title += " · TeX source" }
        if ext == "wpd" || ext == "wp" { window.title += " · Basic text" }
    }

    private func identify(_ url: URL) {
        guard !secondary else { return }
        updateMetadata()
        let source = originals[url] ?? url
        let home = source == Bundle.main.url(forResource: "Welcome", withExtension: "html")
        address.stringValue = home ? "" : (source.isFileURL ? source.path : source.absoluteString)
        window.title = home ? "Glimpse" : (source.host ?? source.lastPathComponent) + " — Glimpse"
    }

    private func load(_ url: URL, remember: Bool = true) {
        rememberPosition()
        if remember && current != url { book.navigate(url); if let id = selectedID { positions[id] = nil } }
        activeID = selectedID
        match = nil
        previousStamp = stamp()
        saveSession()
        defer {
            if documentView is PDFView || !scroll.isHidden { restorePosition() }
        }
        sourceOffset = 0
        updateTabs()
        if !secondary && !window.isKeyWindow && remember && NSApp.isActive { window.makeKeyAndOrderFront(nil) }
        do {
            if url.isFileURL {
                let file = url.resolvingSymlinksInPath()
                let target: URL
                if file.hasDirectoryPath && !["pages","numbers","key","rtfd"].contains(file.pathExtension.lowercased()) {
                    try listFolder(file)
                    return
                }
                if !file.hasDirectoryPath, try file.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile != true {
                    throw CocoaError(.fileReadUnsupportedScheme)
                }
                if file != home && !file.hasDirectoryPath && source { showSource(); return }
                switch previewKind(file.pathExtension) {
                case .document:
                    try previewDocument(file)
                    return
                case .web:
                    target = file
                case .mime:
                    target = try convertArchive(file)
                case .webLink:
                    let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil)
                    guard let dict = plist as? [String: Any], let link = dict["URL"] as? String,
                          let web = URL(string: link), isWeb(web) else { throw CocoaError(.fileReadCorruptFile) }
                    load(web)
                    return
                default:
                    try extended(file)
                    return
                }
                let access = target.pathExtension.lowercased() == "webarchive" ? target : target.deletingLastPathComponent()
                root = access
                page.loadFileURL(target, allowingReadAccessTo: access)
            } else if isWeb(url) {
                root = nil
                page.load(URLRequest(url: url))
            } else { return }
            clearDocument()
            textFile = nil
            scroll.isHidden = true
            page.isHidden = false
            identify(url)
        } catch {
            if url.isFileURL && !url.hasDirectoryPath && FileManager.default.isReadableFile(atPath:url.path),
               (try? url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile) == true {
                showSource()
                showError(error.localizedDescription + " Showing the original bytes instead.")
                return
            }
            clearDocument()
            page.stopLoading()
            page.isHidden = true
            textFile = url
            reader.string = "Unable to read " + url.lastPathComponent + "\n" + error.localizedDescription
            scroll.isHidden = false
            identify(url)
            showError(error.localizedDescription)
        }
    }

    @objc private func refresh() {
        if let file = textFile {
            zipCache[file] = nil
            load(current ?? file,remember:false)
        }
        else if let url = page.url, let archive = originals[url] { load(archive) }
        else { page.reloadFromOrigin() }
    }

    @objc private func previous() {
        if book.goBack() { redisplay() }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView !== page {
            guard webView === documentView, let payload = inspectorPayload else { return }
            inspectorPayload = nil
            // The bundled inspector receives a JSON literal. Return no Promise to WebKit.
            do {
                let data = try JSONSerialization.data(withJSONObject: payload)
                let json = String(decoding: data, as: UTF8.self)
                webView.evaluateJavaScript("void window.inspectFile(" + json + ")") { [weak self] _, error in
                    guard let self = self, self.documentView === webView else { return }
                    if let error = error { self.showError(error.localizedDescription) }
                    else { self.restorePosition() }
                }
            } catch { showError(error.localizedDescription) }
            return
        }
        guard let url = webView.url, textFile == nil else { return }
        if url.isFileURL { folders[url] = root } else { root = nil }
        let actual = originals[url] ?? url
        if current != actual {
            if let id = selectedID { positions[id] = nil }
            book.navigate(actual)
            updateTabs()
        }
        identify(url)
        restorePosition()
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { return decisionHandler(.cancel) }
        if webView !== page {
            decisionHandler(url == Bundle.main.resourceURL?.appendingPathComponent("Inspector/index.html") ? .allow : .cancel)
            return
        }
        if webView.url == home && url.scheme == "glimpse" && action.navigationType == .linkActivated {
            decisionHandler(.cancel)
            switch url.absoluteString {
            case "glimpse:open": choose()
            case "glimpse:location": focusAddress()
            case "glimpse:settings": settings()
            default: break
            }
            return
        }
        if action.navigationType == .backForward, let known = folders[url] { root = known }
        let local = url.isFileURL && (root.map {
            url.resolvingSymlinksInPath().pathComponents.starts(with: $0.pathComponents)
        } ?? false)
        let frameResource = action.targetFrame?.isMainFrame == false &&
            ["data","blob","about"].contains(url.scheme ?? "")
        guard local || isWeb(url) || frameResource else { return decisionHandler(.cancel) }
        if action.targetFrame == nil {
            decisionHandler(.cancel)
            webView.load(action.request)
        } else { decisionHandler(.allow) }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        NSAlert(error: error).beginSheetModal(for: window, completionHandler: nil)
    }
}

@main
struct Glimpse {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let viewer = Viewer()
        app.setActivationPolicy(.regular)
        app.delegate = viewer
        withExtendedLifetime(viewer) { app.run() }
    }
}

// Basic WordPerfect 5/6 body reader. Skip formatting records by their
// declared lengths so their binary payloads cannot appear as document text.
func wordPerfectText(_ data: Data) throws -> String {
    let b = [UInt8](data)
    let invalid = CocoaError(.fileReadCorruptFile)
    guard b.count >= 16, b.starts(with: [255,87,80,67]), b[9] == 10,
          b[10] == 0 || b[10] == 2 else { throw invalid }
    guard b[12] == 0 && b[13] == 0 else { throw CocoaError(.fileReadNoPermission) }
    let modern = b[10] == 2
    func short(_ p: Int) -> Int { Int(b[p]) + Int(b[p+1]) * 256 }
    var p = short(4) + short(6) * 65536
    guard p >= 16 && p <= b.count else { throw invalid }
    let sizes = modern ? [4,5,3,3,3,3,4,4,4,5,5,6,6,8,8] : [4,9,11,3,3,5,6,7,4,5,6,6,8,10,10,12]
    let base = modern ? 240 : 192
    var output = ""
    while p < b.count {
        let c = Int(b[p])
        if c == 255 && modern { break }
        if c >= base && c < base + sizes.count {
            let n = sizes[c-base]
            guard n <= b.count-p, b[p+n-1] == b[p] else { throw invalid }
            if c == base { output += "�" }
            if !modern && c == 193 { output += "\t" }
            p += n
        } else if c >= 208 {
            guard b.count-p >= 4 else { throw invalid }
            let n = short(p+2) + (modern ? 0 : 4)
            guard n >= 7 && n <= b.count-p, b[p+n-1] == b[p] else { throw invalid }
            if modern && c == 208 { output += b[p+1] <= 3 ? " " : "\n" }
            if modern && c == 224 { output += "\t" }
            p += n
        } else {
            if (32...126).contains(c) { output.unicodeScalars.append(UnicodeScalar(b[p])) }
            else if c == 9 || (modern && c == 198) { output += "\t" }
            else if (10...13).contains(c) { output += "\n" }
            else if modern {
                switch c {
                case 128,129,186...188,205...207: output += " "
                case 132: output += "-"
                case 180...185,189...197,199...204: output += "\n"
                default: break
                }
            } else {
                switch c {
                case 140,144,153: output += "\n"
                case 160: output += " "
                case 169...171: output += "-"
                default: break
                }
            }
            p += 1
        }
    }
    guard !output.isEmpty else { throw invalid }
    return output
}
