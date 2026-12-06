import SwiftUI

public struct AttendanceView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    @StateObject private var viewModel = AttendanceViewModel()

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let error = viewModel.error {
                    ErrorBannerView(message: error.localizedMessage(using: l10n)) {
                        Task { await viewModel.load(using: appState.dataProvider) }
                    }
                }

                // Summary Row
                let summary = viewModel.summary
                HStack(spacing: 10) {
                    summaryCard(value: "\(summary.excusedAbsences)", label: l10n.t("attendance.excused"), tint: .green)
                    summaryCard(value: "\(summary.unexcusedAbsences)", label: l10n.t("attendance.unexcused"), tint: summary.unexcusedAbsences > 0 ? .red : .secondary)
                    summaryCard(value: l10n.t("common.minutesShort", summary.totalDelayMinutes), label: l10n.t("attendance.delays"), tint: .orange)
                }

                Picker("", selection: $viewModel.filter) {
                    Text(l10n.t("attendance.filter.all")).tag(AttendanceFilter.all)
                    Text(l10n.t("attendance.filter.absences")).tag(AttendanceFilter.absences)
                    Text(l10n.t("attendance.filter.delays")).tag(AttendanceFilter.delays)
                }
                .pickerStyle(.segmented)

                if viewModel.isLoading && viewModel.items.isEmpty {
                    ProgressView(l10n.t("common.loading"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 36)
                } else if viewModel.filteredItems.isEmpty {
                    EmptyStateCard(icon: "checkmark.shield", message: l10n.t("attendance.empty"))
                } else {
                    VStack(spacing: 8) {
                        ForEach(viewModel.filteredItems) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(item.subjectName ?? item.typeName)
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    if item.isDelay, let mins = item.delayMinutes {
                                        StatusPill(l10n.t("common.minutesShort", mins), tint: .orange, icon: "clock")
                                    }
                                    StatusPill(
                                        item.isExcused ? l10n.t("attendance.excused") : l10n.t("attendance.unexcused"),
                                        tint: item.isExcused ? .green : .red
                                    )
                                }

                                if let excuse = item.excuseTypeName, !excuse.isEmpty {
                                    Text("\(l10n.t("attendance.excuseType")): \(excuse)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if let comment = item.comment, !comment.isEmpty {
                                    Text(comment)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                HStack {
                                    if let period = item.periodNumber {
                                        Text(l10n.t("common.periodFormat", period))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    if let teacher = item.teacherName {
                                        Text("• \(teacher)")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if let date = item.date {
                                        Text(KretaDateParser.shortDateString(from: date, locale: l10n.locale))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(14)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }
            }
            .padding(AppTheme.contentPadding)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(l10n.t("attendance.title"))
        .refreshable {
            await viewModel.load(using: appState.dataProvider)
        }
        .task {
            if viewModel.items.isEmpty {
                await viewModel.load(using: appState.dataProvider)
            }
        }
    }

    private func summaryCard(value: String, label: String, tint: Color) -> some View {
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
