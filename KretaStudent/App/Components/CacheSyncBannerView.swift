import SwiftUI

/// Non-intrusive banner communicating persistent cache status:
/// - Active background cache refresh after re-login
/// - Expired KRÉTA session while viewing cached data from last login (with 1-tap Sign In CTA)
/// - Offline mode while viewing cached data
public struct CacheSyncBannerView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    public init() {}

    public var body: some View {
        if appState.session?.isDemo == false {
            if appState.isAutoReauthenticating {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(l10n.t("cache.banner.autoReauthenticating"))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .surfaceCard(cornerRadius: 15, padding: 12, tint: .accentColor)
            } else if appState.isRefreshingCache {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(l10n.t("cache.banner.refreshing"))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .surfaceCard(cornerRadius: 15, padding: 12, tint: .accentColor)
            } else if appState.reauthRequired {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.orange)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.t("cache.banner.expiredTitle"))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(expiredSubtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        Haptics.impact(.light)
                        appState.presentReauthentication()
                    } label: {
                        Text(l10n.t("cache.banner.signInAction"))
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(.white)
                            .background(Color.orange, in: Capsule())
                    }
                    .buttonStyle(SpringCardButtonStyle())
                }
                .surfaceCard(cornerRadius: 16, padding: 13, tint: .orange)
            } else if appState.isOfflineUsingCache {
                HStack(spacing: 10) {
                    Image(systemName: "icloud.slash.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.t("cache.banner.offlineTitle"))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.primary)
                        if let synced = appState.lastCacheSyncDate {
                            Text(
                                l10n.t(
                                    "cache.banner.offlineSubtitleWithDate",
                                    KretaDateParser.shortDateTimeString(from: synced, locale: l10n.locale)
                                )
                            )
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }
                .surfaceCard(cornerRadius: 15, padding: 12)
            }
        }
    }

    private var expiredSubtitle: String {
        if let synced = appState.lastCacheSyncDate {
            return l10n.t(
                "cache.banner.expiredSubtitleWithDate",
                KretaDateParser.shortDateTimeString(from: synced, locale: l10n.locale)
            )
        }
        return l10n.t("cache.banner.expiredSubtitle")
    }
}
