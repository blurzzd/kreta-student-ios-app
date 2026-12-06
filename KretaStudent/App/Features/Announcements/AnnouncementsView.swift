import SwiftUI

public struct AnnouncementsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var l10n: LocalizationManager

    @StateObject private var viewModel = AnnouncementsViewModel()

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                if let error = viewModel.error {
                    ErrorBannerView(message: error.localizedMessage(using: l10n)) {
                        Task { await viewModel.load(using: appState.dataProvider) }
                    }
                }

                // Teacher Notes
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(l10n.t("announcements.notes"))
                    if viewModel.notes.isEmpty && !viewModel.isLoading {
                        EmptyStateCard(icon: "note.text", message: l10n.t("announcements.emptyNotes"))
                    } else {
                        ForEach(viewModel.notes) { note in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    StatusPill(note.typeName, tint: .blue)
                                    Spacer()
                                    if let d = note.date {
                                        Text(KretaDateParser.shortDateString(from: d, locale: l10n.locale))
                                            .font(.caption2)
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
                                if let teacher = note.teacherName {
                                    Text(teacher)
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }

                // Noticeboard
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(l10n.t("announcements.noticeboard"))
                    if viewModel.noticeboard.isEmpty && !viewModel.isLoading {
                        EmptyStateCard(icon: "megaphone", message: l10n.t("announcements.emptyNoticeboard"))
                    } else {
                        ForEach(viewModel.noticeboard) { entry in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.title)
                                    .font(.subheadline.weight(.semibold))
                                HStack {
                                    if let author = entry.authorName {
                                        Text(author)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if let y = entry.year, let m = entry.month, let d = entry.day {
                                        Text("\(y).\(m).\(d).")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }

                // eÜgyintézés Inbox Preview
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(l10n.t("announcements.inbox"))
                    if viewModel.inbox.isEmpty && !viewModel.isLoading {
                        EmptyStateCard(icon: "tray", message: l10n.t("announcements.emptyInbox"))
                    } else {
                        VStack(spacing: 8) {
                            ForEach(viewModel.inbox) { msg in
                                HStack(alignment: .top, spacing: 10) {
                                    Circle()
                                        .fill(msg.isRead ? Color.clear : Color.accentColor)
                                        .frame(width: 8, height: 8)
                                        .padding(.top, 6)
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(msg.senderName)
                                                .font(.subheadline.weight(msg.isRead ? .regular : .semibold))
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
                                .padding(12)
                                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }
                        Text(l10n.t("announcements.inboxLimitation"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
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
    }
}
