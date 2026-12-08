import SwiftUI

private enum AnnouncementsFilter: String, CaseIterable, Identifiable {
    case all
    case notes
    case noticeboard
    case inbox
    var id: String { rawValue }
}

public struct AnnouncementsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    @StateObject private var viewModel = AnnouncementsViewModel()
    @State private var filter: AnnouncementsFilter = .all

    public init() {}

    public var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                AnimatedPillPicker(
                    options: AnnouncementsFilter.allCases,
                    selection: $filter,
                    titleProvider: { f in
                        switch f {
                        case .all: return l10n.t("announcements.filter.all")
                        case .notes: return l10n.t("announcements.notes")
                        case .noticeboard: return l10n.t("announcements.noticeboard")
                        case .inbox: return l10n.t("announcements.inbox")
                        }
                    }
                )

                CacheSyncBannerView()

                if let error = viewModel.error, !(error == .sessionExpired && appState.reauthRequired) {
                    ErrorBannerView(message: error.localizedMessage(using: l10n)) {
                        if error == .sessionExpired {
                            appState.presentReauthentication()
                        } else {
                            Task { await viewModel.load(using: appState.dataProvider) }
                        }
                    }
                }

                if filter == .all || filter == .notes {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(l10n.t("announcements.notes"))
                        if viewModel.notes.isEmpty && !viewModel.isLoading {
                            EmptyStateCard(icon: "note.text", message: l10n.t("announcements.emptyNotes"))
                        } else {
                            ForEach(viewModel.notes) { note in
                                HStack(alignment: .top, spacing: 12) {
                                    RoundedRectangle(cornerRadius: 2.5)
                                        .fill(Color.accentColor)
                                        .frame(width: 4)
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            StatusPill(note.typeName, tint: .accentColor)
                                            Spacer()
                                            if let d = note.date {
                                                Text(KretaDateParser.shortDateString(from: d, locale: l10n.locale))
                                                    .font(.caption2.weight(.medium))
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        if let title = note.title, !title.isEmpty {
                                            Text(title)
                                                .font(.subheadline.weight(.semibold))
                                        }
                                        Text(note.cleanBody)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                        if let teacher = note.teacherName {
                                            Label(teacher, systemImage: "person.fill")
                                                .font(.caption2)
                                                .foregroundStyle(.tertiary)
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .surfaceCard(cornerRadius: 16, padding: 14)
                            }
                        }
                    }
                }

                if filter == .all || filter == .noticeboard {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(l10n.t("announcements.noticeboard"))
                        if viewModel.noticeboard.isEmpty && !viewModel.isLoading {
                            EmptyStateCard(icon: "megaphone", message: l10n.t("announcements.emptyNoticeboard"))
                        } else {
                            ForEach(viewModel.noticeboard) { entry in
                                HStack(spacing: 14) {
                                    VStack(spacing: 1) {
                                        Text(entry.month ?? "—")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(Color.accentColor)
                                        Text(entry.day ?? "—")
                                            .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                                            .foregroundStyle(.primary)
                                    }
                                    .frame(width: 46, height: 48)
                                    .background(Color.accentColor.opacity(0.11), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(entry.title)
                                            .font(.subheadline.weight(.semibold))
                                            .fixedSize(horizontal: false, vertical: true)
                                        if let author = entry.authorName {
                                            Text(author)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                }
                                .surfaceCard(cornerRadius: 16, padding: 13)
                            }
                        }
                    }
                }

                if filter == .all || filter == .inbox {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(l10n.t("announcements.inbox"))
                        if viewModel.inbox.isEmpty && !viewModel.isLoading {
                            EmptyStateCard(icon: "tray", message: l10n.t("announcements.emptyInbox"))
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(viewModel.inbox) { msg in
                                    HStack(alignment: .top, spacing: 12) {
                                        AvatarMonogramView(name: msg.senderName, size: 40)
                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 6) {
                                                if !msg.isRead {
                                                    Circle().fill(Color.accentColor).frame(width: 7, height: 7)
                                                }
                                                Text(msg.senderName)
                                                    .font(.subheadline.weight(msg.isRead ? .medium : .bold))
                                                Spacer()
                                                if msg.hasAttachment {
                                                    Image(systemName: "paperclip")
                                                        .font(.caption)
                                                        .foregroundStyle(.secondary)
                                                }
                                                if let d = msg.sentDate {
                                                    Text(KretaDateParser.shortDateString(from: d, locale: l10n.locale))
                                                        .font(.caption2)
                                                        .foregroundStyle(.secondary)
                                                }
                                            }
                                            Text(msg.subject)
                                                .font(.subheadline)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(2)
                                        }
                                    }
                                    .surfaceCard(cornerRadius: 16, padding: 13)
                                }
                            }
                            Label(l10n.t("announcements.inboxLimitation"), systemImage: "info.circle")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                        }
                    }
                }
            }
            .padding(AppTheme.contentPadding)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(l10n.t("announcements.title"))
        .refreshable {
            await viewModel.load(using: appState.dataProvider)
        }
        .task {
            if viewModel.notes.isEmpty && viewModel.inbox.isEmpty {
                await viewModel.load(using: appState.dataProvider)
            }
        }
        .onChange(of: appState.refreshGeneration) { _, _ in
            Task { await viewModel.load(using: appState.dataProvider) }
        }
    }
}
