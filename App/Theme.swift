import SwiftUI

/// هوية «معلّق» البصرية: داكنة، بألوان الأيقونة (برتقالي/وردي/بنفسجي)
/// باعتدال، وبطاقات وشارات وحالات فارغة موحّدة عبر التبويبات الخمسة.
enum MoalliqTheme {
    static let orange = Color(red: 1.0, green: 0.54, blue: 0.24)
    static let pink = Color(red: 0.96, green: 0.25, blue: 0.50)
    static let purple = Color(red: 0.49, green: 0.23, blue: 0.93)
    static let backgroundTop = Color(red: 0.07, green: 0.06, blue: 0.14)
    static let backgroundBottom = Color.black
    static let cardFill = Color.white.opacity(0.055)
    static let cardBorder = Color.white.opacity(0.09)

    static var accentGradient: LinearGradient {
        LinearGradient(colors: [orange, pink, purple],
                       startPoint: .leading, endPoint: .trailing)
    }

    static var pageBackground: LinearGradient {
        LinearGradient(colors: [backgroundTop, backgroundBottom],
                       startPoint: .top, endPoint: .bottom)
    }
}

extension View {
    /// بطاقة موحّدة: حشوة، تعبئة خفيفة، حد رفيع، زوايا ناعمة.
    func cardStyle() -> some View {
        self
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MoalliqTheme.cardFill, in: RoundedRectangle(cornerRadius: 18))
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(MoalliqTheme.cardBorder, lineWidth: 1)
            )
    }
}

/// شارة حالة صغيرة: مباشر، اتصال واحد، مختارة للصورة/الصوت…
struct StatusBadge: View {
    let title: String
    let systemImage: String
    var color: Color = MoalliqTheme.pink

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.caption2.bold())
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.14), in: Capsule())
    }
}

/// حالة فارغة مصممة: أيقونة كبيرة، عنوان، شرح، وزر إجراء اختياري.
struct EmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 44))
                .foregroundStyle(MoalliqTheme.accentGradient)
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }
}
