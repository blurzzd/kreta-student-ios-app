import SwiftUI

public struct AttendanceView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    @StateObject private var viewModel = AttendanceViewModel()

    public init() {}

    public var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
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

                // Apple Health-style Attendance Ring Hero Card
                let summary = viewModel.summary
                let totalAbs = summary.excusedAbsences + summary.unexcusedAbsences
                let excusedRatio = totalAbs > 0 ? Double(summary.excusedAbsences) / Double(totalAbs) : 1.0

                HStack(spacing: 18) {
                    RingGaugeView(
                        progress: excusedRatio,
                        tint: summary.unexcusedAbsences > 0 ? .orange : .green,
                        lineWidth: 10,
                        size: 84
                    ) {
                        VStack(spacing: 0) {
                            Text("\(totalAbs)")
                                .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                            Text(l10n.t("attendance.filter.absences"))
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        statRow(color: .green, label: l10n.t("attendance.excused"), value: "\(summary.excusedAbsences)")
                        statRow(color: summary.unexcusedAbsences > 0 ? .red : .secondary, label: l10n.t("attendance.unexcused"), value: "\(summary.unexcusedAbsences)")
                        statRow(color: .orange, label: l10n.t("attendance.delays"), value: l10n.t("common.minutesShort", summary.totalDelayMinutes))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .surfaceCard(padding: 18)

                AnimatedPillPicker(
                    options: AttendanceFilter.allCases,
                    selection: $viewModel.filter,
                    titleProvider: { f in
                        switch f {
                        case .all: return l10n.t("attendance.filter.all")
                        case .absences: return l10n.t("attendance.filter.absences")
                        case .delays: return l10n.t("attendance.filter.delays")
                        }
                    }
                )

                if viewModel.isLoading && viewModel.items.isEmpty {
                    VStack(spacing: 10) {
                        SkeletonCardView(height: 82)
                        SkeletonCardView(height: 82)
                    }
                } else if viewModel.filteredItems.isEmpty {
                    EmptyStateCard(icon: "checkmark.shield", message: l10n.t("attendance.empty"))
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(viewModel.filteredItems) { item in
                            let stripeColor: Color = item.isExcused ? .green : (item.isDelay ? .orange : .red)
                            HStack(alignment: .top, spacing: 12) {
                                RoundedRectangle(cornerRadius: 2.5)
                                    .fill(stripeColor)
                                    .frame(width: 4)
                                    .padding(.vertical, 2)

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
                                                .font(.caption2.weight(.medium))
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
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                            .surfaceCard(cornerRadius: 16, padding: 14)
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
        .onChange(of: appState.refreshGeneration) { _, _ in
            Task { await viewModel.load(using: appState.dataProvider) }
        }
    }

    private func statRow(color: Color, label: String, value: String) -> some View {
        HStack {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(.primary)
        }
    }
}
