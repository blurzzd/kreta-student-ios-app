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
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                    editorialHeader

                    CacheSyncBannerView()

                    if viewModel.maintenance.isMaintenance {
                        HStack(spacing: 10) {
                            Image(systemName: "wrench.and.screwdriver.fill")
                                .foregroundStyle(.orange)
                            Text(l10n.t("dashboard.maintenanceBanner", viewModel.maintenance.durationMinutes))
                                .font(.footnote.weight(.medium))
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.orange.opacity(0.24), lineWidth: 1))
                    }

                    if let error = viewModel.error, !(error == .sessionExpired && appState.reauthRequired) {
                        ErrorBannerView(message: error.localizedMessage(using: l10n)) {
                            if error == .sessionExpired {
                                appState.presentReauthentication()
                            } else {
                                Task { await viewModel.load(using: appState.dataProvider) }
                            }
                        }
                    }

                    if viewModel.isLoading && viewModel.profile == nil {
                        VStack(spacing: 14) {
                            SkeletonCardView(height: 120)
                            HStack(spacing: 12) {
                                SkeletonCardView(height: 132)
                                SkeletonCardView(height: 132)
                            }
                            SkeletonCardView(height: 90)
                            SkeletonCardView(height: 90)
                        }
                    } else {
                        // Current or Next Lesson Spotlight Hero
                        spotlightLessonSection

                        // Asymmetric 2-Card Bento Glance Row (Grades + Attendance)
                        bentoGlanceSection

                        // Today's Timeline
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(l10n.t("dashboard.todayLessons"), trailingTitle: l10n.t("common.seeAll")) {
                                selectedTab = .timetable
                            }
                            if viewModel.todayLessons.isEmpty {
                                EmptyStateCard(icon: "calendar.badge.checkmark", message: l10n.t("dashboard.noLessonsToday"))
                            } else {
                                VStack(spacing: 10) {
                                    ForEach(viewModel.todayLessons.prefix(4)) { lesson in
                                        Button {
                                            Haptics.selection()
                                            selectedLesson = lesson
                                        } label: {
                                            LessonRowView(lesson: lesson)
                                        }
                                        .buttonStyle(SpringCardButtonStyle())
                                    }
                                }
                            }
                        }

                        // Upcoming Exams & Homework
                        if !viewModel.upcomingExams.isEmpty || !viewModel.upcomingHomework.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionHeader(l10n.t("dashboard.upcomingWork"), trailingTitle: l10n.t("common.seeAll")) {
                                    selectedTab = .homework
                                }

                                VStack(spacing: 10) {
                                    ForEach(viewModel.upcomingExams.prefix(2)) { exam in
                                        examGlanceCard(exam)
                                    }

                                    ForEach(viewModel.upcomingHomework.prefix(3)) { hw in
                                        homeworkGlanceCard(hw)
                                    }
                                }
                            }
                        }

                        // Latest Teacher Note Quote Card
                        if let latestNote = viewModel.notes.first {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionHeader(l10n.t("dashboard.announcements"))
                                HStack(alignment: .top, spacing: 12) {
                                    RoundedRectangle(cornerRadius: 2.5)
                                        .fill(Color.accentColor)
                                        .frame(width: 4)
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            StatusPill(latestNote.typeName, tint: .accentColor)
                                            Spacer()
                                            if let d = latestNote.date {
                                                Text(KretaDateParser.shortDateString(from: d, locale: l10n.locale))
                                                    .font(.caption2.weight(.medium))
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        if let title = latestNote.title, !title.isEmpty {
                                            Text(title)
                                                .font(.subheadline.weight(.semibold))
                                        }
                                        Text(latestNote.cleanBody)
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(3)
                                    }
                                }
                                .surfaceCard(padding: 16)
                            }
                        }
                    }
                }
                .padding(.horizontal, AppTheme.contentPadding)
                .padding(.vertical, 14)
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if appState.session?.isDemo == true {
                        StatusPill(l10n.t("common.demoBadge"), tint: .indigo, icon: "sparkles")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.selection()
                        selectedTab = .more
                    } label: {
                        AvatarMonogramView(name: viewModel.profile?.displayName ?? "K", size: 32)
                    }
                }
            }
            .refreshable {
                if appState.reauthRequired {
                    appState.presentReauthentication()
                } else {
                    await viewModel.load(using: appState.dataProvider)
                }
            }
            .task {
                if viewModel.profile == nil {
                    await viewModel.load(using: appState.dataProvider)
                }
            }
            .onChange(of: appState.refreshGeneration) { _, _ in
                Task { await viewModel.load(using: appState.dataProvider) }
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

    // MARK: - Editorial Header
    private var editorialHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(KretaDateParser.editorialDateHeader(from: Date(), locale: l10n.locale).uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(0.9)
                    .foregroundStyle(Color.accentColor)
                Text("\(l10n.t(greetingKey)), \(firstName)")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer()
        }
    }

    private var firstName: String {
        let full = viewModel.profile?.displayName ?? ""
        let parts = full.split(separator: " ")
        // Hungarian names are "Family Given" (e.g., "Kovács Anna") -> Given name is the last token
        if parts.count >= 2 {
            return String(parts.last ?? "")
        }
        return full.isEmpty ? l10n.t("profile.student") : full
    }

    // MARK: - Live Hero Focus Lesson
    @ViewBuilder
    private var spotlightLessonSection: some View {
        if let current = viewModel.currentLesson() {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(l10n.t("dashboard.currentLesson"))
                Button {
                    Haptics.selection()
                    selectedLesson = current
                } label: {
                    LessonRowView(lesson: current, isHero: true)
                }
                .buttonStyle(SpringCardButtonStyle())
            }
        } else if let next = viewModel.nextLesson() {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(l10n.t("dashboard.nextLesson"))
                Button {
                    Haptics.selection()
                    selectedLesson = next
                } label: {
                    LessonRowView(lesson: next, isHero: true)
                }
                .buttonStyle(SpringCardButtonStyle())
            }
        }
    }

    // MARK: - Bento Glance Cards
    private var bentoGlanceSection: some View {
        HStack(spacing: 12) {
            // GPA & Recent Grades Card
            Button {
                Haptics.selection()
                selectedTab = .grades
            } label: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(l10n.t("grades.overallAverage").uppercased())
                            .font(.caption2.weight(.bold))
                            .tracking(0.6)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.tertiary)
                    }

                    if let avg = viewModel.overallAverage {
                        HStack(alignment: .center, spacing: 10) {
                            RingGaugeView(
                                progress: max(0.05, (avg - 1.0) / 4.0),
                                tint: AppTheme.gradeColor(for: avg),
                                lineWidth: 7,
                                size: 56
                            ) {
                                Text(String(format: "%.2f", avg))
                                    .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(.primary)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 4) {
                                    ForEach(viewModel.recentGrades.prefix(3)) { g in
                                        Text(g.shortBadgeText)
                                            .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                                            .foregroundStyle(AppTheme.gradeColor(for: g.numericGrade))
                                            .frame(width: 24, height: 24)
                                            .background(AppTheme.gradeColor(for: g.numericGrade).opacity(0.13), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    }
                                }
                                Text(l10n.t("dashboard.recentGrades"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    } else {
                        Text("—")
                            .font(.title.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
                .surfaceCard(padding: 14)
            }
            .buttonStyle(SpringCardButtonStyle())

            // Attendance Summary Card
            Button {
                Haptics.selection()
                selectedTab = .more
            } label: {
                let s = viewModel.attendanceSummary
                let totalAbs = s.excusedAbsences + s.unexcusedAbsences
                let excusedRatio = totalAbs > 0 ? Double(s.excusedAbsences) / Double(totalAbs) : 1.0

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(l10n.t("attendance.title").uppercased())
                            .font(.caption2.weight(.bold))
                            .tracking(0.6)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.tertiary)
                    }

                    HStack(alignment: .center, spacing: 10) {
                        RingGaugeView(
                            progress: excusedRatio,
                            tint: s.unexcusedAbsences > 0 ? .orange : .green,
                            lineWidth: 7,
                            size: 56
                        ) {
                            Text("\(totalAbs)")
                                .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.primary)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 4) {
                                Circle().fill(.green).frame(width: 6, height: 6)
                                Text("\(s.excusedAbsences) \(l10n.t("attendance.excused").lowercased())")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            HStack(spacing: 4) {
                                Circle().fill(s.unexcusedAbsences > 0 ? .red : .secondary.opacity(0.4)).frame(width: 6, height: 6)
                                Text("\(s.unexcusedAbsences) \(l10n.t("attendance.unexcused").lowercased())")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            HStack(spacing: 4) {
                                Circle().fill(.orange).frame(width: 6, height: 6)
                                Text(l10n.t("common.minutesShort", s.totalDelayMinutes))
                                    .font(.caption2.weight(.medium).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
                .surfaceCard(padding: 14)
            }
            .buttonStyle(SpringCardButtonStyle())
        }
    }

    // MARK: - Upcoming Cards
    private func examGlanceCard(_ exam: AnnouncedExam) -> some View {
        let accent = AppTheme.subjectAccent(for: exam.subjectName)
        return HStack(spacing: 12) {
            VStack(spacing: 2) {
                if let date = exam.examDate {
                    let days = KretaDateParser.calendarDays(to: date)
                    Text(days <= 0 ? l10n.t("dashboard.dueToday") : l10n.t("dashboard.daysShort", days))
                        .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.purple)
                }
                Image(systemName: "pencil.and.list.clipboard")
                    .font(.caption2)
                    .foregroundStyle(.purple.opacity(0.8))
            }
            .frame(width: 44, height: 44)
            .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Circle().fill(accent).frame(width: 7, height: 7)
                    Text(exam.subjectName)
                        .font(.subheadline.weight(.semibold))
                }
                Text(exam.title ?? exam.modeName ?? "—")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if let date = exam.examDate {
                Text(KretaDateParser.shortDateString(from: date, locale: l10n.locale))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.purple)
            }
        }
        .surfaceCard(cornerRadius: 16, padding: 13)
    }

    private func homeworkGlanceCard(_ hw: HomeworkItem) -> some View {
        let done = homeworkStore.isCompleted(hw)
        return HStack(spacing: 12) {
            Button {
                Haptics.impact(.light)
                withAnimation(.spring(response: 0.3, dampingFraction: 0.72)) {
                    homeworkStore.toggle(hw)
                }
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 23))
                    .foregroundStyle(done ? .green : .secondary.opacity(0.7))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(hw.subjectName)
                    .font(.subheadline.weight(.semibold))
                    .strikethrough(done)
                    .foregroundStyle(done ? .secondary : .primary)
                Text(hw.text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if let dl = hw.deadline {
                countdownPill(for: dl, isDone: done)
            }
        }
        .surfaceCard(cornerRadius: 16, padding: 13)
    }

    @ViewBuilder
    private func countdownPill(for date: Date, isDone: Bool) -> some View {
        if isDone {
            StatusPill(l10n.t("homework.completed"), tint: .green, icon: "checkmark")
        } else {
            let days = KretaDateParser.calendarDays(to: date)
            if days < 0 {
                StatusPill(l10n.t("homework.overdue"), tint: .red)
            } else if days == 0 {
                StatusPill(l10n.t("dashboard.dueToday"), tint: .orange)
            } else if days == 1 {
                StatusPill(l10n.t("dashboard.dueTomorrow"), tint: .blue)
            } else {
                StatusPill(l10n.t("dashboard.inDays", days), tint: .secondary)
            }
        }
    }
}
