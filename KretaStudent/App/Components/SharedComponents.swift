import SwiftUI

public struct SectionHeader: View {
    public let title: String
    public var trailingTitle: String?
    public var trailingAction: (() -> Void)?

    public init(_ title: String, trailingTitle: String? = nil, trailingAction: (() -> Void)? = nil) {
        self.title = title
        self.trailingTitle = trailingTitle
        self.trailingAction = trailingAction
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
            Spacer()
            if let trailingTitle, let trailingAction {
                Button(trailingTitle, action: trailingAction)
                    .font(.subheadline.weight(.medium))
            }
        }
    }
}

public struct StatusPill: View {
    public let text: String
    public let tint: Color
    public var icon: String?

    public init(_ text: String, tint: Color, icon: String? = nil) {
        self.text = text
        self.tint = tint
        self.icon = icon
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.caption2.weight(.semibold))
            }
            Text(text)
                .font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(tint)
        .background(tint.opacity(0.13), in: Capsule())
    }
}

public struct GradeBadge: View {
    public let text: String
    public let numericValue: Double?
    public var compact: Bool = false

    public init(text: String, numericValue: Double?, compact: Bool = false) {
        self.text = text
        self.numericValue = numericValue
        self.compact = compact
    }

    public var body: some View {
        let color = AppTheme.gradeColor(for: numericValue)
        Text(text)
            .font((compact ? Font.subheadline : Font.headline).weight(.bold).monospacedDigit())
            .foregroundStyle(color)
            .frame(minWidth: compact ? 32 : 42, minHeight: compact ? 32 : 42)
            .padding(.horizontal, text.count > 2 ? 6 : 0)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

public struct EmptyStateCard: View {
    public let icon: String
    public let message: String

    public init(icon: String, message: String) {
        self.icon = icon
        self.message = message
    }

    public var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
    }
}

public struct ErrorBannerView: View {
    @EnvironmentObject private var l10n: LocalizationManager
    public let message: String
    public let onRetry: (() -> Void)?

    public init(message: String, onRetry: (() -> Void)?) {
        self.message = message
        self.onRetry = onRetry
    }

    public var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onRetry {
                Button(l10n.t("common.retry"), action: onRetry)
                    .font(.footnote.weight(.semibold))
            }
        }
        .padding(12)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
