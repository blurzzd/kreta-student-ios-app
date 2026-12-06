import SwiftUI

public struct TimetableView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    @StateObject private var viewModel = TimetableViewModel()
    @State private var selectedLesson: TimetableLesson?

    public init() {}

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Mode + Week navigation bar
                VStack(spacing: 12) {
                    HStack {
                        Button {
                            Task { await viewModel.shiftWeek(by: -1, using: appState.dataProvider) }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.body.weight(.semibold))
                                .padding(8)
                        }

                        Spacer()

                        Picker("", selection: $viewModel.displayMode) {
                            Text(l10n.t("timetable.mode.day")).tag(TimetableDisplayMode.day)
                            Text(l10n.t("timetable.mode.week")).tag(TimetableDisplayMode.week)
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 190)

                        Spacer()

                        Button {
                            Task { await viewModel.shiftWeek(by: 1, using: appState.dataProvider) }
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.body.weight(.semibold))
                                .padding(8)
                        }
                    }

                    if viewModel.displayMode == .day {
                        HStack(spacing: 6) {
                            ForEach(viewModel.weekDays, id: \.self) { day in
                                let isSelected = KretaDateParser.isSameDay(day, viewModel.selectedDay)
                                let isToday = KretaDateParser.isSameDay(day, Date())
                                Button {
                                    withAnimation(.snappy) {
                                        viewModel.selectedDay = day
                                    }
                                } label: {
                                    VStack(spacing: 4) {
                                        Text(KretaDateParser.weekdayShort(from: day, locale: l10n.locale).uppercased())
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(isSelected ? .white : .secondary)
                                        Text(KretaDateParser.dayNumber(from: day))
                                            .font(.subheadline.weight(.bold).monospacedDigit())
                                            .foregroundStyle(isSelected ? .white : (isToday ? Color.accentColor : .primary))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        isSelected ? Color.accentColor : Color(.secondarySystemGroupedBackground),
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(.systemGroupedBackground))

                ScrollView {
                    VStack(spacing: 12) {
                        if let error = viewModel.error {
                            ErrorBannerView(message: error.localizedMessage(using: l10n)) {
                                Task { await viewModel.loadWeek(using: appState.dataProvider) }
                            }
                        }

                        if viewModel.isLoading && viewModel.lessons.isEmpty {
                            ProgressView(l10n.t("common.loading"))
                                .padding(.top, 48)
                        } else if viewModel.displayMode == .day {
                            let dayLessons = viewModel.lessons(for: viewModel.selectedDay)
                            if dayLessons.isEmpty {
                                EmptyStateCard(icon: "calendar", message: l10n.t("timetable.emptyDay"))
                            } else {
                                ForEach(dayLessons) { lesson in
                                    Button { selectedLesson = lesson } label: {
                                        LessonRowView(lesson: lesson)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        } else {
                            // Weekly Overview
                            if viewModel.lessons.isEmpty {
                                EmptyStateCard(icon: "calendar", message: l10n.t("timetable.emptyWeek"))
                            } else {
                                ForEach(viewModel.weekDays, id: \.self) { day in
                                    let dayLessons = viewModel.lessons(for: day)
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text("\(KretaDateParser.weekdayShort(from: day, locale: l10n.locale)) • \(KretaDateParser.shortDateString(from: day, locale: l10n.locale))")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(KretaDateParser.isSameDay(day, Date()) ? Color.accentColor : .secondary)
                                        if dayLessons.isEmpty {
                                            Text(l10n.t("timetable.emptyDay"))
                                                .font(.caption)
                                                .foregroundStyle(.tertiary)
                                                .padding(.vertical, 6)
                                        } else {
                                            ForEach(dayLessons) { lesson in
                                                Button { selectedLesson = lesson } label: {
                                                    LessonRowView(lesson: lesson)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }
                                    .padding(.bottom, 6)
                                }
                            }
                        }
                    }
                    .padding(AppTheme.contentPadding)
                }
                .background(Color(.systemGroupedBackground))
                .refreshable {
                    await viewModel.loadWeek(using: appState.dataProvider)
                }
            }
            .navigationTitle(l10n.t("timetable.title"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(l10n.t("timetable.today")) {
                        Task { await viewModel.jumpToToday(using: appState.dataProvider) }
                    }
                }
            }
            .task {
                if viewModel.lessons.isEmpty {
                    await viewModel.loadWeek(using: appState.dataProvider)
                }
            }
            .sheet(item: $selectedLesson) { lesson in
                LessonDetailSheet(lesson: lesson)
            }
        }
    }
}

public struct LessonDetailSheet: View {
    @EnvironmentObject private var l10n: LocalizationManager
    @Environment(\.dismiss) private var dismiss
    public let lesson: TimetableLesson

    public init(lesson: TimetableLesson) {
        self.lesson = lesson
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent(l10n.t("timetable.detail.subject"), value: lesson.displaySubject)
                    if let start = lesson.startDate, let end = lesson.endDate {
                        LabeledContent(
                            l10n.t("timetable.detail.time"),
                            value: "\(KretaDateParser.timeString(from: start, locale: l10n.locale)) – \(KretaDateParser.timeString(from: end, locale: l10n.locale))"
                        )
                    }
                    if let teacher = lesson.teacherName {
                        LabeledContent(l10n.t("timetable.detail.teacher"), value: teacher)
                    }
                    if let room = lesson.classroom {
                        LabeledContent(l10n.t("timetable.detail.room"), value: room)
                    }
                    if let group = lesson.classGroup {
                        LabeledContent(l10n.t("timetable.detail.group"), value: group)
                    }
                }

                Section(l10n.t("timetable.detail.topic")) {
                    Text(lesson.cleanTopic ?? l10n.t("timetable.detail.noTopic"))
                        .font(.body)
                        .foregroundStyle(lesson.cleanTopic == nil ? .secondary : .primary)
                }
            }
            .navigationTitle(l10n.t("timetable.detail.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(l10n.t("common.done")) { dismiss() }
                }
            }
        }
    }
}
