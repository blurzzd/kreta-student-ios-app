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

            syncToWidgets(weekLessons: weekLessons)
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
        var cachedWeekLessons: [TimetableLesson] = []
        if let cachedWeek = await provider.cachedTimetable(start: monday, end: friday) {
            cachedWeekLessons = cachedWeek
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

        if self.profile != nil || !cachedWeekLessons.isEmpty || self.overallAverage != nil {
            syncToWidgets(weekLessons: cachedWeekLessons)
        }
    }

    private func syncToWidgets(weekLessons: [TimetableLesson]) {
        let mappedLessons: [WidgetLesson] = weekLessons.compactMap { lesson in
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
        let mappedHW: [WidgetHomework] = upcomingHomework.prefix(5).map { hw in
            WidgetHomework(id: hw.id, subject: hw.subjectName, text: hw.text, deadline: hw.deadline)
        }
        let mappedExams: [WidgetExam] = upcomingExams.prefix(4).map { exam in
            WidgetExam(
                id: exam.id,
                subject: exam.subjectName,
                title: exam.title ?? exam.modeName ?? exam.subjectName,
                date: exam.examDate
            )
        }
        let mappedGrades: [WidgetGrade] = recentGrades.prefix(4).map { g in
            WidgetGrade(
                id: g.id,
                subject: g.subjectName ?? "",
                badgeText: g.shortBadgeText,
                numericValue: g.numericGrade,
                weightPercent: g.weightPercent,
                date: g.date
            )
        }
        let fullName = profile?.displayName ?? ""
        let parts = fullName.split(separator: " ")
        let firstName = parts.count >= 2 ? String(parts.last ?? "") : fullName

        WidgetSnapshotStore.shared.mutate { snap in
            if !firstName.isEmpty { snap.studentFirstName = firstName }
            if let inst = profile?.institutionName, !inst.isEmpty { snap.instituteName = inst }
            snap.overallAverage = overallAverage
            if !mappedLessons.isEmpty { snap.lessons = mappedLessons }
            snap.upcomingHomework = mappedHW
            snap.upcomingExams = mappedExams
            if !mappedGrades.isEmpty { snap.recentGrades = mappedGrades }
            snap.isDemoMode = profile?.isDemoMode ?? false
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
