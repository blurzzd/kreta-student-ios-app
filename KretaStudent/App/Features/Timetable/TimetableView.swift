import SwiftUI

public struct TimetableView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    @StateObject private var viewModel = TimetableViewModel()
    @State private var selectedLesson: TimetableLesson?
    @Namespace private var dayNamespace

    public init() {}

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Header Controls
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        Button {
                            Haptics.selection()
                            Task { await viewModel.shiftWeek(by: -1, using: appState.dataProvider) }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.primary)
                                .frame(width: 34, height: 34)
                                .background(Color(.secondarySystemGroupedBackground), in: Circle())
                                .overlay(Circle().strokeBorder(Color.primary.opacity(0.06), lineWidth: 1))
                        }

                        Spacer()

                        VStack(spacing: 2) {
                            Text(KretaDateParser.weekRangeString(startingFrom: viewModel.selectedWeekStart, locale: l10n.locale))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                        }

                        Spacer()

                        Button {
                            Haptics.selection()
                            Task { await viewModel.shiftWeek(by: 1, using: appState.dataProvider) }
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.primary)
                                .frame(width: 34, height: 34)
                                .background(Color(.secondarySystemGroupedBackground), in: Circle())
                                .overlay(Circle().strokeBorder(Color.primary.opacity(0.06), lineWidth: 1))
                        }
                    }

                    AnimatedPillPicker(
                        options: TimetableDisplayMode.allCases,
                        selection: $viewModel.displayMode,
                        titleProvider: { mode in
                            mode == .day ? l10n.t("timetable.mode.day") : l10n.t("timetable.mode.week")
                        }
                    )

                    if viewModel.displayMode == .day {
                        HStack(spacing: 6) {
                            ForEach(viewModel.weekDays, id: \.self) { day in
                                dayPill(for: day)
                            }
                        }
                    }
                }
                .padding(.horizontal, AppTheme.contentPadding)
                .padding(.top, 8)
                .padding(.bottom, 12)
                .background(Color(.systemGroupedBackground))

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        CacheSyncBannerView()

                        if let error = viewModel.error, !(error == .sessionExpired && appState.reauthRequired) {
                            ErrorBannerView(message: error.localizedMessage(using: l10n)) {
                                if error == .sessionExpired {
                                    appState.presentReauthentication()
                                } else {
                                    Task { await viewModel.loadWeek(using: appState.dataProvider) }
                                }
                            }
                        }

                        if viewModel.isLoading && viewModel.lessons.isEmpty {
                            VStack(spacing: 10) {
                                SkeletonCardView(height: 84)
                                SkeletonCardView(height: 84)
                                SkeletonCardView(height: 84)
                                SkeletonCardView(height: 84)
                            }
                        } else if viewModel.displayMode == .day {
                            let dayLessons = viewModel.lessons(for: viewModel.selectedDay)
                            if dayLessons.isEmpty {
                                EmptyStateCard(icon: "calendar", message: l10n.t("timetable.emptyDay"))
                            } else {
                                ForEach(dayLessons) { lesson in
                                    Button {
                                        Haptics.selection()
                                        selectedLesson = lesson
                                    } label: {
                                        LessonRowView(lesson: lesson)
                                    }
                                    .buttonStyle(SpringCardButtonStyle())
                                }
                            }
                        } else {
                            if viewModel.lessons.isEmpty {
                                EmptyStateCard(icon: "calendar", message: l10n.t("timetable.emptyWeek"))
                            } else {
                                ForEach(viewModel.weekDays, id: \.self) { day in
                                    let dayLessons = viewModel.lessons(for: day)
                                    let isToday = KretaDateParser.isSameDay(day, Date())
                                    VStack(alignment: .leading, spacing: 10) {
                                        HStack(spacing: 8) {
                                            Text(KretaDateParser.weekdayShort(from: day, locale: l10n.locale).uppercased())
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(isToday ? .white : .secondary)
                                                .padding(.horizontal, 9)
                                                .padding(.vertical, 4)
                                                .background(
                                                    isToday ? Color.accentColor : Color.primary.opacity(0.06),
                                                    in: Capsule()
                                                )
                                            Text(KretaDateParser.shortDateString(from: day, locale: l10n.locale))
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(isToday ? Color.accentColor : .primary)
                                            Spacer()
                                            Text("\(dayLessons.count)")
                                                .font(.caption.weight(.bold).monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }

                                        if dayLessons.isEmpty {
                                            Text(l10n.t("timetable.emptyDay"))
                                                .font(.caption)
                                                .foregroundStyle(.tertiary)
                                                .padding(.vertical, 6)
                                        } else {
                                            LazyVStack(spacing: 8) {
                                                ForEach(dayLessons) { lesson in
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
                                    .padding(.bottom, 10)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, AppTheme.contentPadding)
                    .padding(.vertical, 8)
                }
                .background(Color(.systemGroupedBackground))
                .refreshable {
                    await viewModel.loadWeek(using: appState.dataProvider)
                }
            }
            .navigationTitle(l10n.t("timetable.title"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.impact(.light)
                        Task { await viewModel.jumpToToday(using: appState.dataProvider) }
                    } label: {
                        Text(l10n.t("timetable.today"))
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }
            .task {
                if viewModel.lessons.isEmpty {
                    await viewModel.loadWeek(using: appState.dataProvider)
                }
            }
            .onChange(of: appState.refreshGeneration) { _, _ in
                Task { await viewModel.loadWeek(using: appState.dataProvider) }
            }
            .sheet(item: $selectedLesson) { lesson in
                LessonDetailSheet(lesson: lesson)
            }
        }
    }

    private func dayPill(for day: Date) -> some View {
        let isSelected = KretaDateParser.isSameDay(day, viewModel.selectedDay)
        let isToday = KretaDateParser.isSameDay(day, Date())
        let dayLessons = viewModel.lessons(for: day)
        let hasExam = dayLessons.contains { $0.hasAnnouncedExam }

        return Button {
            Haptics.selection()
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                viewModel.selectedDay = day
            }
        } label: {
            VStack(spacing: 4) {
                Text(KretaDateParser.weekdayShort(from: day, locale: l10n.locale).uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(isSelected ? .white.opacity(0.88) : .secondary)

                Text(KretaDateParser.dayNumber(from: day))
                    .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(isSelected ? .white : (isToday ? Color.accentColor : .primary))

                HStack(spacing: 3) {
                    if !dayLessons.isEmpty {
                        Circle()
                            .fill(isSelected ? .white : Color.accentColor.opacity(0.65))
                            .frame(width: 4.5, height: 4.5)
                    }
                    if hasExam {
                        Circle()
                            .fill(isSelected ? Color.yellow : Color.purple)
                            .frame(width: 4.5, height: 4.5)
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.accentColor)
                        .shadow(color: Color.accentColor.opacity(0.28), radius: 8, x: 0, y: 4)
                        .matchedGeometryEffect(id: "DAY_PILL", in: dayNamespace)
                } else {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(isToday ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.05), lineWidth: 1)
                        )
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Redesigned Rich Lesson Detail Sheet
public struct LessonDetailSheet: View {
    @EnvironmentObject private var l10n: LocalizationManager
    @Environment(\.dismiss) private var dismiss
    public let lesson: TimetableLesson

    public init(lesson: TimetableLesson) {
        self.lesson = lesson
    }

    public var body: some View {
        let accent = lesson.state == .cancelled ? Color.secondary : AppTheme.subjectAccent(for: lesson.displaySubject)

        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Subject Hero Card
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            if let period = lesson.periodNumber {
                                StatusPill(l10n.t("common.periodFormat", period), tint: accent)
                            }
                            if lesson.state == .cancelled {
                                StatusPill(l10n.t("timetable.status.cancelled"), tint: .red, icon: "xmark")
                            }
                            if lesson.isSubstituted {
                                StatusPill(l10n.t("timetable.status.substituted"), tint: .orange, icon: "arrow.triangle.2.circlepath")
                            }
                            Spacer()
                        }

                        Text(lesson.displaySubject)
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .strikethrough(lesson.state == .cancelled)

                        if let start = lesson.startDate, let end = lesson.endDate {
                            HStack(spacing: 6) {
                                Image(systemName: "clock.fill")
                                    .foregroundStyle(accent)
                                Text("\(KretaDateParser.shortDateString(from: start, locale: l10n.locale)) • \(KretaDateParser.timeString(from: start, locale: l10n.locale)) – \(KretaDateParser.timeString(from: end, locale: l10n.locale))")
                                    .font(.subheadline.weight(.medium).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if lesson.hasHomework || lesson.hasAnnouncedExam || lesson.isOnline {
                            HStack(spacing: 8) {
                                if lesson.hasHomework {
                                    StatusPill(l10n.t("timetable.badge.homework"), tint: .blue, icon: "book.closed.fill")
                                }
                                if lesson.hasAnnouncedExam {
                                    StatusPill(l10n.t("timetable.badge.exam"), tint: .purple, icon: "pencil.and.list.clipboard")
                                }
                                if lesson.isOnline {
                                    StatusPill(l10n.t("timetable.status.online"), tint: .teal, icon: "video.fill")
                                }
                            }
                            .padding(.top, 2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surfaceCard(padding: 18, tint: accent)

                    // 2x2 Quick Info Grid
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        if let room = lesson.classroom, !room.isEmpty {
                            infoTile(icon: "mappin.circle.fill", tint: accent, label: l10n.t("timetable.detail.room"), value: room)
                        }
                        if let teacher = lesson.teacherName, !teacher.isEmpty {
                            infoTile(icon: "person.fill", tint: .indigo, label: l10n.t("timetable.detail.teacher"), value: teacher)
                        }
                        if let group = lesson.classGroup, !group.isEmpty {
                            infoTile(icon: "person.3.fill", tint: .teal, label: l10n.t("timetable.detail.group"), value: group)
                        }
                    }

                    // Topic Card
                    VStack(alignment: .leading, spacing: 8) {
                        Text(l10n.t("timetable.detail.topic").uppercased())
                            .font(.caption2.weight(.bold))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)
                        Text(lesson.cleanTopic ?? l10n.t("timetable.detail.noTopic"))
                            .font(.body)
                            .foregroundStyle(lesson.cleanTopic == nil ? .secondary : .primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surfaceCard(padding: 16)
                }
                .padding(AppTheme.contentPadding)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(l10n.t("timetable.detail.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(l10n.t("common.done")) {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func infoTile(icon: String, tint: Color, label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(label.uppercased())
                    .font(.caption2.weight(.semibold))
                    .tracking(0.5)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
        .surfaceCard(cornerRadius: 16, padding: 14)
    }
}
