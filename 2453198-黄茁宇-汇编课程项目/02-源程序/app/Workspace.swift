import AppKit
import Combine
import UniformTypeIdentifiers

private actor RenderQueue {
    func render(_ page: ScanPage, settings: ScanSettings) throws -> ScanPage {
        try Task.checkCancellation()
        return try page.adjusted(settings)
    }
}

@MainActor
final class Workspace: NSObject, ObservableObject, NSApplicationDelegate {
    @Published private(set) var items: [ScanItem] = []
    @Published private(set) var index: Int?
    @Published private(set) var exporting = false
    @Published var showPages = true
    private var batch: Task<Void, Error>?
    private var incoming: [URL] = []
    @Published private(set) var page: ScanPage?
    @Published private(set) var progress: String?
    @Published private(set) var saved: URL?
    @Published var mode: ScanMode = .enhanced {
        didSet {
            if let index, items[index].mode != mode { items[index].mode = mode }
            saved = nil
            encodeMS = nil
        }
    }
    @Published var error: String?
    @Published var editing = false
    @Published var analyzing = false
    @Published var compare = false
    @Published var settings = ScanSettings()
    @Published private(set) var updating = false
    @Published private(set) var encodeMS: Double?
    private let queue = RenderQueue()
    private var pending: Task<Void, Never>?

    var busy: Bool { progress != nil || updating || editing || analyzing }

    func adjust(_ value: ScanSettings) {
        guard let page, let index, progress == nil, !editing, !analyzing else { return }
        pending?.cancel()
        settings = value
        updating = settings != page.settings
        guard updating else { return }
        pending = Task {
            do {
                try await Task.sleep(for: .milliseconds(100))
                let result = try await queue.render(page, settings: value)
                try Task.checkCancellation()
                self.page = result
                items[index].settings = result.settings
                saved = nil
                encodeMS = nil
            } catch is CancellationError { return }
            catch {
                if Task.isCancelled { return }
                settings = page.settings
                self.error = error.localizedDescription
            }
            updating = false
        }
    }

    func choose() {
        guard !busy else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.jpeg, .png, UTType(filenameExtension: "pgm") ?? .image]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.prompt = items.isEmpty ? "导入" : "添加页面"
        if panel.runModal() == .OK { open(panel.urls) }
    }

    // Finder can send several URLs in one event, or another event during a scan.
    func application(_ application: NSApplication, open urls: [URL]) {
        incoming.append(contentsOf: urls)
        drainIncoming()
    }

    func drainIncoming() {
        guard !busy, !incoming.isEmpty else { return }
        let files = incoming
        incoming.removeAll()
        open(files)
    }

    func open(_ urls: [URL]) {
        guard !busy, !urls.isEmpty else { return }
        guard urls.allSatisfy(\.isFileURL) else { error = ScanError.unreadable.localizedDescription; return }
        let start = items.count
        items.append(contentsOf: urls.map { ScanItem(source: $0) })
        showPages = true
        select(start)
    }

    func select(_ position: Int) {
        guard !busy, items.indices.contains(position) else { return }
        let item = items[position]
        index = position
        page = nil
        mode = item.mode
        settings = item.settings
        progress = "正在读取第 \(position + 1) 页…"
        Task {
            defer { progress = nil }
            do {
                let (result, revision) = try await Task.detached(priority: .userInitiated) {
                    try item.load(checkRevision: false)
                }.value
                items[position].revision = revision
                items[position].failure = nil
                page = result
            } catch { items[position].failure = error.localizedDescription }
        }
    }

    func move(_ offset: Int) {
        guard !busy, let index, items.indices.contains(index + offset) else { return }
        items.swapAt(index, index + offset)
        self.index = index + offset
        saved = nil
    }

    func removeCurrent() {
        guard !busy, let index else { return }
        self.index = nil
        items.remove(at: index)
        if items.isEmpty { clear() } else { select(min(index, items.count - 1)) }
    }

    func clear() {
        guard !busy else { return }
        index = nil
        items = []
        page = nil
        mode = .enhanced
        compare = false
        settings = .init()
    }

    func resetCropAndRetry() {
        guard !busy, let index else { return }
        items[index].corners = nil
        select(index)
    }

    func copySettingsToAll() {
        guard !busy, page != nil else { return }
        items = items.map { item in
            var copy = item
            copy.settings = settings
            copy.mode = mode
            return copy
        }
        saved = nil
    }

    func apply(_ points: [CGPoint]) {
        guard progress == nil, let page, let index else { return }
        editing = false
        progress = "正在校正页面…"
        Task {
            defer { progress = nil }
            do {
                self.page = try await Task.detached(priority: .userInitiated) {
                    try page.corrected(points)
                }.value
                items[index].corners = self.page?.corners
                encodeMS = nil
                saved = nil
            } catch { self.error = error.localizedDescription }
        }
    }

    func save() {
        guard !busy, let page else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "\(page.source.deletingPathExtension().lastPathComponent)-\(mode.rawValue).png"
        panel.prompt = "导出"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let selected = mode
        let sources = items.map(\.source)
        progress = "正在导出 PNG…"
        Task {
            defer { progress = nil }
            do {
                encodeMS = try await Task.detached(priority: .userInitiated) {
                    for source in sources { try ScanPage.protect(source: source, target: url) }
                    return try page.export(selected, to: url)
                }.value
                saved = url
            } catch { self.error = error.localizedDescription }
        }
    }

    func savePDF() {
        guard !busy, !items.isEmpty else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "扫描文档.pdf"
        panel.prompt = "导出 PDF"
        if panel.runModal() == .OK, let url = panel.url { export(.pdf(url)) }
    }

    func saveImages() {
        guard !busy, !items.isEmpty else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "保存到此处"
        panel.message = "将在所选位置新建文件夹，按页码保存 PNG。"
        guard panel.runModal() == .OK, let parent = panel.url else { return }
        var name = "ScanLite"
        var counter = 1
        while FileManager.default.fileExists(atPath: parent.appendingPathComponent(name).path) {
            counter += 1
            name = "ScanLite \(counter)"
        }
        export(.pngFolder(parent.appendingPathComponent(name, isDirectory: true)))
    }

    func export(_ output: BatchExport.Output) {
        guard !busy, !items.isEmpty else { return }
        let snapshot = items
        progress = "正在准备导出…"
        saved = nil
        exporting = true
        let worker = Task.detached(priority: .userInitiated) { [weak self] in
            try BatchExport.write(snapshot, to: output) { position in
                Task { @MainActor [weak self] in
                    guard let self, self.exporting else { return }
                    self.progress = "正在导出第 \(position + 1) / \(snapshot.count) 页"
                }
            }
        }
        batch = worker
        Task {
            defer {
                batch = nil
                exporting = false
                progress = nil
            }
            do {
                try await worker.value
                saved = output.url
            } catch is CancellationError {
                // Cancellation leaves the queue and any existing output intact.
            } catch BatchError.page(let i, _, let reason) {
                index = i
                page = nil
                mode = items[i].mode
                settings = items[i].settings
                items[i].failure = reason
                showPages = true
            } catch { self.error = error.localizedDescription }
        }
    }

    func cancelExport() {
        batch?.cancel()
        exporting = false
        progress = "正在取消导出…"
    }
}
