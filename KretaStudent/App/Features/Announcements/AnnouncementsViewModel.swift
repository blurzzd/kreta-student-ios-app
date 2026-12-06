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

        do {
            async let notesTask = provider.loadTeacherNotes()
            async let nbTask = provider.loadNoticeboard()
            async let inboxTask = provider.loadInboxMessages()

            self.notes = try await notesTask
            self.noticeboard = (try? await nbTask) ?? []
            self.inbox = (try? await inboxTask) ?? []
        } catch let kErr as KretaError {
            if kErr != .cancelled { self.error = kErr }
        } catch {
            self.error = .networkFailure(error.localizedDescription)
        }
    }
}
