import SwiftUI

public struct LoginView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    @State private var query: String = ""
    @State private var searchResults: [InstituteItem] = []
    @State private var isSearching = false
    @State private var searchError: String?
    @State private var selectedInstitute: InstituteItem?
    @State private var showWebLogin = false
    @State private var searchTask: Task<Void, Never>?

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Header
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            Image(systemName: "graduationcap.fill")
                                .font(.system(size: 30, weight: .semibold))
                                .foregroundStyle(.tint)
                                .frame(width: 54, height: 54)
                                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l10n.t("login.title"))
                                    .font(.title2.weight(.bold))
                                Text(l10n.t("login.subtitle"))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.top, 12)

                    if appState.sessionExpiredNotice {
                        ErrorBannerView(message: l10n.t("error.sessionExpired"), onRetry: nil)
                    }

                    // School Search Card
                    VStack(alignment: .leading, spacing: 12) {
                        Text(l10n.t("login.searchSchool"))
                            .font(.headline)

                        if let selected = selectedInstitute {
                            HStack(spacing: 12) {
                                Image(systemName: "building.columns.fill")
                                    .foregroundStyle(.tint)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(l10n.t("login.selectedSchool"))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(selected.displayName)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(2)
                                }
                                Spacer()
                                Button(l10n.t("login.changeSchool")) {
                                    withAnimation(.snappy) {
                                        selectedInstitute = nil
                                    }
                                }
                                .font(.subheadline.weight(.medium))
                            }
                            .padding(14)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                            Button {
                                showWebLogin = true
                            } label: {
                                HStack {
                                    Image(systemName: "arrow.up.right.square.fill")
                                    Text(l10n.t("login.signInOfficial"))
                                        .fontWeight(.semibold)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                            }
                            .buttonStyle(.borderedProminent)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                            Text(l10n.t("login.signInHint"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            HStack(spacing: 10) {
                                Image(systemName: "magnifyingglass")
                                    .foregroundStyle(.secondary)
                                TextField(l10n.t("login.searchPlaceholder"), text: $query)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .onChange(of: query) { _, newValue in
                                        triggerSearch(for: newValue)
                                    }
                                if isSearching {
                                    ProgressView()
                                        .scaleEffect(0.85)
                                } else if !query.isEmpty {
                                    Button {
                                        query = ""
                                        searchResults = []
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                            }
                            .padding(12)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                            if let err = searchError {
                                Text(err)
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }

                            if !searchResults.isEmpty {
                                VStack(spacing: 0) {
                                    ForEach(searchResults.prefix(8)) { item in
                                        Button {
                                            withAnimation(.snappy) {
                                                selectedInstitute = item
                                            }
                                        } label: {
                                            HStack(spacing: 10) {
                                                Image(systemName: "building.columns")
                                                    .foregroundStyle(.secondary)
                                                Text(item.displayName)
                                                    .font(.subheadline)
                                                    .foregroundStyle(.primary)
                                                    .multilineTextAlignment(.leading)
                                                Spacer()
                                                Image(systemName: "chevron.right")
                                                    .font(.caption)
                                                    .foregroundStyle(.tertiary)
                                            }
                                            .padding(.vertical, 11)
                                            .padding(.horizontal, 12)
                                        }
                                        if item.id != searchResults.prefix(8).last?.id {
                                            Divider().padding(.leading, 36)
                                        }
                                    }
                                }
                                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            } else if query.trimmingCharacters(in: .whitespaces).count >= 2 && !isSearching && searchError == nil {
                                Text(l10n.t("login.noSchoolsFound"))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 4)
                            }
                        }
                    }

                    Divider()

                    // Demo / Preview Card
                    VStack(alignment: .leading, spacing: 10) {
                        Button {
                            appState.enterDemoMode()
                        } label: {
                            HStack {
                                Image(systemName: "sparkles")
                                Text(l10n.t("login.tryDemo"))
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                        }
                        .buttonStyle(.bordered)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                        Text(l10n.t("login.demoHint"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    // Inline Language Quick Toggle on Login
                    HStack {
                        Label(l10n.t("settings.language"), systemImage: "globe")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker("", selection: Binding(
                            get: { l10n.language },
                            set: { l10n.setLanguage($0) }
                        )) {
                            ForEach(AppLanguage.allCases) { lang in
                                Text(lang.nativeDisplayName).tag(lang)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 170)
                    }
                    .padding(.top, 8)
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .sheet(isPresented: $showWebLogin) {
                if let institute = selectedInstitute {
                    WebOIDCLoginView(institute: institute) { portalCookies, bffCookies in
                        Task {
                            await appState.activateLiveSession(
                                institute: institute,
                                portalCookies: portalCookies,
                                bffCookies: bffCookies
                            )
                        }
                    }
                }
            }
        }
    }

    private func triggerSearch(for raw: String) {
        searchTask?.cancel()
        searchError = nil
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            searchResults = []
            isSearching = false
            return
        }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            isSearching = true
            do {
                let items = try await appState.searchInstitutes(query: trimmed)
                if !Task.isCancelled {
                    searchResults = items
                }
            } catch let error as KretaError {
                if !Task.isCancelled && error != .cancelled {
                    searchError = error.localizedMessage(using: l10n)
                }
            } catch {
                if !Task.isCancelled {
                    searchError = l10n.t("error.network")
                }
            }
            isSearching = false
        }
    }
}
