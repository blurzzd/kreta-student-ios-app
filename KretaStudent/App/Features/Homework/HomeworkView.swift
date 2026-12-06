import SwiftUI

public struct HomeworkView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager
    @EnvironmentObject private var homeworkStore: LocalHomeworkStore

    @StateObject private var viewModel = HomeworkViewModel()

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("", selection: $viewModel.selectedSegment) {
                        Text(l10n.t("homework.segment.assignments")).tag(HomeworkSegment.assignments)
                        Text(l10n.t("homework.segment.exams")).tag(HomeworkSegment.exams)
                    }
                    .pickerStyle(.segmented)

                    if let error = viewModel.error {
                        ErrorBannerView(message: error.localizedMessage(using: l10n)) {
                            Task { await viewModel.load(using: appState.dataProvider) }
                        }
                    }

                    if viewModel.isLoading && viewModel.homework.isEmpty && viewModel.exams.isEmpty {
                        ProgressView(l10n.t("common.loading"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                    } else if viewModel.selectedSegment == .assignments {
                        if viewModel.homework.isEmpty {
                            EmptyStateCard(icon: "checkmark.circle", message: l10n.t("homework.empty"))
                        } else {
                            VStack(spacing: 10) {
                                ForEach(viewModel.homework) { item in
                                    let done = homeworkStore.isCompleted(item)
                                    HStack(alignment: .top, spacing: 12) {
                                        Button {
                                            withAnimation(.snappy) {
                                                homeworkStore.toggle(item)
                                            }
                                        } label: {
                                            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                                .font(.title2)
                                                .foregroundStyle(done ? .green : .secondary)
                                        }
                                        .padding(.top, 2)

                                        VStack(alignment: .leading, spacing: 6) {
                                            HStack {
                                                Text(item.subjectName)
                                                    .font(.subheadline.weight(.semibold))
                                                    .strikethrough(done)
                                                    .foregroundStyle(done ? .secondary : .primary)
                                                Spacer()
                                                if done {
                                                    StatusPill(l10n.t("homework.completed"), tint: .green)
                                                } else if item.isOverdue() {
                                                    StatusPill(l10n.t("homework.overdue"), tint: .red)
                                                }
                                            }

                                            Text(item.text)
                                                .font(.subheadline)
                                                .foregroundStyle(done ? .tertiary : .secondary)

                                            HStack {
                                                if let teacher = item.teacherName {
                                                    Text(teacher)
                                                        .font(.caption)
                                                        .foregroundStyle(.secondary)
                                                }
                                                Spacer()
                                                if let deadline = item.deadline {
                                                    Label(
                                                        "\(l10n.t("homework.deadline")): \(KretaDateParser.shortDateString(from: deadline, locale: l10n.locale))",
                                                        systemImage: "calendar"
                                                    )
                                                    .font(.caption)
                                                    .foregroundStyle(item.isOverdue() && !done ? .red : .secondary)
                                                }
                                            }
                                        }
                                    }
                                    .padding(14)
                                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
                                }
                            }

                            Text(l10n.t("homework.localNote"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                        }
                    } else {
                        if viewModel.exams.isEmpty {
                            EmptyStateCard(icon: "pencil.and.list.clipboard", message: l10n.t("homework.examsEmpty"))
                        } else {
                            VStack(spacing: 10) {
                                ForEach(viewModel.exams) { exam in
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Text(exam.subjectName)
                                                .font(.subheadline.weight(.semibold))
                                            Spacer()
                                            if let mode = exam.modeName {
                                                StatusPill(mode, tint: .purple)
                                            }
                                        }
                                        if let title = exam.title, !title.isEmpty {
                                            Text(title)
                                                .font(.subheadline)
                                                .foregroundStyle(.primary)
                                        }
                                        HStack {
                                            if let teacher = exam.teacherName {
                                                Text(teacher)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            if let date = exam.examDate {
                                                Label(KretaDateParser.shortDateString(from: date, locale: l10n.locale), systemImage: "calendar")
                                                    .font(.caption.weight(.medium))
                                                    .foregroundStyle(.purple)
                                            }
                                        }
                                    }
                                    .padding(14)
                                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
                                }
                            }
                        }
                    }
                }
                .padding(AppTheme.contentPadding)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(l10n.t("homework.title"))
            .refreshable {
                await viewModel.load(using: appState.dataProvider)
            }
            .task {
                if viewModel.homework.isEmpty && viewModel.exams.isEmpty {
                    await viewModel.load(using: appState.dataProvider)
                }
            }
        }
    }
}
