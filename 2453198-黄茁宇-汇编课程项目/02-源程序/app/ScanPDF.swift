import Foundation
import CoreGraphics
import zlib

// Image-only PDF 1.4. Write each gray image immediately, retaining only object offsets.
// Using one CGPDFContext for the entire job kept the CGImage providers alive across pages.
final class ScanPDF {
    private let file: FileHandle
    private var offsets: [UInt64] = []
    private let pageCount: Int

    init(url: URL, pages: Int) throws {
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw BatchError.pdf }
        file = try FileHandle(forWritingTo: url)
        pageCount = pages
        try write("%PDF-1.4\n%âãÏÓ\n")
        try object("<< /Type /Catalog /Pages 2 0 R >>")
        let kids = (0..<pages).map { "\(3 + $0 * 3) 0 R" }.joined(separator: " ")
        try object("<< /Type /Pages /Count \(pages) /Kids [\(kids)] >>")
    }

    private func write(_ text: String) throws {
        try file.write(contentsOf: Data(text.utf8))
    }

    private func startObject() throws {
        let offset = try file.offset()
        // Classic cross-reference entries have a ten-digit byte offset.
        guard offset < 10_000_000_000 else { throw BatchError.pdf }
        offsets.append(offset)
        try write("\(offsets.count) 0 obj\n")
    }

    private func object(_ body: String) throws {
        try startObject()
        try write("\(body)\nendobj\n")
    }

    func append(_ image: CGImage) throws {
        let w = image.width, h = image.height
        guard image.bitsPerPixel == 8, image.bytesPerRow == w,
              let bytes = image.dataProvider?.data, CFDataGetLength(bytes) == w * h else {
            throw BatchError.pdf
        }
        var size = compressBound(uLong(w * h))
        var compressed = Data(count: Int(size))
        let result = compressed.withUnsafeMutableBytes { buffer in
            compress2(buffer.bindMemory(to: Bytef.self).baseAddress, &size,
                      CFDataGetBytePtr(bytes), uLong(w * h), Z_BEST_SPEED)
        }
        guard result == Z_OK else { throw BatchError.pdf }
        try Task.checkCancellation()

        // Full resolution at 300 ppi. Use the same rectangle for the page and drawing.
        let width = String(format: "%.2f", Double(w) * 72 / 300)
        let height = String(format: "%.2f", Double(h) * 72 / 300)
        let id = offsets.count + 1
        try object("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 \(width) \(height)] " +
                   "/Resources << /XObject << /Scan \(id + 2) 0 R >> >> /Contents \(id + 1) 0 R >>")
        let draw = "q \(width) 0 0 \(height) 0 0 cm /Scan Do Q\n"
        try object("<< /Length \(draw.utf8.count) >>\nstream\n\(draw)endstream")
        try startObject()
        try write("<< /Type /XObject /Subtype /Image /Width \(w) /Height \(h) " +
                  "/ColorSpace /DeviceGray /BitsPerComponent 8 /Filter /FlateDecode /Length \(size) >>\nstream\n")
        try file.write(contentsOf: compressed.prefix(Int(size)))
        try write("\nendstream\nendobj\n")
    }

    func finish() throws {
        guard offsets.count == pageCount * 3 + 2 else { throw BatchError.pdf }
        let start = try file.offset()
        let count = offsets.count + 1
        try write("xref\n0 \(count)\n0000000000 65535 f \n")
        for offset in offsets { try write(String(format: "%010llu 00000 n \n", offset)) }
        try write("trailer\n<< /Size \(count) /Root 1 0 R >>\nstartxref\n\(start)\n%%EOF\n")
        try file.synchronize()
        try file.close()
    }
}
