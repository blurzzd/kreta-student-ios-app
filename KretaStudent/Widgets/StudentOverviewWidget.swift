import SwiftUI
import WidgetKit

struct StudentOverviewWidget: Widget {
    let kind: String = "KretaStudentOverviewWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: KretaTimelineProvider()) { entry in
            StudentOverviewWidgetView(entry: entry)
                .widgetURL(KretaWidgetConstants.gradesURL)
                .containerBackground(for: .widget) {
                    Color(.secondarySystemGroupedBackground)
                }
        }
        .configurationDisplayName(widgetDisplayName)
        .description(widgetDescription)
        .supportedFamilies([.systemSmall, .systemMedium])
    }

    private var widgetDisplayName: String {
        WidgetCopy.isEnglish(WidgetSnapshotStore.shared.resolvedLanguageCode())
            ? "Grades & GPA Glance"
            : "Átlag és jegyek"
    }

    private var widgetDescription: String {
        WidgetCopy.isEnglish(WidgetSnapshotStore.shared.resolvedLanguageCode())
            ? "Track your overall GPA, latest grades, and pending homework at a glance."
            : "Kövesd a tanulmányi átlagodat, a legutóbbi jegyeket és a házi feladatokat."
    }
}

private struct StudentOverviewWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KretaWidgetEntry

    private var lang: String { entry.effectiveLanguage }

    var body: some View {
        if let snap = entry.snapshot {
            switch family {
            case .systemMedium:
                mediumView(snap)
            default:
                smallView(snap)
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                Spacer()
                Text(WidgetCopy.openAppToSync(lang))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func smallView(_ snap: WidgetSnapshot) -> some View {
        let avg = snap.overallAverage
        let tint = WidgetPalette.gradeColor(for: avg)
        let progress = avg.map { min(max(($0 - 1.0) / 4.0, 0.05), 1.0) } ?? 0

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(WidgetCopy.averageLabel(lang))
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(.secondary)
                Spacer()
                if !snap.upcomingHomework.isEmpty {
                    Text(WidgetCopy.homeworkShort(lang, count: snap.upcomingHomework.count))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .stroke(tint.opacity(0.16), lineWidth: 7)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(tint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(avg.map { String(format: "%.2f", $0) } ?? "—")
                        .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                }
                .frame(width: 60, height: 60)

                VStack(alignment: .leading, spacing: 4) {
                    if !snap.recentGrades.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(snap.recentGrades.prefix(3)) { g in
                                let gColor = WidgetPalette.gradeColor(for: g.numericValue)
                                Text(g.badgeText)
                                    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(gColor)
                                    .frame(width: 20, height: 20)
                                    .background(gColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                        }
                        Text(WidgetCopy.recentGrades(lang))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func mediumView(_ snap: WidgetSnapshot) -> some View {
        HStack(spacing: 14) {
            smallView(snap)

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text(WidgetCopy.homeworkTitle(lang))
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(.secondary)

                if snap.upcomingExams.isEmpty && snap.upcomingHomework.isEmpty {
                    Spacer()
                    Label(WidgetCopy.allCaughtUp(lang), systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                    Spacer()
                } else {
                    ForEach(snap.upcomingExams.prefix(1)) { exam in
                        HStack(spacing: 6) {
                            Circle().fill(.purple).frame(width: 6, height: 6)
                            Text(exam.subject)
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                            Spacer()
                            if let d = exam.date {
                                let days = WidgetScheduleResolver.daysUntil(d, from: entry.date)
                                Text(WidgetCopy.countdownBadge(lang, days: days))
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.purple)
                            }
                        }
                    }

                    ForEach(snap.upcomingHomework.prefix(2)) { hw in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(WidgetPalette.subjectAccent(for: hw.subject))
                                .frame(width: 6, height: 6)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(hw.subject)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                Text(hw.text)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if let d = hw.deadline {
                                let days = WidgetScheduleResolver.daysUntil(d, from: entry.date)
                                Text(WidgetCopy.countdownBadge(lang, days: days))
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(days <= 1 ? .orange : .secondary)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
