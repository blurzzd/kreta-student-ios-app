import SwiftUI

public struct HomeworkView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager
    @EnvironmentObject private var homeworkStore: LocalHomeworkStore

    @StateObject private var viewModel = HomeworkViewModel()

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    let pendingHWCount = viewModel.homework.filter { !homeworkStore.isCompleted($0) }.count

                    AnimatedPillPicker(
                        options: HomeworkSegment.allCases,
                        selection: $viewModel.selectedSegment,
                        titleProvider: { seg in
                            seg == .assignments
                                ? l10n.t("homework.segment.assignments")
                                : l10n.t("homework.segment.exams")
                        },
                        badgeProvider: { seg in
                            seg == .assignments ? pendingHWCount : viewModel.exams.count
                        }
                    )

                    CacheSyncBannerView()

                    if let error = viewModel.error, !(error == .sessionExpired && appState.reauthRequired) {
                        ErrorBannerView(message: error.localizedMessage(using: l10n)) {
                            if error == .sessionExpired {
                                appState.presentReauthentication()
                            } else {
                                Task { await viewModel.load(using: appState.dataProvider) }
                            }
                        }
                    }

                    if viewModel.isLoading && viewModel.homework.isEmpty && viewModel.exams.isEmpty {
                        VStack(spacing: 10) {
                            SkeletonCardView(height: 92)
                            SkeletonCardView(height: 92)
                            SkeletonCardView(height: 92)
                        }
                    } else if viewModel.selectedSegment == .assignments {
                        if viewModel.homework.isEmpty {
                            EmptyStateCard(icon: "checkmark.circle", message: l10n.t("homework.empty"))
                        } else {
                            // Things 3-inspired completion progress header
                            let completedCount = viewModel.homework.filter { homeworkStore.isCompleted($0) }.count
                            let totalCount = viewModel.homework.count
                            let ratio = totalCount > 0 ? Double(completedCount) / Double(totalCount) : 0

                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(l10n.t("homework.progressFormat", completedCount, totalCount))
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(completedCount == totalCount ? .green : .secondary)
                                    Spacer()
                                    Text("\(Int((ratio * 100).rounded()))%")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(completedCount == totalCount ? .green : Color.accentColor)
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.primary.opacity(0.08)).frame(height: 6)
                                        Capsule()
                                            .fill(completedCount == totalCount ? Color.green : Color.accentColor)
                                            .frame(width: max(6, geo.size.width * ratio), height: 6)
                                            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: ratio)
                                    }
                                }
                                .frame(height: 6)
                            }
                            .surfaceCard(cornerRadius: 16, padding: 14)

                            LazyVStack(spacing: 10) {
                                ForEach(viewModel.homework) { item in
                                    homeworkCard(item)
                                }
                            }

                            Label(l10n.t("homework.localNote"), systemImage: "iphone")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                        }
                    } else {
                        if viewModel.exams.isEmpty {
                            EmptyStateCard(icon: "pencil.and.list.clipboard", message: l10n.t("homework.examsEmpty"))
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(viewModel.exams) { exam in
                                    examCard(exam)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, AppTheme.contentPadding)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(l10n.t("homework.title"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        ClassroomView()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "graduationcap.circle.fill")
                            Text("Classroom")
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .foregroundStyle(.green)
                        .background(Color.green.opacity(0.12), in: Capsule())
                    }
                }
            }
            .refreshable {
                await viewModel.load(using: appState.dataProvider)
            }
            .task {
                if viewModel.homework.isEmpty && viewModel.exams.isEmpty {
                    await viewModel.load(using: appState.dataProvider)
                }
            }
            .onChange(of: appState.refreshGeneration) { _, _ in
                Task { await viewModel.load(using: appState.dataProvider) }
            }
        }
    }

    private func homeworkCard(_ item: HomeworkItem) -> some View {
        let done = homeworkStore.isCompleted(item)
        let accent = AppTheme.subjectAccent(for: item.subjectName)

        return HStack(alignment: .top, spacing: 13) {
            Button {
                Haptics.impact(.light)
                withAnimation(.spring(response: 0.3, dampingFraction: 0.72)) {
                    homeworkStore.toggle(item)
                }
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 25))
                    .foregroundStyle(done ? .green : .secondary.opacity(0.65))
            }
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Circle().fill(accent).frame(width: 7, height: 7)
                    Text(item.subjectName)
                        .font(.subheadline.weight(.semibold))
                        .strikethrough(done)
                        .foregroundStyle(done ? .secondary : .primary)
                    Spacer()
                    if let deadline = item.deadline {
                        deadlineBadge(for: deadline, isDone: done)
                    }
                }

                Text(item.text)
                    .font(.subheadline)
                    .foregroundStyle(done ? .tertiary : .secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    if let teacher = item.teacherName {
                        Label(teacher, systemImage: "person.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let deadline = item.deadline {
                        Label(KretaDateParser.shortDateString(from: deadline, locale: l10n.locale), systemImage: "calendar")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .opacity(done ? 0.74 : 1.0)
        .surfaceCard(cornerRadius: 17, padding: 15)
    }

    private func examCard(_ exam: AnnouncedExam) -> some View {
        let accent = AppTheme.subjectAccent(for: exam.subjectName)
        let days = exam.examDate.map { KretaDateParser.calendarDays(to: $0) }

        return HStack(alignment: .top, spacing: 14) {
            // Bold countdown tile
            VStack(spacing: 2) {
                if let d = days {
                    Text(d <= 0 ? l10n.t("dashboard.dueToday") : l10n.t("dashboard.daysShort", d))
                        .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.purple)
                }
                if let p = exam.periodNumber {
                    Text("\(p).")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.purple.opacity(0.75))
                }
            }
            .frame(width: 50, height: 50)
            .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.purple.opacity(0.22), lineWidth: 1))

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Circle().fill(accent).frame(width: 7, height: 7)
                    Text(exam.subjectName)
                        .font(.subheadline.weight(.bold))
                    Spacer()
                    if let mode = exam.modeName {
                        StatusPill(mode, tint: .purple)
                    }
                }
                if let title = exam.title, !title.isEmpty {
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    if let teacher = exam.teacherName {
                        Label(teacher, systemImage: "person.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let date = exam.examDate {
                        Label(KretaDateParser.shortDateString(from: date, locale: l10n.locale), systemImage: "calendar")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.purple)
                    }
                }
            }
        }
        .surfaceCard(cornerRadius: 17, padding: 15, tint: .purple)
    }

    @ViewBuilder
    private func deadlineBadge(for date: Date, isDone: Bool) -> some View {
        if isDone {
            StatusPill(l10n.t("homework.completed"), tint: .green, icon: "checkmark")
        } else {
            let days = KretaDateParser.calendarDays(to: date)
            if days < 0 {
                StatusPill(l10n.t("homework.overdue"), tint: .red, icon: "exclamationmark")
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
