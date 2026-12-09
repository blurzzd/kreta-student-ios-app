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
    @Published public var selectedWeekStart: Date = KretaDateParser.mondayOfWeek(containing: Date()) {
        didSet {
            weekDays = KretaDateParser.weekDays(startingFrom: selectedWeekStart, count: 5)
        }
    }
    @Published public var selectedDay: Date = Date()
    @Published public private(set) var lessons: [TimetableLesson] = [] {
        didSet {
            rebuildLessonsByDay()
        }
    }
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var error: KretaError?

    public private(set) var weekDays: [Date]
    private var lessonsByDayKey: [String: [TimetableLesson]] = [:]
    private var displayedWeekKey: String?

    public init() {
        let initialWeekStart = KretaDateParser.mondayOfWeek(containing: Date())
        self.selectedWeekStart = initialWeekStart
        self.weekDays = KretaDateParser.weekDays(startingFrom: initialWeekStart, count: 5)
    }

    public func lessons(for day: Date) -> [TimetableLesson] {
        let key = KretaDateParser.apiDateString(from: day)
        return lessonsByDayKey[key] ?? []
    }

    public func loadWeek(using provider: KretaDataProvider) async {
        isLoading = true
        error = nil
        defer { isLoading = false }

        let end = KretaDateParser.budapestCalendar.date(byAdding: .day, value: 5, to: selectedWeekStart) ?? selectedWeekStart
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
            syncCurrentWeekToWidgetsIfNeeded()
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
        if let nextMonday = KretaDateParser.budapestCalendar.date(byAdding: .weekOfYear, value: delta, to: selectedWeekStart) {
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

    private func rebuildLessonsByDay() {
        var grouped: [String: [TimetableLesson]] = [:]
        for lesson in lessons {
            guard let d = lesson.startDate ?? lesson.date else { continue }
            let key = KretaDateParser.apiDateString(from: d)
            grouped[key, default: []].append(lesson)
        }
        lessonsByDayKey = grouped
    }

    private func syncCurrentWeekToWidgetsIfNeeded() {
        let currentWeekMonday = KretaDateParser.mondayOfWeek(containing: Date())
        guard KretaDateParser.isSameDay(selectedWeekStart, currentWeekMonday), !lessons.isEmpty else { return }
        let mapped: [WidgetLesson] = lessons.compactMap { lesson in
            guard let start = lesson.startDate, let end = lesson.endDate else { return nil }
            return WidgetLesson(
                id: lesson.id,
                subject: lesson.displaySubject,
                classroom: lesson.classroom,
                teacherName: lesson.teacherName,
                periodNumber: lesson.periodNumber,
                startDate: start,
                endDate: end,
                isCancelled: lesson.state == .cancelled,
                isSubstituted: lesson.isSubstituted,
                hasExam: lesson.hasAnnouncedExam,
                hasHomework: lesson.hasHomework
            )
        }
        guard !mapped.isEmpty else { return }
        WidgetSnapshotStore.shared.mutate { snap in
            snap.lessons = mapped
        }
    }
}
