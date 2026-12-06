import SwiftUI
import Charts

public struct GradesView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    @StateObject private var viewModel = GradesViewModel()

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                    if let error = viewModel.error {
                        ErrorBannerView(message: error.localizedMessage(using: l10n)) {
                            Task { await viewModel.load(using: appState.dataProvider) }
                        }
                    }

                    // Overall GPA Summary Card
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(l10n.t("grades.overallAverage"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            if let avg = viewModel.overallAverage {
                                Text(String(format: "%.2f", avg))
                                    .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(AppTheme.gradeColor(for: avg))
                            } else {
                                Text(l10n.t("grades.overallAverageNA"))
                                    .font(.headline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if !viewModel.subjects.isEmpty {
                            StatusPill(l10n.t("grades.subjectsCount", viewModel.subjects.count), tint: .accentColor)
                        }
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))

                    // Grade Trend Chart (Swift Charts)
                    let trend = viewModel.overallTrend
                    if trend.count >= 2 {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(l10n.t("grades.trendTitle"))
                            Chart(trend) { point in
                                AreaMark(
                                    x: .value("Date", point.date),
                                    yStart: .value("Min", 1.0),
                                    yEnd: .value("Avg", point.value)
                                )
                                .foregroundStyle(Color.accentColor.opacity(0.12))
                                .interpolationMethod(.catmullRom)

                                LineMark(
                                    x: .value("Date", point.date),
                                    y: .value("Avg", point.value)
                                )
                                .foregroundStyle(Color.accentColor)
                                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                .interpolationMethod(.catmullRom)

                                PointMark(
                                    x: .value("Date", point.date),
                                    y: .value("Avg", point.value)
                                )
                                .foregroundStyle(Color.accentColor)
                                .symbolSize(24)
                            }
                            .chartYScale(domain: 1.0...5.0)
                            .chartYAxis {
                                AxisMarks(values: [1, 2, 3, 4, 5])
                            }
                            .frame(height: 165)
                            .padding(14)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
                        }
                    }

                    // Subject Grouping
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(l10n.t("grades.subjectsTitle"))

                        if viewModel.isLoading && viewModel.subjects.isEmpty {
                            ProgressView(l10n.t("common.loading"))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 32)
                        } else if viewModel.subjects.isEmpty {
                            EmptyStateCard(icon: "chart.bar.doc.horizontal", message: l10n.t("grades.empty"))
                        } else {
                            VStack(spacing: 0) {
                                ForEach(viewModel.subjects) { subject in
                                    let evals = viewModel.evaluations(for: subject)
                                    let computedAvg = subject.average ?? GradeCalculator.weightedAverage(for: evals)
                                    NavigationLink {
                                        SubjectGradesDetailView(subject: subject, evaluations: evals)
                                    } label: {
                                        HStack(spacing: 12) {
                                            Circle()
                                                .fill(AppTheme.subjectAccent(for: subject.subjectName))
                                                .frame(width: 9, height: 9)

                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(subject.subjectName)
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                                if let classAvg = subject.classAverage {
                                                    Text(l10n.t("grades.classAverageFormat", classAvg))
                                                        .font(.caption)
                                                        .foregroundStyle(.secondary)
                                                }
                                            }
                                            Spacer()
                                            if let avg = computedAvg, subject.isAverageVisible {
                                                Text(String(format: "%.2f", avg))
                                                    .font(.headline.weight(.bold).monospacedDigit())
                                                    .foregroundStyle(AppTheme.gradeColor(for: avg))
                                            } else {
                                                Text("—")
                                                    .font(.headline)
                                                    .foregroundStyle(.tertiary)
                                            }
                                            Image(systemName: "chevron.right")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(.tertiary)
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 13)
                                    }
                                    if subject.id != viewModel.subjects.last?.id {
                                        Divider().padding(.leading, 35)
                                    }
                                }
                            }
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius, style: .continuous))
                        }
                    }
                }
                .padding(AppTheme.contentPadding)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(l10n.t("grades.title"))
            .refreshable {
                await viewModel.load(using: appState.dataProvider)
            }
            .task {
                if viewModel.subjects.isEmpty {
                    await viewModel.load(using: appState.dataProvider)
                }
            }
        }
    }
}

public struct SubjectGradesDetailView: View {
    @EnvironmentObject private var l10n: LocalizationManager
    public let subject: SubjectGradeSummary
    public let evaluations: [EvaluationItem]

    public init(subject: SubjectGradeSummary, evaluations: [EvaluationItem]) {
        self.subject = subject
        self.evaluations = evaluations
    }

    public var body: some View {
        let computedAvg = subject.average ?? GradeCalculator.weightedAverage(for: evaluations)
        let trend = GradeCalculator.cumulativeTrend(for: evaluations)

        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l10n.t("grades.detail.yourAverage"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(computedAvg.map { String(format: "%.2f", $0) } ?? "—")
                            .font(.title.weight(.bold).monospacedDigit())
                            .foregroundStyle(AppTheme.gradeColor(for: computedAvg))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(l10n.t("grades.detail.classAverage"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(subject.classAverage.map { String(format: "%.2f", $0) } ?? "—")
                            .font(.title.weight(.bold).monospacedDigit())
                            .foregroundStyle(.primary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                if trend.count >= 2 {
                    Chart(trend) { point in
                        LineMark(x: .value("Date", point.date), y: .value("Avg", point.value))
                            .foregroundStyle(AppTheme.subjectAccent(for: subject.subjectName))
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        PointMark(x: .value("Date", point.date), y: .value("Avg", point.value))
                            .foregroundStyle(AppTheme.subjectAccent(for: subject.subjectName))
                    }
                    .chartYScale(domain: 1.0...5.0)
                    .frame(height: 140)
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(l10n.t("grades.detail.evaluations"))
                    if evaluations.isEmpty {
                        EmptyStateCard(icon: "doc.text", message: l10n.t("grades.detail.noEvaluations"))
                    } else {
                        VStack(spacing: 8) {
                            ForEach(evaluations) { item in
                                HStack(alignment: .top, spacing: 12) {
                                    GradeBadge(text: item.shortBadgeText, numericValue: item.numericGrade)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.topic ?? item.modeName ?? item.typeName ?? "—")
                                            .font(.subheadline.weight(.semibold))
                                        HStack(spacing: 8) {
                                            if let mode = item.modeName {
                                                Text(mode)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                            if let weight = item.weightPercent {
                                                StatusPill(l10n.t("common.weightFormat", weight), tint: weight >= 200 ? .purple : .secondary)
                                            }
                                        }
                                        HStack {
                                            if let teacher = item.teacherName {
                                                Text(teacher)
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
                                }
                                .padding(12)
                                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }
                    }
                }
            }
            .padding(AppTheme.contentPadding)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(subject.subjectName)
        .navigationBarTitleDisplayMode(.inline)
    }
}
