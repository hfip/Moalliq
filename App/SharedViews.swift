import SwiftUI

extension ContentView {
    func stateChip(title: String, state: StreamState, name: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            Text(name.isEmpty ? state.title : "\(state.title) — \(name)")
                .font(.footnote)
                .foregroundStyle(stateColor(state))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    func stateColor(_ state: StreamState) -> Color {
        switch state {
        case .idle: return .secondary
        case .loading: return .orange
        case .ready: return .green
        case .failed: return .red
        }
    }

    func matchStatusText(_ match: MatchEvent) -> String {
        let now = Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        formatter.locale = Locale(identifier: "ar")
        if match.isLive(now: now) {
            return "جارية الآن · بدأت \(formatter.string(from: match.start))"
        }
        if match.start > now {
            let minutes = Int(match.start.timeIntervalSince(now) / 60)
            if minutes < 60 {
                return "تبدأ بعد \(max(minutes, 1)) دقيقة · \(formatter.string(from: match.start))"
            }
            return "تبدأ \(formatter.string(from: match.start)) · بعد \(minutes / 60) ساعة و\(minutes % 60) دقيقة"
        }
        return "انتهت · \(formatter.string(from: match.start))"
    }

    var selectionSummary: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: engine.selectedVideoRef == nil ? "tv" : "checkmark.circle.fill")
                    .foregroundStyle(engine.selectedVideoRef == nil ? Color.secondary : Color.green)
                Text("الصورة: \(engine.selectedVideoRef?.channelName ?? (engine.videoName.isEmpty ? "لم تُختر بعد" : engine.videoName)) — من \(engine.selectionSourceName(kind: .video))")
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            HStack(spacing: 6) {
                Image(systemName: engine.selectedAudioRef == nil ? "speaker.wave.2" : "checkmark.circle.fill")
                    .foregroundStyle(engine.selectedAudioRef == nil ? Color.secondary : Color.green)
                Text(engine.useInternalAudio
                     ? "الصوت: مسار داخلي في قناة الفيديو (اتصال واحد)"
                     : "الصوت: \(engine.selectedAudioRef?.channelName ?? (engine.audioName.isEmpty ? "لم تُختر بعد" : engine.audioName)) — من \(engine.selectionSourceName(kind: .audio))")
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            if engine.selectionsFromDifferentSources {
                Text("اشتراكان مختلفان: اتصال واحد في كل اشتراك، بلا تحذير.")
                    .font(.caption.bold())
                    .foregroundStyle(.green)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

}
