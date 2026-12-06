import SwiftUI

public struct DashboardView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager
    @EnvironmentObject private var homeworkStore: LocalHomeworkStore

    @StateObject private var viewModel = DashboardViewModel()
    @Binding public var selectedTab: AppTab
    @State private var selectedLesson: TimetableLesson?

    public init(selectedTab: Binding<AppTab>) {
        self._selectedTab = selectedTab
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                    headerView

                    if viewModel.maintenance.isMaintenance {
                        HStack(spacing: 10) {
                            Image(systemName: "wrench.and.screwdriver.fill")
                                .foregroundStyle(.orange)
                            Text(l10n.t("dashboard.maintenanceBanner", viewModel.maintenance.durationMinutes))
                                .font(.footnote.weight(.medium))
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                    }

                    if let error = viewModel.error {
                        ErrorBannerView(message: error.localizedMessage(using: l10n)) {
                            if error == .sessionExpired {
                                appState.handleSessionExpired()
                            } else {
                                Task { await viewModel.load(using: appState.dataProvider) }
                            }
                        }
                    }

                    // Current / Next Lesson Hero
                    spotlightLessonSection

                    // Today's Schedule
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(l10n.t("dashboard.todayLessons"), trailingTitle: l10n.t("common.seeAll")) {
                            selectedTab = .timetable
                        }
                        if viewModel.todayLessons.isEmpty && !viewModel.isLoading {
                            EmptyStateCard(icon: "calendar.badge.checkmark", message: l10n.t("dashboard.noLessonsToday"))
                        } else {
                            VStack(spacing: 8) {
                                ForEach(viewModel.todayLessons.prefix(4)) { lesson in
                                    Button {
                                        selectedLesson = lesson
                                    } label: {
                                        LessonRowView(lesson: lesson)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    // Recent Grades + GPA Strip
                    if !viewModel.recentGrades.isEmpty || viewModel.overallAverage != nil {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(l10n.t("dashboard.recentGrades"), trailingTitle: l10n.t("common.seeAll")) {
                                selectedTab = .grades
                            }

                            VStack(spacing: 0) {
                                ForEach(viewModel.recentGrades.prefix(4)) { grade in
                                    HStack(spacing: 12) {
                                        GradeBadge(text: grade.shortBadgeText, numericValue: grade.numericGrade, compact: true)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(grade.subjectName ?? grade.typeName ?? "—")
                                                .font(.subheadline.weight(.semibold))
                                                .lineLimit(1)
                                            Text(grade.topic ?? grade.modeName ?? "")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        if let date = grade.date {
                                            Text(KretaDateParser.shortDateString(from: date, locale: l10n.locale))
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)

                                    if grade.id != viewModel.recentGrades.prefix(4).last?.id {
                                        Divider().padding(.leading, 58)
                                    }
                                }
                            }
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
                        }
                    }

                    // Upcoming Homework & Announced Exams
                    if !viewModel.upcomingHomework.isEmpty || !viewModel.upcomingExams.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(l10n.t("dashboard.upcomingWork"), trailingTitle: l10n.t("common.seeAll")) {
                                selectedTab = .homework
                            }

                            VStack(spacing: 8) {
                                ForEach(viewModel.upcomingExams.prefix(2)) { exam in
                                    HStack(spacing: 12) {
                                        Image(systemName: "pencil.and.list.clipboard")
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(.purple)
                                            .frame(width: 34, height: 34)
                                            .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(exam.subjectName)
                                                .font(.subheadline.weight(.semibold))
                                            Text(exam.title ?? exam.modeName ?? "—")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        if let date = exam.examDate {
                                            Text(KretaDateParser.shortDateString(from: date, locale: l10n.locale))
                                                .font(.caption.weight(.medium))
                                                .foregroundStyle(.purple)
                                        }
                                    }
                                    .padding(12)
                                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }

                                ForEach(viewModel.upcomingHomework.prefix(2)) { hw in
                                    let done = homeworkStore.isCompleted(hw)
                                    HStack(spacing: 12) {
                                        Button {
                                            withAnimation(.snappy) { homeworkStore.toggle(hw) }
                                        } label: {
                                            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                                .font(.title3)
                                                .foregroundStyle(done ? .green : .secondary)
                                        }
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(hw.subjectName)
                                                .font(.subheadline.weight(.semibold))
                                                .strikethrough(done)
                                            Text(hw.text)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        if let dl = hw.deadline {
                                            Text(KretaDateParser.shortDateString(from: dl, locale: l10n.locale))
                                                .font(.caption2)
                                                .foregroundStyle(hw.isOverdue() && !done ? .red : .secondary)
                                        }
                                    }
                                    .padding(12)
                                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                            }
                        }
                    }

                    // Compact Attendance & Announcements Overview
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(l10n.t("dashboard.attendanceOverview"))
                        HStack(spacing: 10) {
                            metricTile(value: "\(viewModel.attendanceSummary.excusedAbsences)", label: l10n.t("attendance.excused"), tint: .green)
                            metricTile(value: "\(viewModel.attendanceSummary.unexcusedAbsences)", label: l10n.t("attendance.unexcused"), tint: viewModel.attendanceSummary.unexcusedAbsences > 0 ? .red : .secondary)
                            metricTile(value: l10n.t("common.minutesShort", viewModel.attendanceSummary.totalDelayMinutes), label: l10n.t("attendance.delays"), tint: .orange)
                        }
                    }

                    if let latestNote = viewModel.notes.first {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(l10n.t("dashboard.announcements"))
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    StatusPill(latestNote.typeName, tint: .blue)
                                    Spacer()
                                    if let d = latestNote.date {
                                        Text(KretaDateParser.shortDateString(from: d, locale: l10n.locale))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                if let title = latestNote.title, !title.isEmpty {
                                    Text(title)
                                        .font(.subheadline.weight(.semibold))
                                }
                                Text(latestNote.cleanBody)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(3)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
                        }
                    }
                }
                .padding(AppTheme.contentPadding)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(l10n.t("tab.dashboard"))
            .refreshable {
                await viewModel.load(using: appState.dataProvider)
            }
            .task {
                if viewModel.profile == nil {
                    await viewModel.load(using: appState.dataProvider)
                }
            }
            .sheet(item: $selectedLesson) { lesson in
                LessonDetailSheet(lesson: lesson)
            }
        }
    }

    private var greetingKey: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 12 { return "dashboard.greeting.morning" }
        if hour < 18 { return "dashboard.greeting.afternoon" }
        return "dashboard.greeting.evening"
    }

    private var headerView: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text(l10n.t(greetingKey))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(viewModel.profile?.displayName ?? appState.session?.instituteName ?? l10n.t("tab.dashboard"))
                    .font(.title2.weight(.bold))
                    .lineLimit(1)
            }
            Spacer()
            if let avg = viewModel.overallAverage {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(String(format: "%.2f", avg))
                        .font(.title3.weight(.bold).monospacedDigit())
                        .foregroundStyle(AppTheme.gradeColor(for: avg))
                    Text(l10n.t("grades.overallAverage"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    @ViewBuilder
    private var spotlightLessonSection: some View {
        if let current = viewModel.currentLesson() {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(l10n.t("dashboard.currentLesson"))
                Button { selectedLesson = current } label: {
                    LessonRowView(lesson: current)
                }
                .buttonStyle(.plain)
            }
        } else if let next = viewModel.nextLesson() {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(l10n.t("dashboard.nextLesson"))
                Button { selectedLesson = next } label: {
                    LessonRowView(lesson: next)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func metricTile(value: String, label: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
