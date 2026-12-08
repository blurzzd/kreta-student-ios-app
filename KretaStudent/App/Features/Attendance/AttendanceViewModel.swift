import Combine
import Foundation

public enum AttendanceFilter: String, CaseIterable, Identifiable {
    case all
    case absences
    case delays
    public var id: String { rawValue }
}

@MainActor
public final class AttendanceViewModel: ObservableObject {
    @Published public var filter: AttendanceFilter = .all
    @Published public private(set) var items: [AbsenceItem] = []
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var error: KretaError?

    public init() {}

    public var summary: AttendanceSummary {
        AttendanceSummary(items: items)
    }

    public var filteredItems: [AbsenceItem] {
        switch filter {
        case .all: return items
        case .absences: return items.filter { !$0.isDelay }
        case .delays: return items.filter { $0.isDelay }
        }
    }

    public func load(using provider: KretaDataProvider) async {
        isLoading = true
        error = nil
        defer { isLoading = false }

        var hadCached = false
        if let cached = await provider.cachedAbsences() {
            self.items = cached
            hadCached = true
        }

        do {
            self.items = try await provider.loadAbsences()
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
