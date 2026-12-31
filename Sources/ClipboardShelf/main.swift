import AppKit
import Foundation

private let maxHistory = 10

struct ClipboardEntry: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case text, image }
    let id: UUID
    let kind: Kind
    let text: String?
    let imageFile: String?
    let createdAt: Date

    var title: String {
        switch kind {
        case .text: return (text ?? "").replacingOccurrences(of: "\n", with: " ")
        case .image: return "Screenshot / Image"
        }
    }
}

final class ClipboardStore {
    private(set) var entries: [ClipboardEntry] = []
    private var lastChangeCount: Int
    private let pasteboard = NSPasteboard.general
    private let directory: URL
    private let metadataURL: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        directory = base.appendingPathComponent("ClipboardShelf", isDirectory: true)
        metadataURL = directory.appendingPathComponent("history.json")
        lastChangeCount = pasteboard.changeCount
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        load()
    }

    func poll() -> ClipboardEntry? {
        guard pasteboard.changeCount != lastChangeCount else { return nil }
        lastChangeCount = pasteboard.changeCount
        return captureCurrent()
    }

    func copy(_ entry: ClipboardEntry) {
        pasteboard.clearContents()
        switch entry.kind {
        case .text:
            pasteboard.setString(entry.text ?? "", forType: .string)
        case .image:
            guard let file = entry.imageFile,
                  let image = NSImage(contentsOf: directory.appendingPathComponent(file)) else { return }
            pasteboard.writeObjects([image])
        }
        lastChangeCount = pasteboard.changeCount
    }

    func remove(_ entry: ClipboardEntry) {
        entries.removeAll { $0.id == entry.id }
        if let file = entry.imageFile { try? FileManager.default.removeItem(at: directory.appendingPathComponent(file)) }
        save()
    }

    func image(for entry: ClipboardEntry) -> NSImage? {
        guard let file = entry.imageFile else { return nil }
        return NSImage(contentsOf: directory.appendingPathComponent(file))
    }

    private func captureCurrent() -> ClipboardEntry? {
        if let image = NSImage(pasteboard: pasteboard) {
            let id = UUID()
            let filename = "\(id.uuidString).png"
            guard let data = image.pngData else { return nil }
            do { try data.write(to: directory.appendingPathComponent(filename)) } catch { return nil }
            let entry = ClipboardEntry(id: id, kind: .image, text: nil, imageFile: filename, createdAt: Date())
            prepend(entry)
            return entry
        }
        if let string = pasteboard.string(forType: .string), !string.isEmpty {
            let entry = ClipboardEntry(id: UUID(), kind: .text, text: string, imageFile: nil, createdAt: Date())
            prepend(entry)
            return entry
        }
        return nil
    }

    private func prepend(_ entry: ClipboardEntry) {
        entries.removeAll { $0.kind == entry.kind && $0.text == entry.text && $0.imageFile == entry.imageFile }
        entries.insert(entry, at: 0)
        while entries.count > maxHistory {
            let old = entries.removeLast()
            if let file = old.imageFile { try? FileManager.default.removeItem(at: directory.appendingPathComponent(file)) }
        }
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: metadataURL),
              let saved = try? JSONDecoder().decode([ClipboardEntry].self, from: data) else { return }
        entries = Array(saved.prefix(maxHistory)).filter { entry in
            entry.kind == .text || (entry.imageFile != nil && FileManager.default.fileExists(atPath: directory.appendingPathComponent(entry.imageFile!).path))
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: metadataURL, options: .atomic)
    }
}

private extension NSImage {
    var pngData: Data? {
        guard let tiff = tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}

final class HistoryViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    let store: ClipboardStore
    let table = NSTableView()
    let scroll = NSScrollView()
    let emptyLabel = NSTextField(labelWithString: "Copy something to start your shelf")
    var onChange: (() -> Void)?

    init(store: ClipboardStore) { self.store = store; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 430))
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        let header = NSTextField(labelWithString: "Clipboard Shelf")
        header.font = .systemFont(ofSize: 18, weight: .semibold)
        header.frame = NSRect(x: 18, y: 394, width: 220, height: 24)
        root.addSubview(header)
        let hint = NSTextField(labelWithString: "Last 10 copied items")
        hint.textColor = .secondaryLabelColor; hint.font = .systemFont(ofSize: 11)
        hint.frame = NSRect(x: 18, y: 375, width: 180, height: 16); root.addSubview(hint)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("entry")); column.width = 324
        table.addTableColumn(column); table.headerView = nil; table.rowHeight = 54
        table.dataSource = self; table.delegate = self; table.backgroundColor = .clear; table.intercellSpacing = NSSize(width: 0, height: 1)
        scroll.documentView = table; scroll.hasVerticalScroller = true; scroll.drawsBackground = false
        scroll.frame = NSRect(x: 14, y: 48, width: 332, height: 315); root.addSubview(scroll)
        emptyLabel.alignment = .center; emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.frame = NSRect(x: 22, y: 190, width: 316, height: 20); root.addSubview(emptyLabel)
        let footer = NSTextField(labelWithString: "Click an item to copy it again")
        footer.alignment = .center; footer.textColor = .tertiaryLabelColor; footer.font = .systemFont(ofSize: 11)
        footer.frame = NSRect(x: 14, y: 18, width: 332, height: 16); root.addSubview(footer)
        let quit = NSButton(title: "Quit", target: self, action: #selector(quitApp))
        quit.bezelStyle = .inline; quit.frame = NSRect(x: 300, y: 12, width: 46, height: 24); root.addSubview(quit)
        view = root
        refresh()
    }

    func refresh() {
        table.reloadData()
        emptyLabel.isHidden = !store.entries.isEmpty
    }

    func numberOfRows(in tableView: NSTableView) -> Int { store.entries.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let entry = store.entries[row]
        let cell = NSTableCellView()
        let icon = NSImageView(frame: NSRect(x: 8, y: 9, width: 36, height: 36)); icon.imageScaling = .scaleProportionallyUpOrDown
        if entry.kind == .image { icon.image = store.image(for: entry) } else { icon.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: nil) }
        cell.addSubview(icon)
        let label = NSTextField(labelWithString: entry.title); label.lineBreakMode = .byTruncatingTail; label.font = .systemFont(ofSize: 13)
        label.frame = NSRect(x: 54, y: 24, width: 260, height: 18); cell.addSubview(label)
        let date = NSTextField(labelWithString: entry.createdAt.formatted(date: .omitted, time: .shortened)); date.textColor = .tertiaryLabelColor; date.font = .systemFont(ofSize: 10)
        date.frame = NSRect(x: 54, y: 8, width: 260, height: 14); cell.addSubview(date)
        return cell
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = table.selectedRow
        guard row >= 0, row < store.entries.count else { return }
        store.copy(store.entries[row]); table.deselectAll(nil); onChange?()
    }
    func menu(for row: Int) -> NSMenu {
        let menu = NSMenu(); menu.addItem(withTitle: "Copy Again", action: #selector(copySelected(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Remove", action: #selector(removeSelected(_:)), keyEquivalent: "")
        menu.items[0].representedObject = row; menu.items[1].representedObject = row
        return menu
    }
    @objc private func copySelected(_ sender: NSMenuItem) { let row = sender.representedObject as! Int; store.copy(store.entries[row]); onChange?() }
    @objc private func removeSelected(_ sender: NSMenuItem) { let row = sender.representedObject as! Int; store.remove(store.entries[row]); refresh() }
    @objc private func quitApp() { NSApp.terminate(nil) }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = ClipboardStore()
    var statusItem: NSStatusItem!
    var popover: NSPopover!
    var timer: Timer!
    var history: HistoryViewController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "clipboard", accessibilityDescription: "Clipboard Shelf")
        statusItem.button?.action = #selector(togglePopover); statusItem.button?.target = self
        history = HistoryViewController(store: store)
        history.onChange = { [weak self] in self?.popover.performClose(nil) }
        popover = NSPopover(); popover.contentViewController = history; popover.behavior = .transient; popover.contentSize = NSSize(width: 360, height: 430)
        timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
            guard let self, self.store.poll() != nil else { return }
            self.history.refresh()
        }
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown { popover.performClose(nil) } else { history.refresh(); popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY) }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
