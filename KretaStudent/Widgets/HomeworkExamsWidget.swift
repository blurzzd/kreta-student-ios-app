import SwiftUI
import WidgetKit

struct HomeworkExamsWidget: Widget {
    let kind: String = "KretaHomeworkExamsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: KretaTimelineProvider()) { entry in
            HomeworkExamsWidgetView(entry: entry)
                .widgetURL(KretaWidgetConstants.homeworkURL)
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
            ? "Homework & Exams"
            : "Házi feladatok és dolgozatok"
    }

    private var widgetDescription: String {
        WidgetCopy.isEnglish(WidgetSnapshotStore.shared.resolvedLanguageCode())
            ? "Never miss a deadline with upcoming assignments and announced tests on your Home Screen."
            : "Kövesd a közelgő házi feladatokat és bejelentett dolgozatokat a főképernyőn."
    }
}

private struct HomeworkExamsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KretaWidgetEntry

    private var lang: String { entry.effectiveLanguage }

    var body: some View {
        if let snap = entry.snapshot {
            let hasWork = !snap.upcomingHomework.isEmpty || !snap.upcomingExams.isEmpty
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(WidgetCopy.homeworkTitle(lang))
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    if hasWork {
                        Text("\(snap.upcomingHomework.count + snap.upcomingExams.count)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.14), in: Capsule())
                    }
                }

                if !hasWork {
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.green)
                        Text(WidgetCopy.allCaughtUp(lang))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                } else if family == .systemSmall {
                    smallContent(snap)
                } else {
                    mediumContent(snap)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "checklist")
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

    @ViewBuilder
    private func smallContent(_ snap: WidgetSnapshot) -> some View {
        if let exam = snap.upcomingExams.first {
            Spacer(minLength: 0)
            Text(WidgetCopy.examBadge(lang).uppercased())
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(.purple)
            Text(exam.subject)
                .font(.headline.weight(.bold))
                .lineLimit(1)
            Text(exam.title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer(minLength: 0)
            if let d = exam.date {
                let days = WidgetScheduleResolver.daysUntil(d, from: entry.date)
                Text(WidgetCopy.countdownBadge(lang, days: days))
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .foregroundStyle(.purple)
                    .background(Color.purple.opacity(0.14), in: Capsule())
            }
        } else if let hw = snap.upcomingHomework.first {
            let accent = WidgetPalette.subjectAccent(for: hw.subject)
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                Circle().fill(accent).frame(width: 6, height: 6)
                Text(hw.subject)
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
            }
            Text(hw.text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)
            Spacer(minLength: 0)
            if let d = hw.deadline {
                let days = WidgetScheduleResolver.daysUntil(d, from: entry.date)
                Text(WidgetCopy.countdownBadge(lang, days: days))
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .foregroundStyle(days <= 1 ? .orange : accent)
                    .background((days <= 1 ? Color.orange : accent).opacity(0.14), in: Capsule())
            }
        }
    }

    private func mediumContent(_ snap: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(snap.upcomingExams.prefix(1)) { exam in
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(.purple)
                        .frame(width: 3.5, height: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(exam.subject) • \(WidgetCopy.examBadge(lang))")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.purple)
                            .lineLimit(1)
                        Text(exam.title)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if let d = exam.date {
                        let days = WidgetScheduleResolver.daysUntil(d, from: entry.date)
                        Text(WidgetCopy.countdownBadge(lang, days: days))
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .foregroundStyle(.purple)
                            .background(Color.purple.opacity(0.14), in: Capsule())
                    }
                }
            }

            ForEach(snap.upcomingHomework.prefix(snap.upcomingExams.isEmpty ? 3 : 2)) { hw in
                let accent = WidgetPalette.subjectAccent(for: hw.subject)
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(accent)
                        .frame(width: 3.5, height: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(hw.subject)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Text(hw.text)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if let d = hw.deadline {
                        let days = WidgetScheduleResolver.daysUntil(d, from: entry.date)
                        Text(WidgetCopy.countdownBadge(lang, days: days))
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .foregroundStyle(days <= 1 ? .orange : .secondary)
                            .background((days <= 1 ? Color.orange : Color.primary).opacity(0.10), in: Capsule())
                    }
                }
            }

            Spacer(minLength: 0)
        }
    }
}
