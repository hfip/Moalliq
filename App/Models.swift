import Foundation

struct SubtitleCue: Identifiable, Equatable {
    let id: Int
    let start: Double
    let end: Double
    let text: String
    var translatedText: String?

    var duration: Double { max(end - start, 0.1) }
}

enum SubtitleLanguage: String, CaseIterable, Identifiable {
    case english
    case arabic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .english: return "إنجليزي — يُترجم"
        case .arabic: return "عربي — يُنطق مباشرة"
        }
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds.rounded())
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    if h > 0 {
        return String(format: "%d:%02d:%02d", h, m, s)
    }
    return String(format: "%d:%02d", m, s)
}

let demoSRT = """
1
00:00:01,000 --> 00:00:03,500
Welcome to Sawtna, your Arabic voice for movies.

2
00:00:04,000 --> 00:00:06,500
Pick any film you love and add its subtitle file.

3
00:00:07,000 --> 00:00:09,500
I will translate every line and read it in Arabic.

4
00:00:10,000 --> 00:00:12,500
The original sound stays low in the background.

5
00:00:13,000 --> 00:00:15,500
You can change my speed and pitch in the settings.

6
00:00:16,000 --> 00:00:18,500
Pause the movie and I will pause with it.

7
00:00:19,000 --> 00:00:22,000
Now choose a video and enjoy the show.
"""
