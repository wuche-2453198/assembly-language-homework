import Foundation

@main
struct TestApp {
    static func main() throws {
        let file = FileManager.default
        let folder = file.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try file.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? file.removeItem(at: folder) }

        var small = [CChar](repeating: 55, count: 2)
        let missing = scanlite_open(nil, &small, 2)
        precondition(missing == nil && small[1] == 0)
        precondition(scanlite_binary(nil).pixels == nil && scanlite_enhanced(nil).pixels == nil)
        scanlite_close(nil)

        let fixture = URL(fileURLWithPath: CommandLine.arguments[1])
        let source = folder.appendingPathComponent("测试 页面." + fixture.pathExtension)
        try file.copyItem(at: fixture, to: source)
        let original = try Data(contentsOf: source)
        let result = try ScanPage(url: source)
        let w = result.original.width, h = result.original.height
        let crop = [CGPoint(x: 2, y: 3), CGPoint(x: w-3, y: 3),
                    CGPoint(x: w-3, y: h-4), CGPoint(x: 2, y: h-4)]
        precondition(result.valid(crop) && !result.valid(Array(crop.reversed())))
        let once = try result.corrected(crop)
        let twice = try once.corrected(crop)
        let reset = try twice.corrected(nil)
        precondition(twice.binary.width == w-4 && twice.enhanced.height == h-6)
        precondition(reset.corners == nil && reset.binary.width == w)
        func png(_ page: ScanPage) throws -> Data {
            let path = folder.appendingPathComponent("corrected.png")
            try page.export(.binary, to: path)
            return try Data(contentsOf: path)
        }
        let stable = try png(once) == png(twice)
        let restored = try png(reset) == png(result)
        precondition(stable && restored)
        let settings = ScanSettings(background: 51, window: 25, strength: 35)
        let changed = try result.adjusted(settings)
        let changedCrop = try changed.corrected(crop)
        let alternate = try once.adjusted(settings)
        let same = try png(changedCrop) == png(alternate)
        let defaults = try png(changed.adjusted(.init())) == png(result)
        precondition(same && defaults && changedCrop.settings == settings)
        precondition(changedCrop.aligned.width == changedCrop.binary.width)
        for test in [result, changedCrop] {
            let rows = try test.measure()
            precondition(rows.count == (test.usesWarp ? 5 : 4))
            for row in rows {
                guard let t = row.stats else {
                    precondition(row.id == "积分图 C++")
                    continue
                }
                precondition(t.workspace_bytes > 0 && t.total_ms >= t.geometry_ms)
                precondition(t.gray_diff == 0 && t.enhanced_diff == 0 && t.binary_diff == 0)
            }
        }
        do {
            _ = try result.adjusted(ScanSettings(window: 8))
            fatalError("invalid setting accepted")
        } catch ScanError.render {}
        if let detected = result.detect() {
            let automatic = try result.corrected(detected)
            print("detected", automatic.binary.width, automatic.binary.height)
        }
        let reference = folder.appendingPathComponent("reference")
        let cli = Process()
        cli.executableURL = URL(fileURLWithPath: CommandLine.arguments[2])
        cli.arguments = [source.path, reference.path, "--backend", "rolling", "--format", "png"]
        try cli.run()
        cli.waitUntilExit()
        precondition(cli.terminationStatus == 0)
        for mode in ScanMode.allCases {
            let output = folder.appendingPathComponent(mode.rawValue + ".png")
            try result.export(mode, to: output)
            let name = mode == .binary ? "binary.png" : "enhanced.png"
            let expected = try Data(contentsOf: reference.appendingPathComponent(name))
            let actual = try Data(contentsOf: output)
            precondition(actual == expected, "PNG differs from CLI: \(name)")
            let reopened = try ScanPage(url: output)
            precondition(reopened.enhanced.width == result.enhanced.width &&
                         reopened.binary.height == result.binary.height)
        }
        let link = folder.appendingPathComponent("alias.png")
        try file.createSymbolicLink(at: link, withDestinationURL: source)
        for url in [source, link] {
            do {
                try result.export(.binary, to: url)
                fatalError("source overwrite accepted")
            } catch ScanError.original {}
        }
        let after = try Data(contentsOf: source)
        precondition(original == after)

        let bad = folder.appendingPathComponent("broken.pgm")
        try Data("P5\n2 2\n255\nx".utf8).write(to: bad)
        do {
            _ = try ScanPage(url: bad)
            fatalError("truncated file accepted")
        } catch ScanError.unreadable {}
        do {
            try result.export(.enhanced, to: folder.appendingPathComponent("missing/page.png"))
            fatalError("missing directory accepted")
        } catch {}
    }
}
