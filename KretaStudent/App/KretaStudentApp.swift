import SwiftUI

public enum AppTab: Hashable {
    case dashboard
    case timetable
    case grades
    case homework
    case more
}

@main
public struct KretaStudentApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var l10n = LocalizationManager()
    @StateObject private var homeworkStore = LocalHomeworkStore()

    public init() {}

    public var body: some Scene {
        WindowGroup {
            RootContainerView()
                .environmentObject(appState)
                .environmentObject(l10n)
                .environmentObject(homeworkStore)
                .environment(\.locale, l10n.locale)
                .preferredColorScheme(appState.appearance.colorScheme)
        }
    }
}

private struct RootContainerView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager
    @State private var selectedTab: AppTab = .dashboard

    var body: some View {
        Group {
            if appState.isAuthenticated {
                TabView(selection: $selectedTab) {
                    DashboardView(selectedTab: $selectedTab)
                        .tabItem {
                            Label(l10n.t("tab.dashboard"), systemImage: "square.grid.2x2")
                        }
                        .tag(AppTab.dashboard)

                    TimetableView()
                        .tabItem {
                            Label(l10n.t("tab.timetable"), systemImage: "calendar")
                        }
                        .tag(AppTab.timetable)

                    GradesView()
                        .tabItem {
                            Label(l10n.t("tab.grades"), systemImage: "chart.line.uptrend.xyaxis")
                        }
                        .tag(AppTab.grades)

                    HomeworkView()
                        .tabItem {
                            Label(l10n.t("tab.homework"), systemImage: "checklist")
                        }
                        .tag(AppTab.homework)

                    MoreHubView()
                        .tabItem {
                            Label(l10n.t("tab.more"), systemImage: "ellipsis.circle")
                        }
                        .tag(AppTab.more)
                }
            } else {
                LoginView()
            }
        }
        .animation(.easeInOut(duration: 0.2), value: appState.isAuthenticated)
    }
}

private struct MoreHubView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        AttendanceView()
                    } label: {
                        Label(l10n.t("more.attendance"), systemImage: "clock.badge.exclamationmark")
                    }

                    NavigationLink {
                        AnnouncementsView()
                    } label: {
                        Label(l10n.t("more.announcements"), systemImage: "bell.badge")
                    }
                }

                Section {
                    NavigationLink {
                        ProfileView()
                    } label: {
                        Label(l10n.t("more.profile"), systemImage: "person.crop.circle")
                    }

                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label(l10n.t("more.settings"), systemImage: "gearshape")
                    }
                }
            }
            .navigationTitle(l10n.t("more.title"))
        }
    }
}
