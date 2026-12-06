import SwiftUI

// MARK: - Editorial Section Header
public struct SectionHeader: View {
    public let title: String
    public var eyebrow: String?
    public var trailingTitle: String?
    public var trailingAction: (() -> Void)?

    public init(
        _ title: String,
        eyebrow: String? = nil,
        trailingTitle: String? = nil,
        trailingAction: (() -> Void)? = nil
    ) {
        self.title = title
        self.eyebrow = eyebrow
        self.trailingTitle = trailingTitle
        self.trailingAction = trailingAction
    }

    public var body: some View {
        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                if let eyebrow {
                    Text(eyebrow.uppercased())
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                }
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)
            }
            Spacer()
            if let trailingTitle, let trailingAction {
                Button {
                    Haptics.selection()
                    trailingAction()
                } label: {
                    HStack(spacing: 3) {
                        Text(trailingTitle)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                }
            }
        }
    }
}

// MARK: - Refined Status Pill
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
                    .font(.system(size: 10, weight: .bold))
            }
            Text(text)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .foregroundStyle(tint)
        .background(tint.opacity(0.12), in: Capsule())
        .overlay(Capsule().strokeBorder(tint.opacity(0.18), lineWidth: 0.75))
    }
}

// MARK: - Animated Circular Ring Gauge (Apple Health inspired)
public struct RingGaugeView<CenterContent: View>: View {
    public let progress: Double
    public let tint: Color
    public var lineWidth: CGFloat = 9
    public var size: CGFloat = 84
    @ViewBuilder public let center: () -> CenterContent

    @State private var animatedProgress: Double = 0

    public init(
        progress: Double,
        tint: Color,
        lineWidth: CGFloat = 9,
        size: CGFloat = 84,
        @ViewBuilder center: @escaping () -> CenterContent
    ) {
        self.progress = min(max(progress, 0), 1)
        self.tint = tint
        self.lineWidth = lineWidth
        self.size = size
        self.center = center
    }

    public var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.14), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: animatedProgress)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [tint.opacity(0.75), tint]),
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(360 * max(animatedProgress, 0.05))
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            center()
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.8)) {
                animatedProgress = progress
            }
        }
        .onChange(of: progress) { _, newValue in
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
                animatedProgress = min(max(newValue, 0), 1)
            }
        }
    }
}

// MARK: - Subtle Pulsing Live Dot
public struct PulsingDotView: View {
    public let color: Color
    @State private var pulse = false

    public init(color: Color = .green) {
        self.color = color
    }

    public var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.32))
                .frame(width: 14, height: 14)
                .scaleEffect(pulse ? 1.45 : 0.75)
                .opacity(pulse ? 0.0 : 0.85)
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
    }
}

// MARK: - Crisp Numeric Grade Badge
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
        let dim: CGFloat = compact ? 34 : 44

        Text(text)
            .font(.system(size: compact ? 15 : 18, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(color)
            .frame(minWidth: dim, minHeight: dim)
            .padding(.horizontal, text.count > 2 ? 7 : 0)
            .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: compact ? 10 : 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: compact ? 10 : 13, style: .continuous)
                    .strokeBorder(color.opacity(0.22), lineWidth: 1)
            )
    }
}

// MARK: - Subject Average vs Class Average Comparison Bar
public struct ComparisonProgressBar: View {
    public let studentAverage: Double
    public let classAverage: Double?
    public let tint: Color

    public init(studentAverage: Double, classAverage: Double?, tint: Color) {
        self.studentAverage = studentAverage
        self.classAverage = classAverage
        self.tint = tint
    }

    public var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let studentFraction = min(max((studentAverage - 1.0) / 4.0, 0.04), 1.0)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 6)

                Capsule()
                    .fill(tint)
                    .frame(width: width * studentFraction, height: 6)

                if let classAvg = classAverage {
                    let classFraction = min(max((classAvg - 1.0) / 4.0, 0.04), 0.98)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color.primary.opacity(0.55))
                        .frame(width: 2.5, height: 12)
                        .offset(x: max(0, width * classFraction - 1.25))
                }
            }
            .frame(height: 12)
        }
        .frame(height: 12)
    }
}

// MARK: - Avatar Initials Monogram
public struct AvatarMonogramView: View {
    public let name: String
    public var size: CGFloat = 46

    public init(name: String, size: CGFloat = 46) {
        self.name = name
        self.size = size
    }

    private var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first.map(String.init) }.joined()
        return letters.isEmpty ? "K" : letters.uppercased()
    }

    public var body: some View {
        let tint = AppTheme.subjectAccent(for: name)
        Text(initials)
            .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.14), in: Circle())
            .overlay(Circle().strokeBorder(tint.opacity(0.24), lineWidth: 1))
    }
}

// MARK: - Animated Pill Switcher (matchedGeometryEffect)
public struct AnimatedPillPicker<Option: Hashable & Identifiable>: View {
    public let options: [Option]
    @Binding public var selection: Option
    public let titleProvider: (Option) -> String
    public var badgeProvider: ((Option) -> Int?)?

    @Namespace private var pillNamespace

    public init(
        options: [Option],
        selection: Binding<Option>,
        titleProvider: @escaping (Option) -> String,
        badgeProvider: ((Option) -> Int?)? = nil
    ) {
        self.options = options
        self._selection = selection
        self.titleProvider = titleProvider
        self.badgeProvider = badgeProvider
    }

    public var body: some View {
        HStack(spacing: 4) {
            ForEach(options) { option in
                let isSelected = option == selection
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        selection = option
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(titleProvider(option))
                            .font(.subheadline.weight(isSelected ? .semibold : .medium))
                            .lineLimit(1)
                        if let badge = badgeProvider?(option), badge > 0 {
                            Text("\(badge)")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    isSelected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.08),
                                    in: Capsule()
                                )
                                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                        }
                    }
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8.5)
                    .padding(.horizontal, 8)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(Color(.secondarySystemGroupedBackground))
                                .shadow(color: Color.black.opacity(0.07), radius: 6, x: 0, y: 2)
                                .matchedGeometryEffect(id: "ACTIVE_PILL", in: pillNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Shimmering Loading Skeleton
public struct SkeletonCardView: View {
    public var height: CGFloat = 86
    @State private var shimmer = false

    public init(height: CGFloat = 86) {
        self.height = height
    }

    public var body: some View {
        RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous)
            .fill(Color(.secondarySystemGroupedBackground))
            .frame(height: height)
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous)
                    .fill(Color.primary.opacity(shimmer ? 0.06 : 0.02))
            )
            .onAppear {
                withAnimation(.easeInOut(duration: 0.95).repeatForever(autoreverses: true)) {
                    shimmer = true
                }
            }
    }
}

// MARK: - Empty State & Error Banner
public struct EmptyStateCard: View {
    public let icon: String
    public let message: String

    public init(icon: String, message: String) {
        self.icon = icon
        self.message = message
    }

    public var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 52, height: 52)
                .background(Color.primary.opacity(0.05), in: Circle())
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 20)
        .surfaceCard(padding: 0)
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
                .font(.body)
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onRetry {
                Button {
                    Haptics.impact(.light)
                    onRetry()
                } label: {
                    Text(l10n.t("common.retry"))
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.orange.opacity(0.18), in: Capsule())
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(14)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.24), lineWidth: 1)
        )
    }
}
