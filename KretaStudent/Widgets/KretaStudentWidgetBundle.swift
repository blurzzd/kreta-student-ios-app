import SwiftUI
import WidgetKit

@main
struct KretaStudentWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextLessonWidget()
        StudentOverviewWidget()
        HomeworkExamsWidget()
    }
}

struct KretaWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    let languageCode: String

    var effectiveLanguage: String {
        snapshot?.languageCode ?? languageCode
    }
}

struct KretaTimelineProvider: TimelineProvider {
    private let store = WidgetSnapshotStore.shared

    func placeholder(in context: Context) -> KretaWidgetEntry {
        let lang = store.resolvedLanguageCode()
        return KretaWidgetEntry(
            date: Date(),
            snapshot: .previewSample(languageCode: lang),
            languageCode: lang
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (KretaWidgetEntry) -> Void) {
        let lang = store.resolvedLanguageCode()
        let snap = store.load() ?? (context.isPreview ? .previewSample(languageCode: lang) : nil)
        completion(KretaWidgetEntry(date: Date(), snapshot: snap, languageCode: lang))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<KretaWidgetEntry>) -> Void) {
        let now = Date()
        let lang = store.resolvedLanguageCode()
        let snap = store.load()

        if let snap, !snap.lessons.isEmpty {
            let refreshDates = WidgetScheduleResolver.timelineDates(for: snap.lessons, startingAt: now)
            let entries = refreshDates.map { date in
                KretaWidgetEntry(date: date, snapshot: snap, languageCode: snap.languageCode)
            }
            let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
            completion(Timeline(entries: entries, policy: .after(nextRefresh)))
        } else {
            let entry = KretaWidgetEntry(date: now, snapshot: snap, languageCode: lang)
            let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }
}
