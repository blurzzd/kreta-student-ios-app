import SwiftUI
import Charts

public struct GradesView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    @StateObject private var viewModel = GradesViewModel()

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                    if let error = viewModel.error {
                        ErrorBannerView(message: error.localizedMessage(using: l10n)) {
                            Task { await viewModel.load(using: appState.dataProvider) }
                        }
                    }

                    // Hero GPA Ring Card
                    gpaHeroCard

                    // Gradient Trend Chart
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
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [Color.accentColor.opacity(0.24), Color.accentColor.opacity(0.01)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .interpolationMethod(.catmullRom)

                                LineMark(
                                    x: .value("Date", point.date),
                                    y: .value("Avg", point.value)
                                )
                                .foregroundStyle(Color.accentColor)
                                .lineStyle(StrokeStyle(lineWidth: 2.8, lineCap: .round))
                                .interpolationMethod(.catmullRom)

                                PointMark(
                                    x: .value("Date", point.date),
                                    y: .value("Avg", point.value)
                                )
                                .foregroundStyle(Color.accentColor)
                                .symbolSize(34)
                            }
                            .chartYScale(domain: 1.0...5.0)
                            .chartYAxis {
                                AxisMarks(values: [1, 2, 3, 4, 5]) { _ in
                                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [4, 4]))
                                        .foregroundStyle(Color.primary.opacity(0.12))
                                    AxisValueLabel()
                                        .font(.caption2.monospacedDigit())
                                }
                            }
                            .frame(height: 175)
                            .surfaceCard(padding: 16)
                        }
                    }

                    // Subject Performance Cards
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(l10n.t("grades.subjectsTitle"))

                        if viewModel.isLoading && viewModel.subjects.isEmpty {
                            VStack(spacing: 10) {
                                SkeletonCardView(height: 82)
                                SkeletonCardView(height: 82)
                                SkeletonCardView(height: 82)
                            }
                        } else if viewModel.subjects.isEmpty {
                            EmptyStateCard(icon: "chart.bar.doc.horizontal", message: l10n.t("grades.empty"))
                        } else {
                            VStack(spacing: 10) {
                                ForEach(viewModel.subjects) { subject in
                                    let evals = viewModel.evaluations(for: subject)
                                    let computedAvg = subject.average ?? GradeCalculator.weightedAverage(for: evals)
                                    let accent = AppTheme.subjectAccent(for: subject.subjectName)

                                    NavigationLink {
                                        SubjectGradesDetailView(subject: subject, evaluations: evals)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 10) {
                                            HStack(alignment: .center, spacing: 10) {
                                                Circle()
                                                    .fill(accent)
                                                    .frame(width: 10, height: 10)

                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(subject.subjectName)
                                                        .font(.subheadline.weight(.semibold))
                                                        .foregroundStyle(.primary)
                                                        .lineLimit(1)
                                                    if let classAvg = subject.classAverage, let myAvg = computedAvg {
                                                        Text(deltaText(myAverage: myAvg, classAverage: classAvg))
                                                            .font(.caption2.weight(.medium))
                                                            .foregroundStyle(myAvg >= classAvg ? Color.green : Color.orange)
                                                    } else if let classAvg = subject.classAverage {
                                                        Text(l10n.t("grades.classAverageFormat", classAvg))
                                                            .font(.caption2)
                                                            .foregroundStyle(.secondary)
                                                    }
                                                }

                                                Spacer()

                                                if let avg = computedAvg, subject.isAverageVisible {
                                                    Text(String(format: "%.2f", avg))
                                                        .font(.system(size: 19, weight: .bold, design: .rounded).monospacedDigit())
                                                        .foregroundStyle(AppTheme.gradeColor(for: avg))
                                                } else {
                                                    Text("—")
                                                        .font(.headline)
                                                        .foregroundStyle(.tertiary)
                                                }

                                                Image(systemName: "chevron.right")
                                                    .font(.caption.weight(.bold))
                                                    .foregroundStyle(.tertiary)
                                            }

                                            if let avg = computedAvg, subject.isAverageVisible {
                                                ComparisonProgressBar(
                                                    studentAverage: avg,
                                                    classAverage: subject.classAverage,
                                                    tint: AppTheme.gradeColor(for: avg)
                                                )
                                            }
                                        }
                                        .surfaceCard(cornerRadius: 16, padding: 14)
                                    }
                                    .buttonStyle(SpringCardButtonStyle())
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, AppTheme.contentPadding)
                .padding(.vertical, 12)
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

    private var gpaHeroCard: some View {
        HStack(spacing: 18) {
            if let avg = viewModel.overallAverage {
                RingGaugeView(
                    progress: max(0.05, (avg - 1.0) / 4.0),
                    tint: AppTheme.gradeColor(for: avg),
                    lineWidth: 10,
                    size: 86
                ) {
                    VStack(spacing: 0) {
                        Text(String(format: "%.2f", avg))
                            .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.primary)
                        Text("/ 5.0")
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.t("grades.overallAverage").uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)

                if let avg = viewModel.overallAverage {
                    Text(String(format: "%.2f", avg))
                        .font(.system(size: 32, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(AppTheme.gradeColor(for: avg))
                } else {
                    Text(l10n.t("grades.overallAverageNA"))
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    if !viewModel.subjects.isEmpty {
                        StatusPill(l10n.t("grades.subjectsCount", viewModel.subjects.count), tint: .accentColor)
                    }
                }
            }
            Spacer()
        }
        .surfaceCard(padding: 18, tint: viewModel.overallAverage.map { AppTheme.gradeColor(for: $0) })
    }

    private func deltaText(myAverage: Double, classAverage: Double) -> String {
        let diff = myAverage - classAverage
        if abs(diff) < 0.01 {
            return l10n.t("grades.equalClassAverage")
        } else if diff > 0 {
            return l10n.t("grades.aboveClassAverage", diff)
        } else {
            return l10n.t("grades.belowClassAverage", diff)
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
        let accent = AppTheme.subjectAccent(for: subject.subjectName)

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(l10n.t("grades.detail.yourAverage").uppercased())
                            .font(.caption2.weight(.bold))
                            .tracking(0.6)
                            .foregroundStyle(.secondary)
                        Text(computedAvg.map { String(format: "%.2f", $0) } ?? "—")
                            .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(AppTheme.gradeColor(for: computedAvg))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surfaceCard(cornerRadius: 16, padding: 15, tint: AppTheme.gradeColor(for: computedAvg))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(l10n.t("grades.detail.classAverage").uppercased())
                            .font(.caption2.weight(.bold))
                            .tracking(0.6)
                            .foregroundStyle(.secondary)
                        Text(subject.classAverage.map { String(format: "%.2f", $0) } ?? "—")
                            .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.primary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surfaceCard(cornerRadius: 16, padding: 15)
                }

                if trend.count >= 2 {
                    Chart(trend) { point in
                        AreaMark(
                            x: .value("Date", point.date),
                            yStart: .value("Min", 1.0),
                            yEnd: .value("Avg", point.value)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [accent.opacity(0.24), accent.opacity(0.01)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .interpolationMethod(.catmullRom)

                        LineMark(x: .value("Date", point.date), y: .value("Avg", point.value))
                            .foregroundStyle(accent)
                            .lineStyle(StrokeStyle(lineWidth: 2.6, lineCap: .round))
                            .interpolationMethod(.catmullRom)

                        PointMark(x: .value("Date", point.date), y: .value("Avg", point.value))
                            .foregroundStyle(accent)
                            .symbolSize(34)
                    }
                    .chartYScale(domain: 1.0...5.0)
                    .frame(height: 150)
                    .surfaceCard(padding: 16)
                }

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(l10n.t("grades.detail.evaluations"))
                    if evaluations.isEmpty {
                        EmptyStateCard(icon: "doc.text", message: l10n.t("grades.detail.noEvaluations"))
                    } else {
                        VStack(spacing: 10) {
                            ForEach(evaluations) { item in
                                HStack(alignment: .top, spacing: 14) {
                                    GradeBadge(text: item.shortBadgeText, numericValue: item.numericGrade)
                                    VStack(alignment: .leading, spacing: 5) {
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
                                                Label(teacher, systemImage: "person.fill")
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
            }
            .padding(AppTheme.contentPadding)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(subject.subjectName)
        .navigationBarTitleDisplayMode(.inline)
    }
}
