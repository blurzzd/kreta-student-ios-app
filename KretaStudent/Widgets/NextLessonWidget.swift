import SwiftUI
import WidgetKit

struct NextLessonWidget: Widget {
    let kind: String = "KretaNextLessonWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: KretaTimelineProvider()) { entry in
            NextLessonWidgetView(entry: entry)
                .widgetURL(KretaWidgetConstants.timetableURL)
                .containerBackground(for: .widget) {
                    Color(.secondarySystemGroupedBackground)
                }
        }
        .configurationDisplayName(widgetDisplayName)
        .description(widgetDescription)
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryRectangular,
            .accessoryInline,
            .accessoryCircular
        ])
    }

    private var widgetDisplayName: String {
        WidgetCopy.isEnglish(WidgetSnapshotStore.shared.resolvedLanguageCode())
            ? "Timetable & Next Lesson"
            : "Órarend és következő óra"
    }

    private var widgetDescription: String {
        WidgetCopy.isEnglish(WidgetSnapshotStore.shared.resolvedLanguageCode())
            ? "See your current or next class, room, and daily schedule right on your Home or Lock Screen."
            : "Kövesd az aktuális vagy következő órát, a termet és a napi órarendet a főképernyőn vagy zárolási képernyőn."
    }
}

private struct NextLessonWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KretaWidgetEntry

    private var lang: String { entry.effectiveLanguage }
    private var lessons: [WidgetLesson] { entry.snapshot?.lessons ?? [] }
    private var current: WidgetLesson? { WidgetScheduleResolver.currentLesson(in: lessons, at: entry.date) }
    private var next: WidgetLesson? { WidgetScheduleResolver.nextLesson(in: lessons, at: entry.date) }
    private var spotlight: WidgetLesson? { current ?? next }

    var body: some View {
        switch family {
        case .accessoryInline:
            inlineLockView
        case .accessoryCircular:
            circularLockView
        case .accessoryRectangular:
            rectangularLockView
        case .systemSmall:
            smallView
        case .systemMedium:
            mediumView
        case .systemLarge:
            largeView
        default:
            smallView
        }
    }

    // MARK: - Lock Screen Widgets

    @ViewBuilder
    private var inlineLockView: some View {
        if let lesson = spotlight {
            let time = WidgetScheduleResolver.timeString(lesson.startDate)
            if let room = lesson.classroom, !room.isEmpty {
                Label("\(time) \(lesson.subject) • \(room)", systemImage: "graduationcap.fill")
            } else {
                Label("\(time) \(lesson.subject)", systemImage: "graduationcap.fill")
            }
        } else {
            Label(WidgetCopy.noMoreLessons(lang), systemImage: "checkmark.circle")
        }
    }

    @ViewBuilder
    private var circularLockView: some View {
        if let lesson = spotlight {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    if let period = lesson.periodNumber {
                        Text("\(period).")
                            .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                    }
                    Text(String(lesson.subject.prefix(3)).uppercased())
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    Text(WidgetScheduleResolver.timeString(lesson.startDate))
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .opacity(0.85)
                }
            }
        } else {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "checkmark")
                    .font(.headline.weight(.bold))
            }
        }
    }

    @ViewBuilder
    private var rectangularLockView: some View {
        if let lesson = spotlight {
            let isLive = current?.id == lesson.id
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(isLive ? WidgetCopy.liveNow(lang) : WidgetCopy.nextUp(lang))
                        .font(.caption2.weight(.bold))
                        .opacity(0.8)
                    Spacer()
                    Text("\(WidgetScheduleResolver.timeString(lesson.startDate))–\(WidgetScheduleResolver.timeString(lesson.endDate))")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .opacity(0.85)
                }
                Text(lesson.subject)
                    .font(.headline.weight(.bold))
                    .lineLimit(1)
                if let room = lesson.classroom, !room.isEmpty {
                    Label(room, systemImage: "mappin.circle.fill")
                        .font(.caption2)
                        .lineLimit(1)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text("KRÉTA")
                    .font(.caption2.weight(.bold))
                    .opacity(0.75)
                Text(entry.snapshot == nil ? WidgetCopy.openAppToSync(lang) : WidgetCopy.noMoreLessons(lang))
                    .font(.footnote.weight(.semibold))
                    .lineLimit(2)
            }
        }
    }

    // MARK: - Small Home Screen Widget

    @ViewBuilder
    private var smallView: some View {
        if let lesson = spotlight {
            let isLive = current?.id == lesson.id
            let accent = isLive ? Color.green : WidgetPalette.subjectAccent(for: lesson.subject)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(accent)
                        .frame(width: 7, height: 7)
                    Text(isLive ? WidgetCopy.liveNow(lang) : WidgetCopy.nextUp(lang))
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(accent)
                    Spacer()
                    if let period = lesson.periodNumber {
                        Text("\(period).")
                            .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(accent.opacity(0.14), in: Capsule())
                    }
                }

                Spacer(minLength: 2)

                Text(lesson.subject)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)

                if let room = lesson.classroom, !room.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "mappin.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(accent)
                        Text(room)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 2)

                if isLive {
                    let minsLeft = WidgetScheduleResolver.minutesBetween(entry.date, lesson.endDate)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(WidgetCopy.minutesLeft(lang, minsLeft))
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(.green)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.green.opacity(0.18)).frame(height: 4)
                                Capsule().fill(Color.green).frame(width: max(4, geo.size.width * lesson.progress(at: entry.date)), height: 4)
                            }
                        }
                        .frame(height: 4)
                    }
                } else {
                    HStack {
                        Text("\(WidgetScheduleResolver.timeString(lesson.startDate)) – \(WidgetScheduleResolver.timeString(lesson.endDate))")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            emptyStateView
        }
    }

    // MARK: - Medium Home Screen Widget

    @ViewBuilder
    private var mediumView: some View {
        let dayResult = WidgetScheduleResolver.spotlightDayLessons(in: lessons, at: entry.date)
        let upcoming = dayResult.lessons.filter { $0.endDate > entry.date }
        let displayedList = upcoming.isEmpty ? Array(dayResult.lessons.prefix(3)) : Array(upcoming.prefix(3))

        if let hero = spotlight {
            let isLive = current?.id == hero.id
            let accent = isLive ? Color.green : WidgetPalette.subjectAccent(for: hero.subject)
            let secondaryList = displayedList.filter { $0.id != hero.id }.prefix(3)

            HStack(spacing: 14) {
                // Left Hero Focus Lesson
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Circle().fill(accent).frame(width: 7, height: 7)
                        Text(isLive ? WidgetCopy.liveNow(lang) : WidgetCopy.nextUp(lang))
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.6)
                            .foregroundStyle(accent)
                        Spacer()
                        if let period = hero.periodNumber {
                            Text("\(period).")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(accent)
                        }
                    }

                    Text(hero.subject)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)

                    if let room = hero.classroom, !room.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.caption2)
                                .foregroundStyle(accent)
                            Text(room)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 2)

                    Text("\(WidgetScheduleResolver.timeString(hero.startDate)) – \(WidgetScheduleResolver.timeString(hero.endDate))")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(isLive ? .green : .secondary)

                    if isLive {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.green.opacity(0.18)).frame(height: 4)
                                Capsule().fill(Color.green).frame(width: max(4, geo.size.width * hero.progress(at: entry.date)), height: 4)
                            }
                        }
                        .frame(height: 4)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                Divider()

                // Right Upcoming Timeline
                VStack(alignment: .leading, spacing: 7) {
                    Text(dayResult.isToday ? WidgetCopy.todaySchedule(lang) : WidgetCopy.upcomingSchedule(lang))
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(.secondary)

                    if secondaryList.isEmpty {
                        Spacer()
                        Text(WidgetCopy.noMoreLessons(lang))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    } else {
                        ForEach(Array(secondaryList)) { item in
                            compactLessonRow(item)
                        }
                        Spacer(minLength: 0)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        } else {
            emptyStateView
        }
    }

    // MARK: - Large Home Screen Widget

    @ViewBuilder
    private var largeView: some View {
        let dayResult = WidgetScheduleResolver.spotlightDayLessons(in: lessons, at: entry.date)
        if dayResult.lessons.isEmpty {
            emptyStateView
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(dayResult.isToday ? WidgetCopy.todaySchedule(lang) : WidgetCopy.upcomingSchedule(lang))
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let name = entry.snapshot?.studentFirstName, !name.isEmpty {
                        Text(name)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }

                ForEach(dayResult.lessons.prefix(6)) { item in
                    let isLive = item.isOngoing(at: entry.date)
                    let accent = isLive ? Color.green : WidgetPalette.subjectAccent(for: item.subject)
                    HStack(spacing: 10) {
                        Text(WidgetScheduleResolver.timeString(item.startDate))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(isLive ? .green : .secondary)
                            .frame(width: 40, alignment: .trailing)

                        RoundedRectangle(cornerRadius: 2)
                            .fill(item.isCancelled ? Color.secondary.opacity(0.4) : accent)
                            .frame(width: 3.5, height: 28)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.subject)
                                .font(.subheadline.weight(.semibold))
                                .strikethrough(item.isCancelled)
                                .foregroundStyle(item.isCancelled ? .secondary : .primary)
                                .lineLimit(1)
                            HStack(spacing: 6) {
                                if let room = item.classroom, !room.isEmpty {
                                    Text(room)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                if item.hasExam {
                                    Text(WidgetCopy.examBadge(lang))
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundStyle(.purple)
                                }
                            }
                        }

                        Spacer()

                        if let period = item.periodNumber {
                            Text("\(period).")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.vertical, 2)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func compactLessonRow(_ item: WidgetLesson) -> some View {
        let accent = WidgetPalette.subjectAccent(for: item.subject)
        return HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(accent)
                .frame(width: 3, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.subject)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(WidgetScheduleResolver.timeString(item.startDate))
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                    if let room = item.classroom, !room.isEmpty {
                        Text("• \(room)")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    private var emptyStateView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: entry.snapshot == nil ? "graduationcap.fill" : "calendar.badge.checkmark")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
            Spacer()
            Text(entry.snapshot == nil ? WidgetCopy.openAppToSync(lang) : WidgetCopy.noMoreLessons(lang))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
