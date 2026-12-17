import Foundation
import CoreGraphics
import Darwin

// Keep only the recipe in the queue. A repeated URL can have different edits.
struct ScanItem: Identifiable, Sendable {
    let id = UUID()
    let source: URL
    var mode: ScanMode = .enhanced
    var settings = ScanSettings()
    var corners: [CGPoint]?
    var failure: String?
    var revision: Revision?

    struct Revision: Equatable, Sendable {
        let modified: Date?
        let size: Int?
        init(_ url: URL) throws {
            let info = try URL(fileURLWithPath: url.path).resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            modified = info.contentModificationDate
            size = info.fileSize
        }
    }

    func load(checkRevision: Bool) throws -> (ScanPage, Revision) {
        let before = try Revision(source)
        if checkRevision, let revision, revision != before { throw BatchError.changed }
        let page = try ScanPage(url: source, corners: corners, settings: settings)
        guard try Revision(source) == before else { throw BatchError.changed }
        return (page, before)
    }
}

enum BatchError: LocalizedError {
    case empty, changed, pdf
    case page(Int, String, String)

    var errorDescription: String? {
        switch self {
        case .empty: "请先添加页面。"
        case .changed: "原图已更改，请重新预览并检查选框。"
        case .pdf: "PDF 写入或校验失败，请检查可用空间和保存位置。"
        case .page(let i, let name, let reason): "第 \(i + 1) 页「\(name)」处理失败。\n\(reason)"
        }
    }
}

enum BatchExport {
    enum Output: Sendable {
        case pdf(URL)
        case pngFolder(URL)

        var url: URL {
            switch self {
            case .pdf(let u), .pngFolder(let u): u
            }
        }
    }

    static func write(_ items: [ScanItem], to output: Output,
                      progress: (Int) throws -> Void = { _ in }) throws {
        guard !items.isEmpty else { throw BatchError.empty }
        let target = output.url
        let parent = target.deletingLastPathComponent()
        let fm = FileManager.default
        let scope = target.startAccessingSecurityScopedResource()
        defer { if scope { target.stopAccessingSecurityScopedResource() } }
        try Task.checkCancellation()
        for item in items { try ScanPage.protect(source: item.source, target: target) }
        // Stage on the destination volume. Publish only a complete document or directory.
        let stage = parent.appendingPathComponent(".scanlite-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: stage, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: stage) }
        let pdf = stage.appendingPathComponent("document.pdf")
        var writer: ScanPDF?
        if case .pdf = output {
            writer = try ScanPDF(url: pdf, pages: items.count)
        }
        for (index, item) in items.enumerated() {
            try Task.checkCancellation()
            try progress(index)
            try Task.checkCancellation()
            try autoreleasepool {
                let page: ScanPage
                do { page = try item.load(checkRevision: true).0 }
                catch { throw BatchError.page(index, item.source.lastPathComponent, error.localizedDescription) }
                try Task.checkCancellation()
                if let writer {
                    try writer.append(page.image(item.mode))
                } else {
                    let name = String(format: "%04d.png", index + 1)
                    try page.export(item.mode, to: stage.appendingPathComponent(name))
                }
            }
        }
        try Task.checkCancellation()
        if let writer {
            try writer.finish()
            guard let doc = CGPDFDocument(pdf as CFURL), doc.numberOfPages == items.count,
                  (1...items.count).allSatisfy({ doc.page(at: $0) != nil }) else { throw BatchError.pdf }
            try Task.checkCancellation()
            guard rename(pdf.path, target.path) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        } else {
            // A pre-existing folder must never be merged or replaced.
            try fm.moveItem(at: stage, to: target)
        }
    }
}
