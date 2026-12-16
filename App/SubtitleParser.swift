import Foundation

enum SubtitleParser {

    static func decode(_ data: Data) -> String? {
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        // Older Arabic subtitle files are often Windows-1256.
        let cp1256 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.windowsArabic.rawValue)))
        return String(data: data, encoding: cp1256)
    }

    static func parse(_ raw: String) -> [SubtitleCue] {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{FEFF}", with: "")

        let timingPattern = "(\\d+):(\\d+):(\\d+)[,.](\\d+)\\s*-->\\s*(\\d+):(\\d+):(\\d+)[,.](\\d+)"
        guard let timingRegex = try? NSRegularExpression(pattern: timingPattern) else {
            return []
        }

        var cues: [SubtitleCue] = []
        let blocks = normalized.components(separatedBy: "\n\n")

        for block in blocks {
            let lines = block
                .components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            guard !lines.isEmpty else { continue }

            var timingLineIndex: Int?
            var start: Double = 0
            var end: Double = 0

            for (index, line) in lines.enumerated() {
                let range = NSRange(line.startIndex..., in: line)
                if let match = timingRegex.firstMatch(in: line, range: range),
                   match.numberOfRanges == 9 {
                    func value(_ group: Int) -> Double {
                        guard let r = Range(match.range(at: group), in: line) else { return 0 }
                        return Double(line[r]) ?? 0
                    }
                    start = value(1) * 3600 + value(2) * 60 + value(3) + value(4) / 1000
                    end = value(5) * 3600 + value(6) * 60 + value(7) + value(8) / 1000
                    timingLineIndex = index
                    break
                }
            }

            guard let timingIndex = timingLineIndex, end > start else { continue }

            let textLines = Array(lines[(timingIndex + 1)...])
            let joined = textLines.joined(separator: " ")
            let cleaned = stripTags(joined)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { continue }

            cues.append(SubtitleCue(
                id: cues.count,
                start: start,
                end: end,
                text: cleaned,
                translatedText: nil
            ))
        }

        return cues.sorted { $0.start < $1.start }
            .enumerated()
            .map { index, cue in
                SubtitleCue(id: index, start: cue.start, end: cue.end,
                            text: cue.text, translatedText: cue.translatedText)
            }
    }

    private static func stripTags(_ text: String) -> String {
        var result = text
        if let htmlRegex = try? NSRegularExpression(pattern: "<[^>]+>") {
            result = htmlRegex.stringByReplacingMatches(
                in: result,
                range: NSRange(result.startIndex..., in: result),
                withTemplate: ""
            )
        }
        if let assRegex = try? NSRegularExpression(pattern: "\\{\\\\[^}]+\\}") {
            result = assRegex.stringByReplacingMatches(
                in: result,
                range: NSRange(result.startIndex..., in: result),
                withTemplate: ""
            )
        }
        return result.replacingOccurrences(of: "  ", with: " ")
    }
}
