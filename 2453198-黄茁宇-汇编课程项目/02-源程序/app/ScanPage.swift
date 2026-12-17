import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

enum ScanMode: String, CaseIterable, Sendable {
    case enhanced = "增强灰度"
    case binary = "黑白扫描"
}

struct ScanSettings: Equatable, Sendable {
    var background = 101
    var window = 31
    var strength = 20
    var native: scanlite_settings {
        scanlite_settings(background: Int32(background), window: Int32(window), k: Double(strength) / 100)
    }
}

struct Measurement: Identifiable, Sendable {
    let id: String
    let stats: scanlite_stats?
}

enum ScanError: LocalizedError {
    case unreadable, render, original, encode, correction

    var errorDescription: String? {
        switch self {
        case .unreadable: "无法读取图片。请选择完整的 JPEG、PNG 或 8 位 PGM 文件。"
        case .render: "无法生成预览，请尝试尺寸较小的图片。"
        case .original: "请换一个文件名或保存位置，以保留原图。"
        case .encode: "无法生成 PNG 文件。"
        case .correction: "无法校正页面，请检查四角位置。"
        }
    }
}

// The C handle is immutable after construction and can be read on worker threads.
private final class Storage: @unchecked Sendable {
    let handle: OpaquePointer
    init(_ handle: OpaquePointer) { self.handle = handle }
    deinit { scanlite_close(handle) }

    // Each image retains the owner until Core Graphics is finished reading it.
    func image(_ pixels: UnsafePointer<UInt8>?, _ width: Int, _ height: Int,
               _ stride: Int, color: Bool = false) throws -> CGImage {
        guard let pixels else { throw ScanError.render }
        let owner = Unmanaged.passRetained(self)
        guard let provider = CGDataProvider(dataInfo: owner.toOpaque(), data: pixels, size: stride * height,
            releaseData: { info, _, _ in Unmanaged<Storage>.fromOpaque(info!).release() }) else {
            owner.release()
            throw ScanError.render
        }
        let space = color ? CGColorSpace(name: CGColorSpace.sRGB)! : CGColorSpaceCreateDeviceGray()
        let alpha: CGImageAlphaInfo = color ? .premultipliedLast : .none
        guard let image = CGImage(width: width, height: height, bitsPerComponent: 8,
                                  bitsPerPixel: color ? 32 : 8, bytesPerRow: stride, space: space,
                                  bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue), provider: provider,
                                  decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { throw ScanError.render }
        return image
    }
}

struct ScanPage: Sendable {
    let source: URL
    private let storage: Storage
    let original: CGImage
    let aligned: CGImage
    let settings: ScanSettings
    var decodeMS: Double { scanlite_decode_ms(storage.handle) }
    var usesWarp: Bool { corners != nil && original.bitsPerPixel == 32 }
    let corners: [CGPoint]?
    let enhanced: CGImage
    let binary: CGImage

    init(url: URL, corners: [CGPoint]? = nil, settings: ScanSettings = .init()) throws {
        guard url.isFileURL, (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
        else { throw ScanError.unreadable }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let handle = try url.withUnsafeFileSystemRepresentation { path -> OpaquePointer? in
            if let corners {
                guard corners.count == 4 else { throw ScanError.correction }
                var q = Self.quad(corners)
                return scanlite_open_config(path, &q, settings.native, nil, 0)
            }
            return scanlite_open_config(path, nil, settings.native, nil, 0)
        }
        guard let handle else { throw ScanError.unreadable }
        try self.init(url: url, handle: handle, corners: corners, settings: settings)
    }

    private init(url: URL, handle: OpaquePointer, corners: [CGPoint]?, settings: ScanSettings = .init()) throws {
        let owner = Storage(handle)
        storage = owner
        source = url
        self.corners = corners
        self.settings = settings
        let raw = scanlite_original(handle)
        original = try owner.image(raw.pixels, raw.width, raw.height, raw.width * raw.channels,
                                   color: raw.channels == 4)
        let a = scanlite_enhanced(handle), b = scanlite_binary(handle)
        let input = scanlite_aligned(handle)
        aligned = try owner.image(input.pixels, input.width, input.height, input.stride)
        enhanced = try owner.image(a.pixels, a.width, a.height, a.stride)
        binary = try owner.image(b.pixels, b.width, b.height, b.stride)
    }

    var extent: CGSize { CGSize(width: original.width - 1, height: original.height - 1) }
    var fullPage: [CGPoint] {
        [.zero, CGPoint(x: extent.width, y: 0), CGPoint(x: extent.width, y: extent.height),
         CGPoint(x: 0, y: extent.height)]
    }

    func detect() -> [CGPoint]? {
        var q = scanlite_quad()
        guard scanlite_detect(storage.handle, &q) != 0 else { return nil }
        return [q.tl, q.tr, q.br, q.bl].map { CGPoint(x: $0.x, y: $0.y) }
    }

    private static func quad(_ points: [CGPoint]) -> scanlite_quad {
        let p = points.map { scanlite_point(x: $0.x, y: $0.y) }
        return scanlite_quad(tl: p[0], tr: p[1], br: p[2], bl: p[3])
    }

    func valid(_ points: [CGPoint]) -> Bool {
        points.count == 4 && scanlite_valid(storage.handle, Self.quad(points)) != 0
    }

    func corrected(_ points: [CGPoint]?) throws -> ScanPage {
        let result: OpaquePointer?
        if let points, points != fullPage {
            guard valid(points) else { throw ScanError.correction }
            var q = Self.quad(points)
            result = scanlite_correct(storage.handle, &q)
        } else {
            result = scanlite_correct(storage.handle, nil)
        }
        guard let result else { throw ScanError.correction }
        return try ScanPage(url: source, handle: result, corners: points == fullPage ? nil : points,
                            settings: settings)
    }

    func adjusted(_ settings: ScanSettings) throws -> ScanPage {
        guard let result = scanlite_adjust(storage.handle, settings.native) else { throw ScanError.render }
        return try ScanPage(url: source, handle: result, corners: corners, settings: settings)
    }

    func measure() throws -> [Measurement] {
        var variants = [("积分图 C++", SCAN_INTEGRAL), ("滚动 C++", SCAN_ROLLING),
                        ("+ 列更新", SCAN_COLUMNS), ("+ 局部阈值", SCAN_PAIRS)]
        if usesWarp { variants.append(("+ 透视采样", SCAN_NEON)) }
        return try variants.map { name, variant in
            try Task.checkCancellation()
            var stats = scanlite_stats()
            let code = scanlite_measure(storage.handle, variant, &stats)
            guard code != 0 else { throw ScanError.render }
            return Measurement(id: name, stats: code == 1 ? stats : nil)
        }
    }

    func image(_ mode: ScanMode) -> CGImage { mode == .binary ? binary : enhanced }

    static func protect(source: URL, target url: URL) throws {
        let original = source.resolvingSymlinksInPath().standardizedFileURL
        let target = url.resolvingSymlinksInPath().standardizedFileURL
        if original == target { throw ScanError.original }
        if FileManager.default.fileExists(atPath: target.path) {
            let key: Set<URLResourceKey> = [.fileResourceIdentifierKey]
            if let a = try? original.resourceValues(forKeys: key).fileResourceIdentifier,
               let b = try? target.resourceValues(forKeys: key).fileResourceIdentifier,
               a.isEqual(b) { throw ScanError.original }
        }
    }

    @discardableResult
    func export(_ mode: ScanMode, to url: URL) throws -> Double {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        try Self.protect(source: source, target: url)
        let start = ProcessInfo.processInfo.systemUptime
        let buffer = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(buffer, UTType.png.identifier as CFString, 1, nil)
        else { throw ScanError.encode }
        CGImageDestinationAddImage(destination, image(mode), nil)
        guard CGImageDestinationFinalize(destination) else { throw ScanError.encode }
        let encodeMS = (ProcessInfo.processInfo.systemUptime - start) * 1000
        try (buffer as Data).write(to: url, options: .atomic)
        return encodeMS
    }
}
