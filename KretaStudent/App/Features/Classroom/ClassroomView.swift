import SwiftUI

public struct ClassroomView: View {
    @EnvironmentObject private var l10n: LocalizationManager
    @Environment(\.openURL) private var openURL
    @StateObject private var viewModel = ClassroomViewModel()
    @State private var showKeySetup: Bool = false

    public init() {}

    public var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                // Header Status & Key Configuration Card
                if !viewModel.isConnected || showKeySetup {
                    credentialsSetupCard
                } else {
                    connectedSummaryCard
                }

                // Classroom Error Banner
                if let err = viewModel.classroomError {
                    ErrorBannerView(message: classroomErrorMessage(err)) {
                        Task { await viewModel.syncClassroom(autoAnalyzeLanguage: viewModel.hasGeminiKey ? l10n.language : nil) }
                    }
                }

                // Gemini AI Deadline Analysis Card
                if viewModel.isConnected {
                    geminiAnalysisSection
                }

                // Classroom Homework / Assignments List
                if viewModel.isConnected {
                    assignmentsSection
                }
            }
            .padding(AppTheme.contentPadding)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(l10n.t("classroom.title"))
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                        showKeySetup.toggle()
                    }
                } label: {
                    Image(systemName: showKeySetup ? "checkmark.circle.fill" : "key.fill")
                }
            }
        }
        .refreshable {
            if viewModel.isConnected {
                await viewModel.syncClassroom(autoAnalyzeLanguage: viewModel.hasGeminiKey ? l10n.language : nil)
            }
        }
        .task {
            if viewModel.isConnected && viewModel.assignments.isEmpty {
                await viewModel.syncClassroom(autoAnalyzeLanguage: viewModel.hasGeminiKey ? l10n.language : nil)
            }
        }
    }

    // MARK: - Setup & Keychain Configuration Card

    private var credentialsSetupCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "graduationcap.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.t("classroom.setup.title"))
                        .font(.headline)
                    Text(l10n.t("classroom.setup.subtitle"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.t("classroom.setup.classroomKeyLabel").uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(.secondary)

                SecureField(l10n.t("classroom.setup.classroomKeyPlaceholder"), text: $viewModel.classroomCredentialInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                Text(l10n.t("classroom.setup.classroomKeyHint"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(l10n.t("classroom.setup.geminiKeyLabel").uppercased())
                        .font(.caption2.weight(.bold))
                        .tracking(0.6)
                        .foregroundStyle(.secondary)
                    Spacer()
                    StatusPill(l10n.t("classroom.setup.optionalBadge"), tint: .purple, icon: "sparkles")
                }

                SecureField(l10n.t("classroom.setup.geminiKeyPlaceholder"), text: $viewModel.geminiApiKeyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                Text(l10n.t("classroom.setup.geminiKeyHint"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button {
                    Haptics.impact(.medium)
                    Task {
                        await viewModel.saveKeysAndSync(language: l10n.language)
                        if viewModel.isConnected {
                            withAnimation { showKeySetup = false }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        if viewModel.isLoadingClassroom {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        Text(l10n.t("classroom.setup.saveAndSync"))
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .foregroundStyle(.white)
                    .background(
                        viewModel.classroomCredentialInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? Color.accentColor.opacity(0.45)
                            : Color.accentColor,
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                    )
                }
                .buttonStyle(SpringCardButtonStyle())
                .disabled(viewModel.classroomCredentialInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isLoadingClassroom)

                if viewModel.isConnected {
                    Button(role: .destructive) {
                        Haptics.impact(.light)
                        viewModel.disconnect()
                    } label: {
                        Image(systemName: "trash")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.red)
                            .frame(width: 46, height: 46)
                            .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(SpringCardButtonStyle())
                }
            }
        }
        .surfaceCard(padding: 18)
    }

    private var connectedSummaryCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill")
                .font(.title2)
                .foregroundStyle(.green)

            VStack(alignment: .leading, spacing: 2) {
                Text(l10n.t("classroom.connectedTitle"))
                    .font(.subheadline.weight(.semibold))
                Text(l10n.t("classroom.connectedStats", viewModel.courses.count, viewModel.pendingCount))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if viewModel.hasGeminiKey {
                StatusPill("Gemini AI", tint: .purple, icon: "sparkles")
            }
        }
        .surfaceCard(cornerRadius: 16, padding: 14, tint: .green)
    }

    // MARK: - Gemini AI Deadline Analysis Section

    private var geminiAnalysisSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(l10n.t("classroom.ai.title"), eyebrow: "GEMINI AI")
                if viewModel.hasGeminiKey {
                    Button {
                        Haptics.impact(.light)
                        Task { await viewModel.analyzeDeadlines(language: l10n.language) }
                    } label: {
                        HStack(spacing: 4) {
                            if viewModel.isAnalyzing {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "sparkles")
                                    .font(.caption.weight(.bold))
                            }
                            Text(l10n.t("classroom.ai.analyzeButton"))
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .foregroundStyle(.purple)
                        .background(Color.purple.opacity(0.12), in: Capsule())
                    }
                    .disabled(viewModel.isAnalyzing || viewModel.assignments.isEmpty)
                }
            }

            if !viewModel.hasGeminiKey {
                HStack(spacing: 12) {
                    Image(systemName: "sparkles")
                        .font(.title3)
                        .foregroundStyle(.purple)
                        .frame(width: 40, height: 40)
                        .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.t("classroom.ai.addKeyTitle"))
                            .font(.subheadline.weight(.semibold))
                        Text(l10n.t("classroom.ai.addKeySubtitle"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        Haptics.selection()
                        withAnimation { showKeySetup = true }
                    } label: {
                        Text(l10n.t("classroom.ai.addKeyAction"))
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .foregroundStyle(.white)
                            .background(Color.purple, in: Capsule())
                    }
                }
                .surfaceCard(cornerRadius: 16, padding: 14, tint: .purple)
            } else if let gErr = viewModel.geminiError {
                ErrorBannerView(message: geminiErrorMessage(gErr)) {
                    Task { await viewModel.analyzeDeadlines(language: l10n.language) }
                }
            } else if viewModel.isAnalyzing && viewModel.analysis == nil {
                VStack(spacing: 10) {
                    SkeletonCardView(height: 110)
                    SkeletonCardView(height: 76)
                }
            } else if let analysis = viewModel.analysis {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        workloadPill(for: analysis.workloadLevel)
                        Spacer()
                        Text(KretaDateParser.shortDateTimeString(from: analysis.generatedAt, locale: l10n.locale))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }

                    Text(analysis.summary)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !analysis.prioritizedTasks.isEmpty {
                        Divider()
                        VStack(alignment: .leading, spacing: 10) {
                            Text(l10n.t("classroom.ai.priorityOrder").uppercased())
                                .font(.caption2.weight(.bold))
                                .tracking(0.6)
                                .foregroundStyle(.secondary)

                            ForEach(Array(analysis.prioritizedTasks.prefix(5).enumerated()), id: \.element.id) { idx, task in
                                HStack(alignment: .top, spacing: 10) {
                                    Text("\(idx + 1)")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(urgencyColor(task.urgency))
                                        .frame(width: 22, height: 22)
                                        .background(urgencyColor(task.urgency).opacity(0.14), in: Circle())

                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(task.title)
                                                .font(.subheadline.weight(.semibold))
                                                .lineLimit(2)
                                            Spacer()
                                            if let mins = task.estimatedMinutes, mins > 0 {
                                                Text("~\(mins)m")
                                                    .font(.caption2.weight(.bold).monospacedDigit())
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        Text("\(task.courseName)\(task.dueLabel.map { " • \($0)" } ?? "")")
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(urgencyColor(task.urgency))
                                        Text(task.actionTip)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }

                    if !analysis.studyPlanTips.isEmpty {
                        Divider()
                        VStack(alignment: .leading, spacing: 6) {
                            Text(l10n.t("classroom.ai.studyTips").uppercased())
                                .font(.caption2.weight(.bold))
                                .tracking(0.6)
                                .foregroundStyle(.secondary)

                            ForEach(analysis.studyPlanTips, id: \.self) { tip in
                                HStack(alignment: .top, spacing: 6) {
                                    Image(systemName: "lightbulb.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.orange)
                                        .padding(.top, 2)
                                    Text(tip)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
                .surfaceCard(cornerRadius: 18, padding: 16, tint: .purple)
            }
        }
    }

    // MARK: - Assignments Section

    private var assignmentsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(l10n.t("classroom.assignmentsTitle"))
                Toggle(l10n.t("classroom.showCompleted"), isOn: $viewModel.showCompleted)
                    .labelsHidden()
                    .tint(.green)
                Text(l10n.t("classroom.showCompleted"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if viewModel.isLoadingClassroom && viewModel.assignments.isEmpty {
                VStack(spacing: 10) {
                    SkeletonCardView(height: 86)
                    SkeletonCardView(height: 86)
                }
            } else if viewModel.visibleAssignments.isEmpty {
                EmptyStateCard(icon: "checkmark.circle", message: l10n.t("classroom.empty"))
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(viewModel.visibleAssignments) { item in
                        assignmentCard(item)
                    }
                }
            }
        }
    }

    private func assignmentCard(_ item: ClassroomAssignment) -> some View {
        let accent = AppTheme.subjectAccent(for: item.courseName)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(accent).frame(width: 8, height: 8)
                Text(item.courseName)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accent)
                    .lineLimit(1)
                Spacer()
                if item.isTurnedIn {
                    StatusPill(l10n.t("classroom.turnedIn"), tint: .green, icon: "checkmark")
                } else if let due = item.dueDate {
                    deadlinePill(for: due)
                }
            }

            Text(item.title)
                .font(.subheadline.weight(.semibold))
                .strikethrough(item.isTurnedIn)
                .foregroundStyle(item.isTurnedIn ? .secondary : .primary)

            if let desc = item.descriptionText, !desc.isEmpty {
                Text(desc)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }

            HStack {
                if let pts = item.maxPoints {
                    Text(l10n.t("classroom.pointsFormat", Int(pts)))
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if let due = item.dueDate {
                    Label(KretaDateParser.shortDateTimeString(from: due, locale: l10n.locale), systemImage: "calendar")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let linkStr = item.alternateLink, let url = URL(string: linkStr) {
                    Button {
                        Haptics.selection()
                        openURL(url)
                    } label: {
                        Label(l10n.t("classroom.openLink"), systemImage: "arrow.up.right.square")
                            .font(.caption2.weight(.semibold))
                    }
                }
            }
        }
        .opacity(item.isTurnedIn ? 0.72 : 1.0)
        .surfaceCard(cornerRadius: 16, padding: 14)
    }

    @ViewBuilder
    private func deadlinePill(for date: Date) -> some View {
        let days = KretaDateParser.calendarDays(to: date)
        if days < 0 {
            StatusPill(l10n.t("homework.overdue"), tint: .red, icon: "exclamationmark")
        } else if days == 0 {
            StatusPill(l10n.t("dashboard.dueToday"), tint: .orange)
        } else if days == 1 {
            StatusPill(l10n.t("dashboard.dueTomorrow"), tint: .blue)
        } else {
            StatusPill(l10n.t("dashboard.inDays", days), tint: .secondary)
        }
    }

    private func workloadPill(for level: String) -> some View {
        let (labelKey, tint): (String, Color) = {
            switch level {
            case "critical": return ("classroom.ai.workload.critical", .red)
            case "high": return ("classroom.ai.workload.high", .orange)
            case "moderate": return ("classroom.ai.workload.moderate", .blue)
            default: return ("classroom.ai.workload.low", .green)
            }
        }()
        return StatusPill(l10n.t(labelKey), tint: tint, icon: "gauge.medium")
    }

    private func urgencyColor(_ urgency: String) -> Color {
        switch urgency.lowercased() {
        case "urgent": return .red
        case "soon": return .orange
        default: return .blue
        }
    }

    private func classroomErrorMessage(_ err: GoogleClassroomError) -> String {
        switch err {
        case .missingCredential: return l10n.t("classroom.error.missingKey")
        case .oauthTokenRequired: return l10n.t("classroom.error.oauthRequired")
        case .unauthorized: return l10n.t("classroom.error.unauthorized")
        case .networkFailure: return l10n.t("error.network")
        case .serverError(_, let msg): return l10n.t("error.server", msg)
        case .decodingFailure: return l10n.t("error.decoding")
        }
    }

    private func geminiErrorMessage(_ err: GeminiAnalyzerError) -> String {
        switch err {
        case .missingApiKey, .invalidApiKey: return l10n.t("classroom.ai.error.invalidKey")
        case .rateLimited: return l10n.t("classroom.ai.error.rateLimited")
        case .networkFailure: return l10n.t("error.network")
        case .invalidResponse: return l10n.t("error.decoding")
        }
    }
}
