import Combine
import Foundation

public enum TimetableDisplayMode: String, CaseIterable, Identifiable {
    case day
    case week
    public var id: String { rawValue }
}

@MainActor
public final class TimetableViewModel: ObservableObject {
    @Published public var displayMode: TimetableDisplayMode = .day
    @Published public var selectedWeekStart: Date = KretaDateParser.mondayOfWeek(containing: Date())
    @Published public var selectedDay: Date = Date()
    @Published public private(set) var lessons: [TimetableLesson] = []
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var error: KretaError?

    private var displayedWeekKey: String?

    public init() {}

    public var weekDays: [Date] {
        KretaDateParser.weekDays(startingFrom: selectedWeekStart, count: 5)
    }

    public func lessons(for day: Date) -> [TimetableLesson] {
        lessons.filter { lesson in
            guard let d = lesson.startDate ?? lesson.date else { return false }
            return KretaDateParser.isSameDay(d, day)
        }
    }

    public func loadWeek(using provider: KretaDataProvider) async {
        isLoading = true
        error = nil
        defer { isLoading = false }

        let end = Calendar(identifier: .gregorian).date(byAdding: .day, value: 5, to: selectedWeekStart) ?? selectedWeekStart
        let targetKey = KretaCacheKey.timetable(start: selectedWeekStart, end: end)

        if let cached = await provider.cachedTimetable(start: selectedWeekStart, end: end) {
            self.lessons = cached
            self.displayedWeekKey = targetKey
        } else if displayedWeekKey != targetKey {
            self.lessons = []
            self.displayedWeekKey = targetKey
        }

        do {
            self.lessons = try await provider.loadTimetable(start: selectedWeekStart, end: end)
            self.displayedWeekKey = targetKey
        } catch let kErr as KretaError {
            if kErr != .cancelled && self.lessons.isEmpty {
                self.error = kErr
            }
        } catch {
            if self.lessons.isEmpty {
                self.error = .networkFailure(error.localizedDescription)
            }
        }
    }

    public func shiftWeek(by delta: Int, using provider: KretaDataProvider) async {
        let cal = Calendar(identifier: .gregorian)
        if let nextMonday = cal.date(byAdding: .weekOfYear, value: delta, to: selectedWeekStart) {
            selectedWeekStart = nextMonday
            selectedDay = nextMonday
            await loadWeek(using: provider)
        }
    }

    public func jumpToToday(using provider: KretaDataProvider) async {
        let now = Date()
        selectedWeekStart = KretaDateParser.mondayOfWeek(containing: now)
        selectedDay = now
        await loadWeek(using: provider)
    }
}
