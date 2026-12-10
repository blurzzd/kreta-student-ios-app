import Combine
import Foundation

@MainActor
public final class ClassroomViewModel: ObservableObject {
    @Published public var googleClientIdInput: String = ""
    @Published public var classroomCredentialInput: String = ""
    @Published public var geminiApiKeyInput: String = ""

    @Published public private(set) var courses: [ClassroomCourse] = []
    @Published public private(set) var assignments: [ClassroomAssignment] = []
    @Published public private(set) var analysis: ClassroomDeadlineAnalysis?
    @Published public private(set) var isConnected: Bool = false
    @Published public private(set) var isPersistentOAuth: Bool = false
    @Published public private(set) var hasGeminiKey: Bool = false
    @Published public private(set) var isSigningInWithGoogle: Bool = false
    @Published public private(set) var isLoadingClassroom: Bool = false
    @Published public private(set) var isAnalyzing: Bool = false
    @Published public private(set) var classroomError: GoogleClassroomError?
    @Published public private(set) var oauthError: GoogleOAuthError?
    @Published public private(set) var geminiError: GeminiAnalyzerError?
    @Published public var showCompleted: Bool = false

    private let credentialsStore: ClassroomCredentialsStore
    private let classroomClient: any GoogleClassroomFetching
    private let authenticator: any GoogleClassroomAuthenticating
    private let geminiAnalyzer: any GeminiDeadlineAnalyzing

    public init(
        credentialsStore: ClassroomCredentialsStore = ClassroomCredentialsStore(),
        classroomClient: any GoogleClassroomFetching = GoogleClassroomClient(),
        authenticator: any GoogleClassroomAuthenticating = GoogleClassroomAuthenticator(),
        geminiAnalyzer: any GeminiDeadlineAnalyzing = GeminiDeadlineAnalyzer()
    ) {
        self.credentialsStore = credentialsStore
        self.classroomClient = classroomClient
        self.authenticator = authenticator
        self.geminiAnalyzer = geminiAnalyzer

        let saved = credentialsStore.load()
        self.googleClientIdInput = saved.googleClientId
        self.classroomCredentialInput = saved.hasOAuthRefreshToken ? "" : saved.classroomCredential
        self.geminiApiKeyInput = saved.geminiApiKey
        self.isConnected = saved.isClassroomConnected
        self.isPersistentOAuth = saved.hasOAuthRefreshToken && saved.hasValidClientId
        self.hasGeminiKey = saved.hasGeminiApiKey
    }

    public var visibleAssignments: [ClassroomAssignment] {
        showCompleted ? assignments : assignments.filter { !$0.isTurnedIn }
    }

    public var pendingCount: Int {
        assignments.filter { !$0.isTurnedIn }.count
    }

    public var isClientIdValid: Bool {
        GoogleClassroomAuthenticator.parseClientID(googleClientIdInput) != nil
    }

    /// Runs interactive Google OAuth 2.0 (iOS PKCE S256) sign-in, persists the Client ID + tokens
    /// in Keychain, and immediately syncs Classroom courses/assignments (plus Gemini analysis if configured).
    public func signInWithGoogle(language: AppLanguage) async {
        oauthError = nil
        classroomError = nil

        guard let parsed = GoogleClassroomAuthenticator.parseClientID(googleClientIdInput) else {
            oauthError = .invalidClientId
            return
        }

        isSigningInWithGoogle = true
        defer { isSigningInWithGoogle = false }

        do {
            let tokens = try await authenticator.signIn(clientId: parsed.normalizedClientId)
            var updated = credentialsStore.load()
            updated.googleClientId = parsed.normalizedClientId
            updated.classroomCredential = tokens.accessToken
            updated.accessTokenExpiresAt = tokens.expiresAt
            if let refresh = tokens.refreshToken, !refresh.isEmpty {
                updated.refreshToken = refresh
            }
            updated.geminiApiKey = geminiApiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
            credentialsStore.save(updated)

            googleClientIdInput = updated.googleClientId
            classroomCredentialInput = ""
            isConnected = updated.isClassroomConnected
            isPersistentOAuth = updated.hasOAuthRefreshToken && updated.hasValidClientId
            hasGeminiKey = updated.hasGeminiApiKey

            await syncClassroom(autoAnalyzeLanguage: updated.hasGeminiApiKey ? language : nil)
        } catch let err as GoogleOAuthError {
            if err != .cancelled {
                oauthError = err
            }
        } catch {
            oauthError = .networkFailure(error.localizedDescription)
        }
    }

    /// Saves manual token / Gemini API key settings without requiring OAuth sign-in.
    public func saveKeysAndSync(language: AppLanguage) async {
        oauthError = nil
        classroomError = nil
        var updated = credentialsStore.load()
        updated.geminiApiKey = geminiApiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)

        let trimmedClientId = googleClientIdInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedClientId.isEmpty {
            updated.googleClientId = trimmedClientId
        }

        let trimmedManual = classroomCredentialInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedManual.isEmpty {
            updated.classroomCredential = trimmedManual
            updated.refreshToken = ""
            updated.accessTokenExpiresAt = nil
        }

        credentialsStore.save(updated)
        isConnected = updated.isClassroomConnected
        isPersistentOAuth = updated.hasOAuthRefreshToken && updated.hasValidClientId
        hasGeminiKey = updated.hasGeminiApiKey

        if updated.isClassroomConnected {
            await syncClassroom(autoAnalyzeLanguage: updated.hasGeminiApiKey ? language : nil)
        }
    }

    /// Syncs Classroom courses & assignments, silently refreshing the OAuth access token beforehand
    /// when expired (or within 60s of expiry) and retrying once on HTTP 401.
    public func syncClassroom(autoAnalyzeLanguage: AppLanguage? = nil, now: Date = Date()) async {
        var saved = credentialsStore.load()
        guard saved.isClassroomConnected else {
            classroomError = .missingCredential
            return
        }

        isLoadingClassroom = true
        classroomError = nil
        oauthError = nil
        defer { isLoadingClassroom = false }

        // Proactive silent refresh if access token is missing or within 60s of expiry
        var didRefreshThisCall = false
        if saved.isAccessTokenExpired(at: now) && saved.hasOAuthRefreshToken && saved.hasValidClientId {
            do {
                saved = try await performSilentRefresh(for: saved)
                didRefreshThisCall = true
            } catch let err as GoogleOAuthError {
                handleRefreshFailure(err, currentKeys: saved)
                return
            } catch {
                classroomError = .networkFailure(error.localizedDescription)
                return
            }
        }

        do {
            let result = try await classroomClient.fetchCoursesAndAssignments(credential: saved.classroomCredential)
            self.courses = result.courses
            self.assignments = result.assignments
            self.isConnected = true

            if let lang = autoAnalyzeLanguage, saved.hasGeminiApiKey, !result.assignments.isEmpty {
                // Run in an independent Task so SwiftUI .refreshable teardown doesn't cancel Gemini mid-flight
                Task { [weak self] in
                    await self?.analyzeDeadlines(language: lang)
                }
            }
        } catch let err as GoogleClassroomError {
            // Single silent refresh + retry on HTTP 401 if we have a refresh token and haven't retried yet
            if err == .unauthorized && !didRefreshThisCall && saved.hasOAuthRefreshToken && saved.hasValidClientId {
                do {
                    let refreshed = try await performSilentRefresh(for: saved)
                    let retryResult = try await classroomClient.fetchCoursesAndAssignments(credential: refreshed.classroomCredential)
                    self.courses = retryResult.courses
                    self.assignments = retryResult.assignments
                    self.isConnected = true
                    if let lang = autoAnalyzeLanguage, refreshed.hasGeminiApiKey, !retryResult.assignments.isEmpty {
                        await analyzeDeadlines(language: lang)
                    }
                    return
                } catch let oauthErr as GoogleOAuthError {
                    handleRefreshFailure(oauthErr, currentKeys: saved)
                    return
                } catch let retryErr as GoogleClassroomError {
                    self.classroomError = retryErr
                    return
                } catch {
                    self.classroomError = .networkFailure(error.localizedDescription)
                    return
                }
            }
            self.classroomError = err
        } catch {
            self.classroomError = .networkFailure(error.localizedDescription)
        }
    }

    public func analyzeDeadlines(language: AppLanguage) async {
        let saved = credentialsStore.load()
        guard saved.hasGeminiApiKey else {
            geminiError = .missingApiKey
            return
        }

        isAnalyzing = true
        geminiError = nil
        defer { isAnalyzing = false }

        do {
            self.analysis = try await geminiAnalyzer.analyzeDeadlines(
                assignments: assignments,
                apiKey: saved.geminiApiKey,
                language: language,
                now: Date()
            )
        } catch let err as GeminiAnalyzerError {
            if err != .cancelled {
                self.geminiError = err
            }
        } catch is CancellationError {
            return
        } catch {
            self.geminiError = .networkFailure(error.localizedDescription)
        }
    }

    /// Disconnects Google Classroom and wipes all Classroom OAuth tokens.
    /// Optionally preserves the user's Google Client ID and Gemini API key so reconnecting is effortless.
    public func disconnect(keepClientIdAndGeminiKey: Bool = false) {
        if keepClientIdAndGeminiKey {
            var preserved = credentialsStore.load()
            preserved.classroomCredential = ""
            preserved.refreshToken = ""
            preserved.accessTokenExpiresAt = nil
            credentialsStore.save(preserved)
            googleClientIdInput = preserved.googleClientId
            geminiApiKeyInput = preserved.geminiApiKey
            hasGeminiKey = preserved.hasGeminiApiKey
        } else {
            credentialsStore.clear()
            googleClientIdInput = ""
            geminiApiKeyInput = ""
            hasGeminiKey = false
        }
        classroomCredentialInput = ""
        courses = []
        assignments = []
        analysis = nil
        isConnected = false
        isPersistentOAuth = false
        classroomError = nil
        oauthError = nil
        geminiError = nil
    }

    // MARK: - Private Refresh Helpers

    private func performSilentRefresh(for current: ClassroomIntegrationKeys) async throws -> ClassroomIntegrationKeys {
        let tokens = try await authenticator.refreshAccessToken(
            clientId: current.googleClientId,
            refreshToken: current.refreshToken
        )
        var updated = current
        updated.classroomCredential = tokens.accessToken
        updated.accessTokenExpiresAt = tokens.expiresAt
        if let rotatedRefresh = tokens.refreshToken, !rotatedRefresh.isEmpty {
            updated.refreshToken = rotatedRefresh
        }
        credentialsStore.save(updated)
        self.isConnected = updated.isClassroomConnected
        self.isPersistentOAuth = updated.hasOAuthRefreshToken && updated.hasValidClientId
        return updated
    }

    private func handleRefreshFailure(_ err: GoogleOAuthError, currentKeys: ClassroomIntegrationKeys) {
        if err == .refreshTokenExpired {
            // Wipe stale tokens so user is cleanly prompted to sign in again, preserving their Client ID & Gemini key
            var cleaned = currentKeys
            cleaned.classroomCredential = ""
            cleaned.refreshToken = ""
            cleaned.accessTokenExpiresAt = nil
            credentialsStore.save(cleaned)
            self.isConnected = false
            self.isPersistentOAuth = false
        }
        self.oauthError = err
    }
}
