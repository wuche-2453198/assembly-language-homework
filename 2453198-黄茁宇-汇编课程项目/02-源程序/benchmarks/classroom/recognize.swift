// Offline OCR for the quality experiment only. Read one PNG path per line.
// The same request settings are used for every variant, including empty pages.
import Foundation
import Vision
import ImageIO

@main
struct Recognize {
    static func main() throws {
        let request = VNRecognizeTextRequest()
        request.revision = VNRecognizeTextRequestRevision3
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.automaticallyDetectsLanguage = false
        request.minimumTextHeight = 0
        let supported = try request.supportedRecognitionLanguages()
        let language = CommandLine.arguments[1]
        guard supported.contains(language) else {
            FileHandle.standardError.write(Data("Unsupported language \(language): \(supported)\n".utf8))
            exit(1)
        }
        request.recognitionLanguages = [language]
        while let path = readLine() {
            try autoreleasepool {
                let url = URL(fileURLWithPath: path)
                try VNImageRequestHandler(url: url, options: [:]).perform([request])
                // Keep Vision's native reading order. No vocabulary or reference-based correction.
                let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                var json = try JSONEncoder().encode(lines.joined(separator: "\n"))
                json.append(10)
                FileHandle.standardOutput.write(json)
            }
        }
    }
}
