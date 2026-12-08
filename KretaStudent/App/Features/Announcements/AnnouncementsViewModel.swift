import Combine
import Foundation

@MainActor
public final class AnnouncementsViewModel: ObservableObject {
    @Published public private(set) var notes: [TeacherNote] = []
    @Published public private(set) var noticeboard: [NoticeboardEntry] = []
    @Published public private(set) var inbox: [InboxMessage] = []
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var error: KretaError?

    public init() {}

    public func load(using provider: KretaDataProvider) async {
        isLoading = true
        error = nil
        defer { isLoading = false }

        var hadCached = false
        if let cachedNotes = await provider.cachedTeacherNotes() {
            self.notes = cachedNotes
            hadCached = true
        }
        if let cachedNB = await provider.cachedNoticeboard() {
            self.noticeboard = cachedNB
            hadCached = true
        }
        if let cachedInbox = await provider.cachedInboxMessages() {
            self.inbox = cachedInbox
            hadCached = true
        }

        do {
            async let notesTask = provider.loadTeacherNotes()
            async let nbTask = provider.loadNoticeboard()
            async let inboxTask = provider.loadInboxMessages()

            self.notes = try await notesTask
            self.noticeboard = (try? await nbTask) ?? self.noticeboard
            self.inbox = (try? await inboxTask) ?? self.inbox
        } catch let kErr as KretaError {
            if kErr != .cancelled && !hadCached {
                self.error = kErr
            }
        } catch {
            if !hadCached {
                self.error = .networkFailure(error.localizedDescription)
            }
        }
    }
}
