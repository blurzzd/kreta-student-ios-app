import SwiftUI

public struct LoginView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    @State private var query: String = ""
    @State private var searchResults: [InstituteItem] = []
    @State private var isSearching = false
    @State private var searchError: String?
    @State private var selectedInstitute: InstituteItem?
    @State private var username: String = ""
    @State private var password: String = ""
    @State private var rememberForAutoLogin: Bool = true
    @State private var isSigningIn: Bool = false
    @State private var authError: String?
    @State private var showWebLogin = false
    @State private var searchTask: Task<Void, Never>?

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 26) {
                    // Top Quick Language Bar
                    HStack(spacing: 8) {
                        StatusPill(l10n.t("login.secureBadge"), tint: .secondary, icon: "lock.shield.fill")
                        Spacer()
                        Menu {
                            ForEach(AppLanguage.allCases) { lang in
                                Button {
                                    Haptics.selection()
                                    withAnimation(.snappy) {
                                        l10n.setLanguage(lang)
                                    }
                                } label: {
                                    if l10n.language == lang {
                                        Label(lang.nativeDisplayName, systemImage: "checkmark")
                                    } else {
                                        Text(lang.nativeDisplayName)
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "globe")
                                    .font(.caption.weight(.semibold))
                                Text(l10n.language.rawValue.uppercased())
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                        }
                    }

                    // Editorial Welcome Hero
                    VStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(Color.accentColor.opacity(0.12))
                                .frame(width: 96, height: 96)
                                .blur(radius: 14)

                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(.ultraThinMaterial)
                                .frame(width: 76, height: 76)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                                        .fill(Color.accentColor.opacity(0.14))
                                }
                                .overlay {
                                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                                        .strokeBorder(Color.accentColor.opacity(0.30), lineWidth: 1.2)
                                }
                                .shadow(color: Color.accentColor.opacity(0.18), radius: 16, x: 0, y: 8)

                            Image(systemName: "graduationcap.fill")
                                .font(.system(size: 34, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                        }

                        VStack(spacing: 6) {
                            Text(l10n.t("login.title"))
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                            Text(l10n.t("login.subtitle"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 12)
                        }
                    }
                    .padding(.top, 10)

                    if appState.sessionExpiredNotice {
                        ErrorBannerView(message: l10n.t("error.sessionExpired"), onRetry: nil)
                    }

                    // School Search & Official OIDC Card
                    VStack(alignment: .leading, spacing: 14) {
                        Text(l10n.t("login.searchSchool"))
                            .font(.headline)

                        if let selected = selectedInstitute {
                            HStack(spacing: 12) {
                                Image(systemName: "building.columns.fill")
                                    .font(.title3)
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 40, height: 40)
                                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(l10n.t("login.selectedSchool").uppercased())
                                        .font(.caption2.weight(.semibold))
                                        .tracking(0.6)
                                        .foregroundStyle(.secondary)
                                    Text(selected.displayName)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(2)
                                }
                                Spacer()
                                Button {
                                    Haptics.selection()
                                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                                        selectedInstitute = nil
                                    }
                                } label: {
                                    Text(l10n.t("login.changeSchool"))
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Color.primary.opacity(0.06), in: Capsule())
                                }
                            }
                            .padding(12)
                            .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                            // Native Student Credential Login (Keychain Auto-Refresh)
                            VStack(spacing: 10) {
                                HStack(spacing: 10) {
                                    Image(systemName: "person.fill")
                                        .foregroundStyle(.secondary)
                                        .frame(width: 20)
                                    TextField(l10n.t("login.usernamePlaceholder"), text: $username)
                                        .textContentType(.username)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 13, style: .continuous))

                                HStack(spacing: 10) {
                                    Image(systemName: "key.fill")
                                        .foregroundStyle(.secondary)
                                        .frame(width: 20)
                                    SecureField(l10n.t("login.passwordPlaceholder"), text: $password)
                                        .textContentType(.password)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 13, style: .continuous))

                                Toggle(isOn: $rememberForAutoLogin) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(l10n.t("login.rememberAutoLogin"))
                                            .font(.subheadline.weight(.medium))
                                        Text(l10n.t("login.rememberAutoLoginHint"))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .tint(Color.accentColor)
                                .padding(.top, 2)
                            }

                            if let authError {
                                ErrorBannerView(message: authError, onRetry: nil)
                            }

                            Button {
                                Haptics.impact(.medium)
                                Task { await performNativeSignIn(for: selected) }
                            } label: {
                                HStack(spacing: 8) {
                                    if isSigningIn {
                                        ProgressView()
                                            .tint(.white)
                                    } else {
                                        Image(systemName: "person.badge.key.fill")
                                    }
                                    Text(isSigningIn ? l10n.t("login.signingIn") : l10n.t("login.signInButton"))
                                        .fontWeight(.semibold)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                                .foregroundStyle(.white)
                                .background(
                                    (username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty || isSigningIn)
                                        ? Color.accentColor.opacity(0.45)
                                        : Color.accentColor,
                                    in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                                )
                            }
                            .buttonStyle(SpringCardButtonStyle())
                            .disabled(username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty || isSigningIn)

                            Button {
                                Haptics.selection()
                                showWebLogin = true
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "safari")
                                        .font(.caption.weight(.semibold))
                                    Text(l10n.t("login.signInWebFallback"))
                                        .font(.footnote.weight(.semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .foregroundStyle(Color.accentColor)
                                .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            }
                            .buttonStyle(SpringCardButtonStyle())
                            .disabled(isSigningIn)

                            Text(l10n.t("login.keychainHint"))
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
                            .padding(.horizontal, 14)
                            .padding(.vertical, 13)
                            .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 13, style: .continuous))

                            if let err = searchError {
                                Text(err)
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }

                            if !searchResults.isEmpty {
                                VStack(spacing: 0) {
                                    ForEach(searchResults.prefix(7)) { item in
                                        Button {
                                            Haptics.impact(.light)
                                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                                selectedInstitute = item
                                            }
                                        } label: {
                                            HStack(spacing: 12) {
                                                Image(systemName: "building.columns")
                                                    .font(.subheadline)
                                                    .foregroundStyle(Color.accentColor)
                                                Text(item.displayName)
                                                    .font(.subheadline)
                                                    .foregroundStyle(.primary)
                                                    .multilineTextAlignment(.leading)
                                                Spacer()
                                                Image(systemName: "chevron.right")
                                                    .font(.caption.weight(.semibold))
                                                    .foregroundStyle(.tertiary)
                                            }
                                            .padding(.vertical, 12)
                                            .padding(.horizontal, 12)
                                        }
                                        if item.id != searchResults.prefix(7).last?.id {
                                            Divider().padding(.leading, 38)
                                        }
                                    }
                                }
                                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            } else if query.trimmingCharacters(in: .whitespaces).count >= 2 && !isSearching && searchError == nil {
                                Text(l10n.t("login.noSchoolsFound"))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .surfaceCard(padding: 18)

                    // Interactive Demo Mode Preview Card
                    Button {
                        Haptics.impact(.medium)
                        appState.enterDemoMode()
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "sparkles")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.indigo)
                                .frame(width: 44, height: 44)
                                .background(Color.indigo.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(l10n.t("login.tryDemo"))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(l10n.t("login.demoHint"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            Image(systemName: "arrow.right")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.indigo)
                        }
                        .surfaceCard(padding: 16, tint: .indigo)
                    }
                    .buttonStyle(SpringCardButtonStyle())
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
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

    private func performNativeSignIn(for institute: InstituteItem) async {
        authError = nil
        isSigningIn = true
        defer { isSigningIn = false }

        do {
            try await appState.signInWithCredentials(
                institute: institute,
                username: username,
                password: password,
                rememberForAutoLogin: rememberForAutoLogin
            )
            Haptics.success()
        } catch let err as OIDCAuthError {
            switch err {
            case .invalidCredentials:
                authError = l10n.t("login.error.invalidCredentials")
            case .requiresInteractiveWebLogin:
                authError = l10n.t("login.error.webRequired")
                showWebLogin = true
            case .networkFailure:
                authError = l10n.t("error.network")
            case .unexpectedResponse:
                authError = l10n.t("login.error.webRequired")
            }
        } catch {
            authError = l10n.t("error.network")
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
