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
                            Label(l10n.t("tab.dashboard"), systemImage: "square.grid.2x2.fill")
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
                            Label(l10n.t("tab.more"), systemImage: "ellipsis.circle.fill")
                        }
                        .tag(AppTab.more)
                }
            } else {
                LoginView()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: appState.isAuthenticated)
        .onOpenURL { url in
            guard url.scheme?.lowercased() == "kretastudent",
                  let host = url.host?.lowercased() else { return }
            switch host {
            case "timetable": selectedTab = .timetable
            case "grades": selectedTab = .grades
            case "homework": selectedTab = .homework
            case "more": selectedTab = .more
            default: selectedTab = .dashboard
            }
        }
        .sheet(isPresented: $appState.showReauthSheet) {
            if let institute = appState.currentInstituteItem {
                WebOIDCLoginView(institute: institute) { portalCookies, bffCookies in
                    Task {
                        await appState.activateLiveSession(
                            institute: institute,
                            portalCookies: portalCookies,
                            bffCookies: bffCookies
                        )
                    }
                }
            }
        }
    }
}

private struct MoreHubView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager
    @State private var studentName: String = ""

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    // Student Hub Identity Banner
                    NavigationLink {
                        ProfileView()
                    } label: {
                        HStack(spacing: 14) {
                            AvatarMonogramView(name: studentName.isEmpty ? "K" : studentName, size: 54)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(studentName.isEmpty ? l10n.t("profile.student") : studentName)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text(appState.session?.instituteName ?? "")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.tertiary)
                        }
                        .surfaceCard(padding: 16)
                    }
                    .buttonStyle(SpringCardButtonStyle())

                    // Academic Tools Group
                    VStack(spacing: 0) {
                        hubRow(
                            destination: AttendanceView(),
                            icon: "clock.badge.exclamationmark.fill",
                            tint: .orange,
                            title: l10n.t("more.attendance")
                        )
                        Divider().padding(.leading, 56)
                        hubRow(
                            destination: AnnouncementsView(),
                            icon: "bell.badge.fill",
                            tint: .purple,
                            title: l10n.t("more.announcements")
                        )
                        Divider().padding(.leading, 56)
                        hubRow(
                            destination: ClassroomView(),
                            icon: "graduationcap.circle.fill",
                            tint: .green,
                            title: l10n.t("classroom.title")
                        )
                    }
                    .surfaceCard(padding: 4)

                    // Account & Preferences Group
                    VStack(spacing: 0) {
                        hubRow(
                            destination: ProfileView(),
                            icon: "person.crop.circle.fill",
                            tint: .blue,
                            title: l10n.t("more.profile")
                        )
                        Divider().padding(.leading, 56)
                        hubRow(
                            destination: SettingsView(),
                            icon: "gearshape.fill",
                            tint: .gray,
                            title: l10n.t("more.settings")
                        )
                    }
                    .surfaceCard(padding: 4)
                }
                .padding(AppTheme.contentPadding)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(l10n.t("more.title"))
            .task(id: appState.refreshGeneration) {
                if let cached = await appState.dataProvider.cachedProfile() {
                    studentName = cached.displayName
                }
                if let profile = try? await appState.dataProvider.loadProfile() {
                    studentName = profile.displayName
                }
            }
        }
    }

    private func hubRow<Destination: View>(
        destination: Destination,
        icon: String,
        tint: Color,
        title: String
    ) -> some View {
        NavigationLink {
            destination
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(tint, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
    }
}
