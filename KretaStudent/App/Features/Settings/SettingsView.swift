import SwiftUI

public struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    public init() {}

    public var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                // Visual Language Selector Cards
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(l10n.t("settings.language"), eyebrow: l10n.t("settings.languageSection"))
                    HStack(spacing: 10) {
                        ForEach(AppLanguage.allCases) { lang in
                            let selected = l10n.language == lang
                            Button {
                                Haptics.impact(.light)
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                                    l10n.setLanguage(lang)
                                }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(lang.nativeDisplayName)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(.primary)
                                        Text(lang.rawValue.uppercased())
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(selected ? Color.accentColor : Color.secondary.opacity(0.4))
                                }
                                .surfaceCard(cornerRadius: 16, padding: 14, tint: selected ? .accentColor : nil)
                            }
                            .buttonStyle(SpringCardButtonStyle())
                        }
                    }
                    Text(l10n.t("settings.languageFooter"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }

                // Visual Appearance Selector Tiles
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(l10n.t("settings.appearance"), eyebrow: l10n.t("settings.appearanceSection"))
                    HStack(spacing: 10) {
                        appearanceCard(.system, icon: "circle.lefthalf.filled", title: l10n.t("settings.appearance.system"))
                        appearanceCard(.light, icon: "sun.max.fill", title: l10n.t("settings.appearance.light"))
                        appearanceCard(.dark, icon: "moon.stars.fill", title: l10n.t("settings.appearance.dark"))
                    }
                }

                // Account Card
                if let session = appState.session {
                    if !session.isDemo {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(l10n.t("settings.cacheSection"))
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Text(l10n.t("settings.cacheLastSynced"))
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    if let synced = appState.lastCacheSyncDate {
                                        Text(KretaDateParser.shortDateTimeString(from: synced, locale: l10n.locale))
                                            .font(.subheadline.weight(.semibold).monospacedDigit())
                                    } else {
                                        Text(l10n.t("settings.cacheNeverSynced"))
                                            .font(.subheadline)
                                            .foregroundStyle(.tertiary)
                                    }
                                }

                                Divider()

                                if appState.reauthRequired {
                                    Button {
                                        Haptics.impact(.light)
                                        appState.presentReauthentication()
                                    } label: {
                                        HStack {
                                            Image(systemName: "person.badge.key.fill")
                                            Text(l10n.t("settings.cacheSignInToRefresh"))
                                                .fontWeight(.semibold)
                                        }
                                        .foregroundStyle(.orange)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 11)
                                        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                    .buttonStyle(SpringCardButtonStyle())
                                } else {
                                    Button {
                                        Haptics.impact(.light)
                                        Task { await appState.refreshAllCaches() }
                                    } label: {
                                        HStack(spacing: 8) {
                                            if appState.isRefreshingCache {
                                                ProgressView()
                                                    .controlSize(.small)
                                            } else {
                                                Image(systemName: "arrow.clockwise")
                                            }
                                            Text(l10n.t("settings.cacheRefreshNow"))
                                                .fontWeight(.semibold)
                                        }
                                        .foregroundStyle(Color.accentColor)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 11)
                                        .background(Color.accentColor.opacity(0.11), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                    .buttonStyle(SpringCardButtonStyle())
                                    .disabled(appState.isRefreshingCache)
                                }
                            }
                            .surfaceCard(padding: 16)

                            Text(l10n.t("settings.cacheFooter"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(l10n.t("settings.accountSection"))
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(session.instituteName)
                                        .font(.subheadline.weight(.semibold))
                                    Text(session.instituteCode)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                StatusPill(
                                    session.isDemo ? l10n.t("common.demoBadge") : l10n.t("common.liveBadge"),
                                    tint: session.isDemo ? .indigo : .green
                                )
                            }

                            if appState.hasSavedAutoLogin && !session.isDemo {
                                Divider()

                                HStack(spacing: 10) {
                                    Image(systemName: "key.fill")
                                        .font(.subheadline)
                                        .foregroundStyle(.green)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(l10n.t("settings.autoLoginTitle"))
                                            .font(.subheadline.weight(.semibold))
                                        Text(l10n.t("settings.autoLoginActive"))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button {
                                        Haptics.impact(.light)
                                        appState.clearSavedCredentials()
                                    } label: {
                                        Text(l10n.t("settings.forgetPassword"))
                                            .font(.caption.weight(.semibold))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .foregroundStyle(.orange)
                                            .background(Color.orange.opacity(0.12), in: Capsule())
                                    }
                                }
                            }

                            Divider()

                            Button(role: .destructive) {
                                Haptics.impact(.medium)
                                appState.signOut()
                            } label: {
                                HStack {
                                    Image(systemName: "rectangle.portrait.and.arrow.right")
                                    Text(l10n.t("settings.signOut"))
                                        .fontWeight(.semibold)
                                }
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(SpringCardButtonStyle())
                        }
                        .surfaceCard(padding: 16)
                    }
                }

                // About & Privacy Card
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(l10n.t("settings.aboutSection"))
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text(l10n.t("settings.version"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(appVersion)
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                        }
                        Divider()
                        VStack(alignment: .leading, spacing: 4) {
                            Label(l10n.t("settings.privacyTitle"), systemImage: "lock.shield.fill")
                                .font(.subheadline.weight(.semibold))
                            Text(l10n.t("settings.privacyBody"))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Divider()
                        VStack(alignment: .leading, spacing: 4) {
                            Label(l10n.t("settings.disclaimerTitle"), systemImage: "info.circle.fill")
                                .font(.subheadline.weight(.semibold))
                            Text(l10n.t("settings.disclaimerBody"))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .surfaceCard(padding: 16)
                }
            }
            .padding(AppTheme.contentPadding)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(l10n.t("settings.title"))
    }

    private func appearanceCard(_ pref: AppearancePreference, icon: String, title: String) -> some View {
        let selected = appState.appearance == pref
        return Button {
            Haptics.selection()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                appState.appearance = pref
            }
        } label: {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(selected ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .surfaceCard(cornerRadius: 16, padding: 0, tint: selected ? .accentColor : nil)
        }
        .buttonStyle(SpringCardButtonStyle())
    }

    private var appVersion: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
