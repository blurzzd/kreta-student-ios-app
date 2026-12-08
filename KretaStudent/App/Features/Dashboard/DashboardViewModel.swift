import Combine
import Foundation

@MainActor
public final class DashboardViewModel: ObservableObject {
    @Published public private(set) var profile: StudentProfile?
    @Published public private(set) var maintenance: MaintenanceWarning = MaintenanceWarning()
    @Published public private(set) var todayLessons: [TimetableLesson] = []
    @Published public private(set) var upcomingHomework: [HomeworkItem] = []
    @Published public private(set) var upcomingExams: [AnnouncedExam] = []
    @Published public private(set) var recentGrades: [EvaluationItem] = []
    @Published public private(set) var overallAverage: Double?
    @Published public private(set) var attendanceSummary: AttendanceSummary = AttendanceSummary(items: [])
    @Published public private(set) var notes: [TeacherNote] = []
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var error: KretaError?

    public init() {}

    public func load(using provider: KretaDataProvider, now: Date = Date()) async {
        isLoading = true
        error = nil
        defer { isLoading = false }

        let monday = KretaDateParser.mondayOfWeek(containing: now)
        let friday = Calendar(identifier: .gregorian).date(byAdding: .day, value: 5, to: monday) ?? now

        // Step 1: Hydrate immediately from persisted disk cache so cold launch displays data without waiting
        await hydrateFromCache(using: provider, monday: monday, friday: friday, now: now)

        // Step 2: Revalidate against live data (or fall back cleanly to disk cache if offline / session expired)
        do {
            async let profTask = provider.loadProfile()
            async let maintTask = provider.loadMaintenanceWarning()
            async let timetableTask = provider.loadTimetable(start: monday, end: friday)
            async let hwTask = provider.loadHomework()
            async let examsTask = provider.loadAnnouncedExams()
            async let subjectsTask = provider.loadSubjectSummaries()
            async let absencesTask = provider.loadAbsences()
            async let notesTask = provider.loadTeacherNotes()

            self.profile = try await profTask
            self.maintenance = await maintTask

            let weekLessons = try await timetableTask
            self.todayLessons = Self.selectSpotlightDayLessons(from: weekLessons, now: now)

            self.upcomingHomework = (try? await hwTask) ?? []
            self.upcomingExams = (try? await examsTask) ?? []

            let summaries = (try? await subjectsTask) ?? []
            self.overallAverage = GradeCalculator.overallAverage(for: summaries)

            var collectedGrades: [EvaluationItem] = []
            let topSubjects = Array(summaries.prefix(3))
            await withTaskGroup(of: [EvaluationItem]?.self) { group in
                for subject in topSubjects {
                    group.addTask {
                        try? await provider.loadSubjectEvaluations(
                            subjectId: subject.subjectId,
                            subjectName: subject.subjectName
                        )
                    }
                }
                for await details in group {
                    if let details {
                        collectedGrades.append(contentsOf: details)
                    }
                }
            }
            self.recentGrades = Array(
                collectedGrades
                    .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
                    .prefix(5)
            )

            let absences = (try? await absencesTask) ?? []
            self.attendanceSummary = AttendanceSummary(items: absences)
            self.notes = (try? await notesTask) ?? []
        } catch let kErr as KretaError {
            if kErr != .cancelled && self.profile == nil {
                self.error = kErr
            }
        } catch {
            if self.profile == nil {
                self.error = .networkFailure(error.localizedDescription)
            }
        }
    }

    private func hydrateFromCache(
        using provider: KretaDataProvider,
        monday: Date,
        friday: Date,
        now: Date
    ) async {
        if let cachedProf = await provider.cachedProfile() {
            self.profile = cachedProf
        }
        if let cachedWeek = await provider.cachedTimetable(start: monday, end: friday) {
            self.todayLessons = Self.selectSpotlightDayLessons(from: cachedWeek, now: now)
        }
        if let cachedHW = await provider.cachedHomework() {
            self.upcomingHomework = cachedHW
        }
        if let cachedExams = await provider.cachedAnnouncedExams() {
            self.upcomingExams = cachedExams
        }
        if let cachedSubjects = await provider.cachedSubjectSummaries() {
            self.overallAverage = GradeCalculator.overallAverage(for: cachedSubjects)
            var collected: [EvaluationItem] = []
            for subject in cachedSubjects.prefix(3) {
                if let details = await provider.cachedSubjectEvaluations(subjectId: subject.subjectId, subjectName: subject.subjectName) {
                    collected.append(contentsOf: details)
                }
            }
            if !collected.isEmpty {
                self.recentGrades = Array(
                    collected
                        .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
                        .prefix(5)
                )
            }
        }
        if let cachedAbsences = await provider.cachedAbsences() {
            self.attendanceSummary = AttendanceSummary(items: cachedAbsences)
        }
        if let cachedNotes = await provider.cachedTeacherNotes() {
            self.notes = cachedNotes
        }
    }

    private static func selectSpotlightDayLessons(from weekLessons: [TimetableLesson], now: Date) -> [TimetableLesson] {
        let todays = weekLessons.filter { lesson in
            guard let d = lesson.startDate ?? lesson.date else { return false }
            return KretaDateParser.isSameDay(d, now)
        }
        if todays.isEmpty,
           let firstUpcoming = weekLessons.first(where: { ($0.startDate ?? .distantPast) >= now }),
           let upcomingDay = firstUpcoming.startDate {
            return weekLessons.filter { lesson in
                guard let d = lesson.startDate else { return false }
                return KretaDateParser.isSameDay(d, upcomingDay)
            }
        }
        return todays
    }

    public func currentLesson(at now: Date = Date()) -> TimetableLesson? {
        todayLessons.first { $0.isOngoing(at: now) }
    }

    public func nextLesson(at now: Date = Date()) -> TimetableLesson? {
        todayLessons.first { lesson in
            lesson.state != .cancelled && (lesson.startDate ?? .distantPast) > now
        }
    }
}
