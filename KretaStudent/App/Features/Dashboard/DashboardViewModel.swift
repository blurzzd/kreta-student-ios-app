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
            let todays = weekLessons.filter { lesson in
                guard let d = lesson.startDate ?? lesson.date else { return false }
                return KretaDateParser.isSameDay(d, now)
            }
            // If weekend (no classes today), show the next school day's classes cleanly
            if todays.isEmpty, let firstUpcoming = weekLessons.first(where: { ($0.startDate ?? .distantPast) >= now }),
               let upcomingDay = firstUpcoming.startDate {
                self.todayLessons = weekLessons.filter { lesson in
                    guard let d = lesson.startDate else { return false }
                    return KretaDateParser.isSameDay(d, upcomingDay)
                }
            } else {
                self.todayLessons = todays
            }

            self.upcomingHomework = (try? await hwTask) ?? []
            self.upcomingExams = (try? await examsTask) ?? []

            let summaries = (try? await subjectsTask) ?? []
            self.overallAverage = GradeCalculator.overallAverage(for: summaries)

            // Fetch recent evaluations from top 3 subjects concurrently
            var collectedGrades: [EvaluationItem] = []
            for subject in summaries.prefix(3) {
                if let details = try? await provider.loadSubjectEvaluations(subjectId: subject.subjectId, subjectName: subject.subjectName) {
                    collectedGrades.append(contentsOf: details)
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
            if kErr != .cancelled {
                self.error = kErr
            }
        } catch {
            self.error = .networkFailure(error.localizedDescription)
        }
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
