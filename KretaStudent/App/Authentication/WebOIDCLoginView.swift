import SwiftUI
import WebKit

/// Interactive OIDC sign-in using the official KRÉTA Web Portal (`https://<institute>.e-kreta.hu/` -> `idp.e-kreta.hu`).
/// Supports MFA, official anti-forgery tokens, and password autofill without scraping or storing raw credentials.
public struct WebOIDCLoginView: View {
    @EnvironmentObject private var l10n: LocalizationManager
    @Environment(\.dismiss) private var dismiss

    public let institute: InstituteItem
    public let onAuthenticated: ([StoredCookie], [StoredCookie]) -> Void

    @State private var isLoading = true

    public init(institute: InstituteItem, onAuthenticated: @escaping ([StoredCookie], [StoredCookie]) -> Void) {
        self.institute = institute
        self.onAuthenticated = onAuthenticated
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield.fill")
                        .foregroundStyle(.secondary)
                    Text(l10n.t("login.webHint"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemBackground))

                ZStack {
                    OIDCWebViewRepresentable(
                        instituteCode: institute.code,
                        isLoading: $isLoading,
                        onCookiesCaptured: { portalCookies, bffCookies in
                            onAuthenticated(portalCookies, bffCookies)
                            dismiss()
                        }
                    )
                    if isLoading {
                        ProgressView()
                            .padding(16)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .navigationTitle(l10n.t("login.webTitle"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(l10n.t("common.cancel")) {
                        dismiss()
                    }
                }
            }
        }
    }
}

private struct OIDCWebViewRepresentable: UIViewRepresentable {
    let instituteCode: String
    @Binding var isLoading: Bool
    let onCookiesCaptured: ([StoredCookie], [StoredCookie]) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(instituteCode: instituteCode, isLoading: $isLoading, onCookiesCaptured: onCookiesCaptured)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        if let url = URL(string: "https://\(instituteCode).e-kreta.hu/") {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        let instituteCode: String
        @Binding var isLoading: Bool
        let onCookiesCaptured: ([StoredCookie], [StoredCookie]) -> Void
        private var didCapture = false

        init(
            instituteCode: String,
            isLoading: Binding<Bool>,
            onCookiesCaptured: @escaping ([StoredCookie], [StoredCookie]) -> Void
        ) {
            self.instituteCode = instituteCode
            self._isLoading = isLoading
            self.onCookiesCaptured = onCookiesCaptured
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            isLoading = true
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoading = false
            guard !didCapture, let currentURL = webView.url else { return }
            let host = currentURL.host?.lowercased() ?? ""
            let path = currentURL.path.lowercased()
            let targetHost = "\(instituteCode.lowercased()).e-kreta.hu"

            // Trigger capture once redirected back to authenticated tenant portal
            let landedOnPortal = host == targetHost && (
                path.contains("/intezmeny/faliujsag") ||
                path.contains("/adminisztracio/belepeskezelo") ||
                path.contains("/orarend/") ||
                path.contains("/tanuloertekeles/")
            )

            guard landedOnPortal else { return }

            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
                guard let self = self, !self.didCapture else { return }
                let portalCookies = cookies
                    .filter { $0.domain.lowercased().contains(targetHost) || $0.domain.lowercased().hasSuffix("e-kreta.hu") }
                    .map { StoredCookie(name: $0.name, value: $0.value, domain: $0.domain, path: $0.path) }

                guard portalCookies.contains(where: { $0.name == "kreta.application" }) else { return }

                let bffCookies = cookies
                    .filter { $0.domain.lowercased().contains("eugyintezes.e-kreta.hu") }
                    .map { StoredCookie(name: $0.name, value: $0.value, domain: $0.domain, path: $0.path) }

                self.didCapture = true
                DispatchQueue.main.async {
                    self.onCookiesCaptured(portalCookies, bffCookies)
                }
            }
        }
    }
}
