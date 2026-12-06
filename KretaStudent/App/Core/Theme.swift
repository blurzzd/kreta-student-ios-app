import SwiftUI
import UIKit

/// Refined Apple-native design tokens with layered surfaces, hairline borders, and subtle elevation.
public enum AppTheme {
    public static let cardCornerRadius: CGFloat = 20
    public static let innerCornerRadius: CGFloat = 14
    public static let pillCornerRadius: CGFloat = 10
    public static let sectionSpacing: CGFloat = 22
    public static let contentPadding: CGFloat = 18

    public static func gradeColor(for value: Double?) -> Color {
        guard let value = value else { return .secondary }
        switch value {
        case 4.5...: return Color(red: 0.16, green: 0.68, blue: 0.38)
        case 3.5..<4.5: return Color(red: 0.15, green: 0.48, blue: 0.92)
        case 2.5..<3.5: return Color(red: 0.92, green: 0.56, blue: 0.12)
        default: return Color(red: 0.88, green: 0.26, blue: 0.26)
        }
    }

    /// Harmonious editorial subject palette (calm, legible in both Light & Dark mode).
    public static func subjectAccent(for subjectName: String) -> Color {
        let lower = subjectName.lowercased()
        if lower.contains("matemat") { return Color(red: 0.18, green: 0.46, blue: 0.92) }
        if lower.contains("informat") || lower.contains("program") { return Color(red: 0.38, green: 0.34, blue: 0.88) }
        if lower.contains("történ") || lower.contains("histor") { return Color(red: 0.78, green: 0.44, blue: 0.22) }
        if lower.contains("angol") || lower.contains("német") || lower.contains("nyelv") { return Color(red: 0.12, green: 0.62, blue: 0.64) }
        if lower.contains("magyar") || lower.contains("irodal") { return Color(red: 0.82, green: 0.30, blue: 0.44) }
        if lower.contains("fizik") || lower.contains("kémia") { return Color(red: 0.54, green: 0.32, blue: 0.82) }
        if lower.contains("biol") || lower.contains("földrajz") { return Color(red: 0.18, green: 0.64, blue: 0.42) }
        if lower.contains("testnev") { return Color(red: 0.90, green: 0.50, blue: 0.16) }

        let palette: [Color] = [
            Color(red: 0.18, green: 0.46, blue: 0.92),
            Color(red: 0.38, green: 0.34, blue: 0.88),
            Color(red: 0.12, green: 0.62, blue: 0.64),
            Color(red: 0.18, green: 0.64, blue: 0.42),
            Color(red: 0.54, green: 0.32, blue: 0.82),
            Color(red: 0.82, green: 0.30, blue: 0.44),
            Color(red: 0.78, green: 0.44, blue: 0.22)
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

// MARK: - Tactile Haptics
@MainActor
public enum Haptics {
    public static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    public static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    public static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - Editorial Surface Card Modifier
public struct SurfaceCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    public var cornerRadius: CGFloat
    public var padding: CGFloat
    public var tint: Color?

    public func body(content: Content) -> some View {
        let borderOpacity = colorScheme == .dark ? 0.09 : 0.06
        let shadowOpacity = colorScheme == .dark ? 0.22 : 0.045

        content
            .padding(padding)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                    if let tint {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(tint.opacity(colorScheme == .dark ? 0.11 : 0.06))
                    }
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        (tint ?? Color.primary).opacity(tint != nil ? 0.20 : borderOpacity),
                        lineWidth: 1
                    )
            }
            .shadow(color: Color.black.opacity(shadowOpacity), radius: 12, x: 0, y: 4)
    }
}

public extension View {
    func surfaceCard(
        cornerRadius: CGFloat = AppTheme.cardCornerRadius,
        padding: CGFloat = 16,
        tint: Color? = nil
    ) -> some View {
        modifier(SurfaceCardModifier(cornerRadius: cornerRadius, padding: padding, tint: tint))
    }
}

// MARK: - Spring Interactive Card Button Style
public struct SpringCardButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1.0)
            .opacity(configuration.isPressed ? 0.94 : 1.0)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: configuration.isPressed)
    }
}
