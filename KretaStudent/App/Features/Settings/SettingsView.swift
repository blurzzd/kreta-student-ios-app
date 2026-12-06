import SwiftUI

public struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    public init() {}

    public var body: some View {
        Form {
            Section {
                Picker(l10n.t("settings.language"), selection: Binding(
                    get: { l10n.language },
                    set: { l10n.setLanguage($0) }
                )) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.nativeDisplayName).tag(lang)
                    }
                }
            } header: {
                Text(l10n.t("settings.languageSection"))
            } footer: {
                Text(l10n.t("settings.languageFooter"))
            }

            Section(l10n.t("settings.appearanceSection")) {
                Picker(l10n.t("settings.appearance"), selection: $appState.appearance) {
                    Text(l10n.t("settings.appearance.system")).tag(AppearancePreference.system)
                    Text(l10n.t("settings.appearance.light")).tag(AppearancePreference.light)
                    Text(l10n.t("settings.appearance.dark")).tag(AppearancePreference.dark)
                }
            }

            if let session = appState.session {
                Section(l10n.t("settings.accountSection")) {
                    LabeledContent(l10n.t("profile.institution"), value: session.instituteName)
                    LabeledContent(
                        l10n.t("profile.connectionMode"),
                        value: session.isDemo ? l10n.t("common.demoBadge") : l10n.t("common.liveBadge")
                    )
                    Button(role: .destructive) {
                        appState.signOut()
                    } label: {
                        Text(l10n.t("settings.signOut"))
                    }
                }
            }

            Section(l10n.t("settings.aboutSection")) {
                LabeledContent(l10n.t("settings.version"), value: appVersion)
                VStack(alignment: .leading, spacing: 4) {
                    Text(l10n.t("settings.privacyTitle"))
                        .font(.subheadline.weight(.semibold))
                    Text(l10n.t("settings.privacyBody"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)

                VStack(alignment: .leading, spacing: 4) {
                    Text(l10n.t("settings.disclaimerTitle"))
                        .font(.subheadline.weight(.semibold))
                    Text(l10n.t("settings.disclaimerBody"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle(l10n.t("settings.title"))
    }

    private var appVersion: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
