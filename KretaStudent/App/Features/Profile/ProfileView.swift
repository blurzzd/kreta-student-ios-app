import SwiftUI

public struct ProfileView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    @State private var profile: StudentProfile?
    @State private var isLoading = false

    public init() {}

    public var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                CacheSyncBannerView()

                if let profile {
                    // Identity Hero Card
                    VStack(spacing: 12) {
                        AvatarMonogramView(name: profile.displayName, size: 70)
                        VStack(spacing: 4) {
                            Text(profile.displayName)
                                .font(.title2.weight(.bold))
                            Text(profile.institutionName)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        HStack(spacing: 8) {
                            StatusPill(
                                profile.isDemoMode ? l10n.t("common.demoBadge") : l10n.t("common.liveBadge"),
                                tint: profile.isDemoMode ? .indigo : .green,
                                icon: profile.isDemoMode ? "sparkles" : "checkmark.shield.fill"
                            )
                            if let remaining = profile.sessionRemainingSeconds {
                                StatusPill(l10n.t("profile.sessionRemaining", remaining / 60), tint: .secondary, icon: "clock")
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .surfaceCard(padding: 20)

                    // Institution Details Card
                    VStack(alignment: .leading, spacing: 14) {
                        Text(l10n.t("profile.institution").uppercased())
                            .font(.caption2.weight(.bold))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)

                        detailRow(icon: "number", label: l10n.t("profile.instituteCode"), value: profile.instituteCode)
                        if let city = profile.city, !city.isEmpty {
                            Divider()
                            detailRow(icon: "mappin.and.ellipse", label: l10n.t("profile.city"), value: city)
                        }
                        if let email = profile.email, !email.isEmpty {
                            Divider()
                            detailRow(icon: "envelope", label: l10n.t("profile.email"), value: email)
                        }
                        if let phone = profile.phone, !phone.isEmpty {
                            Divider()
                            detailRow(icon: "phone", label: l10n.t("profile.phone"), value: phone)
                        }
                    }
                    .surfaceCard(padding: 16)
                } else if isLoading {
                    SkeletonCardView(height: 170)
                    SkeletonCardView(height: 140)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Label(l10n.t("profile.apiCoverage"), systemImage: "network")
                        .font(.subheadline.weight(.semibold))
                    Text(l10n.t("profile.apiCoverageDesc"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceCard(padding: 16)
            }
            .padding(AppTheme.contentPadding)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(l10n.t("profile.title"))
        .task(id: appState.refreshGeneration) {
            if let cached = await appState.dataProvider.cachedProfile() {
                profile = cached
            } else {
                isLoading = true
            }
            if let fresh = try? await appState.dataProvider.loadProfile() {
                profile = fresh
            }
            isLoading = false
        }
    }

    private func detailRow(icon: String, label: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.trailing)
        }
    }
}
