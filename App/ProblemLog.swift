import Darwin
import Foundation
import UIKit

/// حدث واحد في سجل المشاكل المحلي: وقت وفئة ورسالة منقّحة فقط.
/// لا كلمات مرور ولا توكنات ولا روابط كاملة ولا بيانات اعتماد أبداً.
struct ProblemLogEntry: Identifiable, Codable, Equatable {
    var id: UUID
    var date: Date
    var category: String
    var message: String

    var line: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return "[\(formatter.string(from: date))] [\(category)] \(message)"
    }
}

/// سجل مشاكل محلي محدود الحجم ينسخه المستخدم ويرسله عند أي خطأ.
/// الكتابة مجمعة ومؤجلة، والحد الأقصى 300 حدث، فلا يبطئ التطبيق.
/// كل رسالة تمر بتنقيح صارم قبل حفظها: الروابط تصبح مضيفاً فقط،
/// ومعاملات التوكن وكلمة المرور واسم المستخدم تُحذف قيمها.
final class ProblemLog: ObservableObject, @unchecked Sendable {
    static let shared = ProblemLog()

    @Published private(set) var entries: [ProblemLogEntry] = []

    private let maxEntries = 300
    private let lock = NSLock()
    private var saveWorkItem: DispatchWorkItem?

    private var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Moalliq", isDirectory: true)
            .appendingPathComponent("problem-log.json")
    }

    private init() {
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([ProblemLogEntry].self, from: data) {
            entries = Array(decoded.suffix(maxEntries))
        }
    }

    /// تسجيل حدث من أي خيط؛ التحديث والحفظ على الخيط الرئيسي مؤجلاً.
    func log(_ category: String, _ message: String) {
        let entry = ProblemLogEntry(
            id: UUID(), date: Date(),
            category: Self.sanitize(category),
            message: Self.sanitize(message))
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.entries.append(entry)
            if self.entries.count > self.maxEntries {
                self.entries.removeFirst(self.entries.count - self.maxEntries)
            }
            self.scheduleSave()
        }
    }

    func clear() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.entries = []
            self.scheduleSave()
        }
    }

    private func scheduleSave() {
        lock.lock()
        saveWorkItem?.cancel()
        let snapshot = entries
        let url = fileURL
        let work = DispatchWorkItem {
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true)
                let data = try JSONEncoder().encode(snapshot)
                try data.write(to: url, options: [.atomic])
            } catch {
                // فشل حفظ السجل لا يعطّل التطبيق أبداً.
            }
        }
        saveWorkItem = work
        lock.unlock()
        DispatchQueue.global(qos: .utility).asyncAfter(
            deadline: .now() + 0.8, execute: work)
    }

    /// نص منظم جاهز للنسخ والإرسال: إصدار التطبيق ونظام iOS وطراز
    /// الجهاز دون أي معرفات شخصية، ثم الأحداث من الأقدم للأحدث.
    func copyText() -> String {
        let version = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        var systemInfo = utsname()
        uname(&systemInfo)
        let machine = withUnsafePointer(to: &systemInfo.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                String(cString: $0)
            }
        }
        var lines = [
            "سجل مشاكل معلّق Moalliq",
            "إصدار التطبيق: \(version) (\(build))",
            "نظام iOS: \(UIDevice.current.systemVersion)",
            "طراز الجهاز: \(machine)",
            "عدد الأحداث: \(entries.count)",
            "---"
        ]
        lines.append(contentsOf: entries.map { $0.line })
        return lines.joined(separator: "\n")
    }

    /// المضيف فقط من رابط، دون مسار أو استعلام أو بيانات اعتماد.
    static func hostOnly(_ url: URL?) -> String {
        guard let url else { return "بدون رابط" }
        if url.isFileURL { return "ملف محلي" }
        return url.host ?? "مضيف غير معروف"
    }

    static func hostOnly(_ urlString: String) -> String {
        hostOnly(URL(string: urlString))
    }

    /// رمز خطأ آمن للسجل: النطاق والرمز فقط، لا وصف قد يحمل رابطاً.
    static func errorCode(_ error: Error?) -> String {
        guard let error else { return "بدون رمز خطأ" }
        let nsError = error as NSError
        return "\(nsError.domain) \(nsError.code)"
    }

    /// تنقيح صارم لأي رسالة قبل حفظها في السجل.
    static func sanitize(_ raw: String) -> String {
        var text = raw
        // روابط كاملة تصبح مضيفاً فقط.
        let urlPattern = #"(?i)\b(?:https?|file)://[^\s\"'<>]+"#
        if let regex = try? NSRegularExpression(pattern: urlPattern) {
            let range = NSRange(text.startIndex..., in: text)
            var replacements: [(NSRange, String)] = []
            regex.enumerateMatches(in: text, range: range) { match, _, _ in
                guard let match, let matchRange = Range(match.range, in: text) else { return }
                let host = hostOnly(String(text[matchRange]))
                replacements.append((match.range, "[رابط: \(host)]"))
            }
            for (matchRange, replacement) in replacements.reversed() {
                if let range = Range(matchRange, in: text) {
                    text.replaceSubrange(range, with: replacement)
                }
            }
        }
        // قيم معاملات حساسة تُحذف أينما ظهرت.
        let secretPattern = #"(?i)\b(token|password|passwd|pwd|username|user|auth|api[_-]?key|secret)\s*=\s*[^\s&\"']+"#
        if let regex = try? NSRegularExpression(pattern: secretPattern) {
            text = regex.stringByReplacingMatches(
                in: text, range: NSRange(text.startIndex..., in: text),
                withTemplate: "$1=[محذوف]")
        }
        // أي سلسلة طويلة بلا مسافات قد تكون سراً؛ قصّها.
        let longPattern = #"[A-Za-z0-9_\-]{32,}"#
        if let regex = try? NSRegularExpression(pattern: longPattern) {
            text = regex.stringByReplacingMatches(
                in: text, range: NSRange(text.startIndex..., in: text),
                withTemplate: "[قيمة طويلة محذوفة]")
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "حدث بلا تفاصيل" : String(trimmed.prefix(500))
    }
}
