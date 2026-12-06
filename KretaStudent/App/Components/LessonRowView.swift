import SwiftUI

/// Refined timeline-style lesson card with period rail, color capsule, live pulse, and subtle badges.
public struct LessonRowView: View {
    @EnvironmentObject private var l10n: LocalizationManager
    public let lesson: TimetableLesson
    public var now: Date = Date()
    public var isHero: Bool = false

    public init(lesson: TimetableLesson, now: Date = Date(), isHero: Bool = false) {
        self.lesson = lesson
        self.now = now
        self.isHero = isHero
    }

    public var body: some View {
        let accent = lesson.state == .cancelled ? Color.secondary : AppTheme.subjectAccent(for: lesson.displaySubject)
        let isLive = lesson.isOngoing(at: now)
        let isPast = (lesson.endDate ?? .distantFuture) < now && !isLive

        HStack(alignment: .top, spacing: 14) {
            // Left Time & Period Rail
            VStack(alignment: .trailing, spacing: 3) {
                if let start = lesson.startDate {
                    Text(KretaDateParser.timeString(from: start, locale: l10n.locale))
                        .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(lesson.state == .cancelled || isPast ? .secondary : .primary)
                }
                if let end = lesson.endDate {
                    Text(KretaDateParser.timeString(from: end, locale: l10n.locale))
                        .font(.system(size: 12, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
                if let period = lesson.periodNumber {
                    Text("\(period).")
                        .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(accent.opacity(0.11), in: Capsule())
                        .padding(.top, 2)
                }
            }
            .frame(width: 48, alignment: .trailing)

            // Vertical Subject Capsule
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(isLive ? Color.green : accent)
                .frame(width: 4)
                .padding(.vertical, 2)

            // Main Content
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 6) {
                    if isLive {
                        PulsingDotView(color: .green)
                    }
                    Text(lesson.displaySubject)
                        .font(.system(size: isHero ? 17 : 15.5, weight: .semibold))
                        .strikethrough(lesson.state == .cancelled)
                        .foregroundStyle(lesson.state == .cancelled ? .secondary : .primary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if isLive, let end = lesson.endDate {
                        let mins = KretaDateParser.minutesBetween(from: now, to: end)
                        Text(l10n.t("dashboard.minutesLeft", mins))
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(.green)
                    } else if isHero, let start = lesson.startDate, start > now {
                        let mins = KretaDateParser.minutesBetween(from: now, to: start)
                        if mins <= 180 {
                            Text(l10n.t("dashboard.startsInMinutes", mins))
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(accent)
                        }
                    }
                }

                // Room & Teacher Row
                HStack(spacing: 10) {
                    if let room = lesson.classroom, !room.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.caption2)
                                .foregroundStyle(accent.opacity(0.85))
                            Text(room)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                    }
                    if let teacher = lesson.teacherName, !teacher.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "person.fill")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                            Text(teacher)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                    }
                }

                if let topic = lesson.cleanTopic {
                    Text(topic)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(isHero ? 2 : 1)
                        .padding(.top, 1)
                }

                // Semantic Badges
                let hasBadges = isLive || lesson.state == .cancelled || lesson.isSubstituted || lesson.hasHomework || lesson.hasAnnouncedExam || lesson.isOnline
                if hasBadges {
                    HStack(spacing: 6) {
                        if isLive {
                            StatusPill(l10n.t("timetable.status.live"), tint: .green)
                        }
                        if lesson.state == .cancelled {
                            StatusPill(l10n.t("timetable.status.cancelled"), tint: .red, icon: "xmark")
                        }
                        if lesson.isSubstituted {
                            StatusPill(l10n.t("timetable.status.substituted"), tint: .orange, icon: "arrow.triangle.2.circlepath")
                        }
                        if lesson.hasHomework {
                            StatusPill(l10n.t("timetable.badge.homework"), tint: .blue, icon: "book.closed.fill")
                        }
                        if lesson.hasAnnouncedExam {
                            StatusPill(l10n.t("timetable.badge.exam"), tint: .purple, icon: "pencil.and.list.clipboard")
                        }
                        if lesson.isOnline {
                            StatusPill(l10n.t("timetable.status.online"), tint: .teal, icon: "video.fill")
                        }
                    }
                    .padding(.top, 3)
                }

                if isLive {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.green.opacity(0.16))
                                .frame(height: 5)
                            Capsule()
                                .fill(Color.green)
                                .frame(width: geo.size.width * lesson.progress(at: now), height: 5)
                        }
                    }
                    .frame(height: 5)
                    .padding(.top, 4)
                }
            }
        }
        .opacity(isPast && !isHero ? 0.72 : 1.0)
        .surfaceCard(
            cornerRadius: isHero ? 20 : 16,
            padding: isHero ? 16 : 13,
            tint: isLive ? .green : (isHero ? accent : nil)
        )
    }
}
