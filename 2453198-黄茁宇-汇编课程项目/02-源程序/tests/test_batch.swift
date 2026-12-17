import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Darwin

@main
struct TestBatch {

    private static func check(_ value: Bool, _ message: String) {
        if !value { fatalError(message) }
    }

    static func pdfCheck(_ url: URL, _ items: [ScanItem]) throws {
        guard let doc = CGPDFDocument(url as CFURL) else { fatalError("cannot open PDF") }
        check(doc.numberOfPages == items.count, "missing PDF pages")
        for (i, item) in items.enumerated() {
            let source = try item.load(checkRevision: false).0.image(item.mode)
            let page = doc.page(at: i + 1)!
            let box = page.getBoxRect(.mediaBox)
            let w = source.width, h = source.height
            check(abs(box.width * 300/72 - CGFloat(w)) < 0.01 &&
                  abs(box.height * 300/72 - CGFloat(h)) < 0.01, "wrong size or order")
            // Render both with the same device-gray destination. A flip or wrong mode must fail.
            func render(_ draw: (CGContext) -> Void) -> [UInt8] {
                var pixels = [UInt8](repeating: 127, count: w * h)
                pixels.withUnsafeMutableBytes { buffer in
                    let context = CGContext(data: buffer.baseAddress, width: w, height: h,
                                            bitsPerComponent: 8, bytesPerRow: w,
                                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
                    context.interpolationQuality = .none
                    draw(context)
                }
                return pixels
            }
            let expected = render { $0.draw(source, in: CGRect(x: 0, y: 0, width: w, height: h)) }
            let actual = render {
                $0.scaleBy(x: CGFloat(w) / box.width, y: CGFloat(h) / box.height)
                $0.drawPDFPage(page)
            }
            let diff = zip(expected, actual).filter { abs(Int($0) - Int($1)) > 1 }.count
            check(diff == 0, "PDF raster differs on page \(i + 1), \(diff) pixels")
        }
    }

    @MainActor
    private static func idle(_ model: Workspace) async throws {
        let deadline = ContinuousClock.now + .seconds(15)
        while model.busy {
            check(ContinuousClock.now < deadline, "stuck in workspace")
            try await Task.sleep(for: .milliseconds(5))
        }
        check(model.error == nil, model.error ?? "")
    }

    @MainActor
    static func main() async throws {
        let args = CommandLine.arguments
        let fm = FileManager.default
        let source = URL(fileURLWithPath: args[1])
        if args.count > 2 && args[2] == "--memory" {
            let n = Int(args[3])!
            let scratch = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
            defer { try? fm.removeItem(at: scratch) }
            let items = (0..<n).map { _ in ScanItem(source: source) }
            try BatchExport.write(items, to: .pdf(scratch))
            var usage = rusage()
            check(getrusage(RUSAGE_SELF, &usage) == 0, "getrusage")
            print("\(n),\(usage.ru_maxrss),\(try ScanItem.Revision(scratch).size!)")
            return
        }
        if args.count > 2 && args[2] == "--photos" {
            let dest = URL(fileURLWithPath: args[3])
            check(!fm.fileExists(atPath: dest.path), "destination exists")
            let items = ([args[1]] + Array(args.dropFirst(4))).map {
                ScanItem(source: URL(fileURLWithPath: $0))
            }
            try BatchExport.write(items, to: .pdf(dest))
            try pdfCheck(dest, items)
            print("Verified", items.count, "pages")
            return
        }
        if args.count > 2 && args[2] == "--sample" {
            let dest = URL(fileURLWithPath: args[3])
            check(!fm.fileExists(atPath: dest.path), "sample path already exists")
            let photo = ScanItem(source: source)
            let page = try photo.load(checkRevision: false).0
            var corrected = photo
            corrected.corners = page.detect()
            corrected.mode = .binary
            let items = [corrected, ScanItem(source: URL(fileURLWithPath: args[4])), photo]
            try BatchExport.write(items, to: .pdf(dest))
            try pdfCheck(dest, items)
            return
        }
        let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: folder) }
        let pdf = folder.appendingPathComponent("合并 扫描.pdf")
        let pngs = folder.appendingPathComponent("分页", isDirectory: true)
        let second = folder.appendingPathComponent("测试图.jpg")
        let broken = folder.appendingPathComponent("待修复.pgm")
        try Data("P5\n9 20\n255\n".utf8).write(to: broken)
        let image = try ScanPage(url: source).original
        let dest = CGImageDestinationCreateWithURL(second as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, image, [kCGImagePropertyOrientation: 6] as CFDictionary)
        check(CGImageDestinationFinalize(dest), "JPEG fixture")
        let model = Workspace()
        model.open([source, second, broken])
        try await idle(model)
        check(model.items.count == 3 && model.index == 0, "import")
        let crop = [CGPoint(x: 1, y: 1), CGPoint(x: 602, y: 3),
                    CGPoint(x: 590, y: 340), CGPoint(x: 4, y: 344)]
        model.apply(crop)
        try await idle(model)
        model.mode = .binary
        let settings = ScanSettings(background: 75, window: 45, strength: 14)
        model.adjust(settings)
        try await idle(model)
        let preview = folder.appendingPathComponent("preview.png")
        try model.page!.export(.binary, to: preview)
        model.move(1)
        check(model.items[1].source == source && model.index == 1, "move")
        model.select(0)
        try await idle(model)
        check(model.page!.original.width == image.height && model.page!.original.height == image.width, "EXIF")
        check(model.mode == .enhanced && model.page!.corners == nil, "settings leaked")
        model.select(1)
        try await idle(model)
        check(model.mode == .binary && model.page!.corners == crop && model.settings == settings, "lost edits")

        let old = Data("existing file".utf8)
        try old.write(to: pdf)
        model.export(.pdf(pdf))
        try await idle(model)
        check(model.index == 2 && model.items[2].failure != nil, "failed page not selected")
        check(try Data(contentsOf: pdf) == old, "failed export overwrote target")
        try Data(contentsOf: source).write(to: broken, options: .atomic)
        model.select(2)
        try await idle(model)
        check(model.page != nil && model.items[2].failure == nil, "retry")
        let items = model.items
        for output in [BatchExport.Output.pdf(pdf), .pngFolder(pngs)] {
            let task = Task.detached {
                try BatchExport.write(items, to: output) { position in
                    if position == 1 { withUnsafeCurrentTask { $0?.cancel() } }
                }
            }
            do { try await task.value; fatalError("cancel ignored") } catch is CancellationError {}
            check(try Data(contentsOf: pdf) == old && !fm.fileExists(atPath: pngs.path), "partial output")
        }
        let link = folder.appendingPathComponent("hardlink.pdf")
        try fm.linkItem(at: second, to: link)
        do { try BatchExport.write(items, to: .pdf(link)); fatalError("input alias overwritten") }
        catch ScanError.original {}
        model.export(.pdf(pdf))
        try await idle(model)
        check(model.saved == pdf, "export")
        try pdfCheck(pdf, items)
        try BatchExport.write(items, to: .pngFolder(pngs))
        let names = try fm.contentsOfDirectory(atPath: pngs.path).sorted()
        check(names == ["0001.png", "0002.png", "0003.png"], "PNG names")
        check(try Data(contentsOf: preview) == Data(contentsOf: pngs.appendingPathComponent(names[1])), "preview mismatch")
        do { try BatchExport.write(items, to: .pngFolder(pngs)); fatalError("folder overwritten") }
        catch {}
        try old.write(to: broken)
        do { try BatchExport.write(items, to: .pdf(pdf)); fatalError("changed original accepted") }
        catch BatchError.page(2, _, _) {}
        check(CGPDFDocument(pdf as CFURL)?.numberOfPages == 3, "lost previous document")
        check(try fm.contentsOfDirectory(atPath: folder.path).allSatisfy { !$0.hasPrefix(".scanlite-") }, "temp leak")
        model.removeCurrent()
        try await idle(model)
        check(model.items.count == 2 && model.index == 1, "remove")
        model.copySettingsToAll()
        check(model.items.allSatisfy { $0.settings == settings && $0.mode == .binary }, "apply all")
        check(model.items[0].corners == nil && model.items[1].corners == crop, "crop overwritten")
        model.clear()
        check(model.items.isEmpty && model.page == nil, "clear")
    }
}
