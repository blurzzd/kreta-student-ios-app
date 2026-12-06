import SwiftUI

/// Subtle, Apple-native visual design tokens inspired by iOS Calendar, Reminders, and Health.
public enum AppTheme {
    public static let cardCornerRadius: CGFloat = 16
    public static let pillCornerRadius: CGFloat = 10
    public static let sectionSpacing: CGFloat = 20
    public static let contentPadding: CGFloat = 16

    public static func gradeColor(for value: Double?) -> Color {
        guard let value = value else { return .secondary }
        switch value {
        case 4.5...: return Color(.systemGreen)
        case 3.5..<4.5: return Color(.systemBlue)
        case 2.5..<3.5: return Color(.systemOrange)
        default: return Color(.systemRed)
        }
    }

    public static func subjectAccent(for subjectName: String) -> Color {
        let palette: [Color] = [
            Color(.systemBlue),
            Color(.systemIndigo),
            Color(.systemTeal),
            Color(.systemMint),
            Color(.systemPurple),
            Color(.systemOrange),
            Color(.systemPink),
            Color(.systemCyan)
        ]
        let hash = abs(subjectName.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) })
        return palette[hash % palette.count]
    }
}

public enum AppearancePreference: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
