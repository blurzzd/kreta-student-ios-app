import SwiftUI

public struct LessonRowView: View {
    @EnvironmentObject private var l10n: LocalizationManager
    public let lesson: TimetableLesson
    public var now: Date = Date()

    public init(lesson: TimetableLesson, now: Date = Date()) {
        self.lesson = lesson
        self.now = now
    }

    public var body: some View {
        let accent = lesson.state == .cancelled ? Color.secondary : AppTheme.subjectAccent(for: lesson.displaySubject)
        let isLive = lesson.isOngoing(at: now)

        HStack(alignment: .top, spacing: 12) {
            // Period + Time column
            VStack(alignment: .trailing, spacing: 2) {
                if let start = lesson.startDate {
                    Text(KretaDateParser.timeString(from: start, locale: l10n.locale))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(lesson.state == .cancelled ? .secondary : .primary)
                }
                if let end = lesson.endDate {
                    Text(KretaDateParser.timeString(from: end, locale: l10n.locale))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 48, alignment: .trailing)

            // Accent indicator bar
            RoundedRectangle(cornerRadius: 2)
                .fill(accent)
                .frame(width: 3.5)
                .padding(.vertical, 2)

            // Lesson info
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(lesson.displaySubject)
                        .font(.subheadline.weight(.semibold))
                        .strikethrough(lesson.state == .cancelled)
                        .foregroundStyle(lesson.state == .cancelled ? .secondary : .primary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if let period = lesson.periodNumber {
                        Text(l10n.t("common.periodFormat", period))
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 8) {
                    if let room = lesson.classroom, !room.isEmpty {
                        Label(room, systemImage: "mappin.and.ellipse")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if let teacher = lesson.teacherName, !teacher.isEmpty {
                        Text(teacher)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                if let topic = lesson.cleanTopic {
                    Text(topic)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                // Badges row
                let hasBadges = isLive || lesson.state == .cancelled || lesson.isSubstituted || lesson.hasHomework || lesson.hasAnnouncedExam || lesson.isOnline
                if hasBadges {
                    HStack(spacing: 6) {
                        if isLive {
                            StatusPill(l10n.t("timetable.status.live"), tint: .green, icon: "dot.radiowaves.left.and.right")
                        }
                        if lesson.state == .cancelled {
                            StatusPill(l10n.t("timetable.status.cancelled"), tint: .red)
                        }
                        if lesson.isSubstituted {
                            StatusPill(l10n.t("timetable.status.substituted"), tint: .orange)
                        }
                        if lesson.hasHomework {
                            StatusPill(l10n.t("timetable.badge.homework"), tint: .blue, icon: "book.closed")
                        }
                        if lesson.hasAnnouncedExam {
                            StatusPill(l10n.t("timetable.badge.exam"), tint: .purple, icon: "pencil.and.list.clipboard")
                        }
                        if lesson.isOnline {
                            StatusPill(l10n.t("timetable.status.online"), tint: .teal, icon: "video")
                        }
                    }
                    .padding(.top, 2)
                }

                if isLive {
                    ProgressView(value: lesson.progress(at: now))
                        .tint(.green)
                        .padding(.top, 4)
                }
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(
            isLive
                ? Color.green.opacity(0.08)
                : Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
    }
}
