import SwiftUI

public struct ProfileView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    @State private var profile: StudentProfile?
    @State private var isLoading = false

    public init() {}

    public var body: some View {
        List {
            if let profile {
                Section(l10n.t("profile.student")) {
                    LabeledContent(l10n.t("profile.student"), value: profile.displayName)
                    LabeledContent(
                        l10n.t("profile.connectionMode"),
                        value: profile.isDemoMode ? l10n.t("common.demoBadge") : l10n.t("common.liveBadge")
                    )
                    if let remaining = profile.sessionRemainingSeconds {
                        LabeledContent(l10n.t("profile.session"), value: l10n.t("profile.sessionRemaining", remaining / 60))
                    }
                }

                Section(l10n.t("profile.institution")) {
                    LabeledContent(l10n.t("profile.institution"), value: profile.institutionName)
                    LabeledContent(l10n.t("profile.instituteCode"), value: profile.instituteCode)
                    if let city = profile.city, !city.isEmpty {
                        LabeledContent(l10n.t("profile.city"), value: city)
                    }
                    if let email = profile.email, !email.isEmpty {
                        LabeledContent(l10n.t("profile.email"), value: email)
                    }
                    if let phone = profile.phone, !phone.isEmpty {
                        LabeledContent(l10n.t("profile.phone"), value: phone)
                    }
                }
            } else if isLoading {
                ProgressView(l10n.t("common.loading"))
            }

            Section(l10n.t("profile.apiCoverage")) {
                Text(l10n.t("profile.apiCoverageDesc"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(l10n.t("profile.title"))
        .task {
            isLoading = true
            profile = try? await appState.dataProvider.loadProfile()
            isLoading = false
        }
    }
}
