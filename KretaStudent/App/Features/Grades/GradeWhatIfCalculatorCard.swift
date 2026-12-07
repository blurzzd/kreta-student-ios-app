import SwiftUI

/// Interactive What-If Grade Average Calculator card for a single subject.
/// Supports adding hypothetical grades (1–5) with custom weights (1–999%),
/// stacking multiple simulated grades, and live-previewing impact before adding.
public struct GradeWhatIfCalculatorCard: View {
    @EnvironmentObject private var l10n: LocalizationManager

    public let subjectAccent: Color
    public let baselineAverage: Double?
    public let evaluations: [EvaluationItem]
    @Binding public var simulatedGrades: [SimulatedGrade]

    @State private var isExpanded: Bool = true
    @State private var draftGrade: Int = 5
    @State private var draftWeight: Int = 100
    @State private var weightInput: String = "100"
    @FocusState private var isWeightFieldFocused: Bool

    private let weightPresets = [50, 100, 200, 300, 400]

    public init(
        subjectAccent: Color,
        baselineAverage: Double?,
        evaluations: [EvaluationItem],
        simulatedGrades: Binding<[SimulatedGrade]>
    ) {
        self.subjectAccent = subjectAccent
        self.baselineAverage = baselineAverage
        self.evaluations = evaluations
        self._simulatedGrades = simulatedGrades
    }

    private var currentAverageForComparison: Double? {
        GradeCalculator.simulatedWeightedAverage(evaluations: evaluations, simulatedGrades: simulatedGrades)
            ?? baselineAverage
    }

    private var draftPreviewAverage: Double? {
        let candidate = SimulatedGrade(grade: draftGrade, weightPercent: draftWeight)
        return GradeCalculator.simulatedWeightedAverage(
            evaluations: evaluations,
            simulatedGrades: simulatedGrades + [candidate]
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Card Header
            HStack(alignment: .center, spacing: 10) {
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "function")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(subjectAccent)
                            .frame(width: 34, height: 34)
                            .background(subjectAccent.opacity(0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                        VStack(alignment: .leading, spacing: 1) {
                            Text(l10n.t("grades.simulator.eyebrow").uppercased())
                                .font(.caption2.weight(.bold))
                                .tracking(0.8)
                                .foregroundStyle(.secondary)
                            Text(l10n.t("grades.simulator.title"))
                                .font(.headline)
                                .foregroundStyle(.primary)
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                if !simulatedGrades.isEmpty {
                    Button {
                        Haptics.impact(.light)
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                            simulatedGrades.removeAll()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.caption2.weight(.bold))
                            Text(l10n.t("grades.simulator.reset"))
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .foregroundStyle(.red)
                        .background(Color.red.opacity(0.11), in: Capsule())
                    }
                    .buttonStyle(SpringCardButtonStyle())
                }

                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                        isExpanded.toggle()
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 0 : -90))
                        .frame(width: 28, height: 28)
                        .background(Color.primary.opacity(0.05), in: Circle())
                }
                .buttonStyle(.plain)
            }

            if isExpanded {
                Divider()

                // 1. Grade Picker (1-5)
                VStack(alignment: .leading, spacing: 8) {
                    Text(l10n.t("grades.simulator.gradeLabel"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        ForEach(GradeCalculator.minGrade...GradeCalculator.maxGrade, id: \.self) { grade in
                            let selected = draftGrade == grade
                            let gradeTint = AppTheme.gradeColor(for: Double(grade))

                            Button {
                                Haptics.selection()
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                                    draftGrade = grade
                                }
                            } label: {
                                Text("\(grade)")
                                    .font(.system(size: 19, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(selected ? .white : gradeTint)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(
                                        selected ? gradeTint : gradeTint.opacity(0.11),
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(gradeTint.opacity(selected ? 0 : 0.25), lineWidth: 1)
                                    )
                                    .scaleEffect(selected ? 1.03 : 1.0)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // 2. Weight Selector (1-999%)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center) {
                        Text(l10n.t("grades.simulator.weightLabel"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        Spacer()

                        // Fine -1 / Direct Input / +1 control
                        HStack(spacing: 4) {
                            Button {
                                adjustWeight(by: -1)
                            } label: {
                                Image(systemName: "minus")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 28, height: 28)
                                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(draftWeight <= GradeCalculator.minWeightPercent)

                            HStack(spacing: 2) {
                                TextField("100", text: $weightInput)
                                    .keyboardType(.numberPad)
                                    .focused($isWeightFieldFocused)
                                    .multilineTextAlignment(.trailing)
                                    .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                                    .frame(width: 40)
                                    .onChange(of: weightInput) { _, newValue in
                                        handleWeightTextChange(newValue)
                                    }
                                    .onChange(of: isWeightFieldFocused) { _, focused in
                                        if !focused {
                                            normalizeWeightInput()
                                        }
                                    }
                                Text("%")
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(isWeightFieldFocused ? subjectAccent : Color.primary.opacity(0.08), lineWidth: 1)
                            )

                            Button {
                                adjustWeight(by: 1)
                            } label: {
                                Image(systemName: "plus")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 28, height: 28)
                                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(draftWeight >= GradeCalculator.maxWeightPercent)
                        }
                    }

                    // Smooth 1-999% Slider
                    Slider(
                        value: Binding(
                            get: { Double(draftWeight) },
                            set: { newVal in
                                let rounded = GradeCalculator.clampWeight(Int(newVal.rounded()))
                                if rounded != draftWeight {
                                    draftWeight = rounded
                                    weightInput = "\(rounded)"
                                }
                            }
                        ),
                        in: Double(GradeCalculator.minWeightPercent)...Double(GradeCalculator.maxWeightPercent),
                        step: 1
                    )
                    .tint(subjectAccent)

                    // Quick Preset Pills (50%, 100%, 200%, 300%, 400%)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(weightPresets, id: \.self) { preset in
                                let active = draftWeight == preset
                                Button {
                                    Haptics.selection()
                                    isWeightFieldFocused = false
                                    withAnimation(.snappy) {
                                        draftWeight = preset
                                        weightInput = "\(preset)"
                                    }
                                } label: {
                                    Text("\(preset)%")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .foregroundStyle(active ? .white : .secondary)
                                        .background(
                                            active ? subjectAccent : Color.primary.opacity(0.06),
                                            in: Capsule()
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                // 3. Live Draft Preview + Add Button
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l10n.t("grades.simulator.preview").uppercased())
                            .font(.caption2.weight(.bold))
                            .tracking(0.6)
                            .foregroundStyle(.secondary)

                        if let preview = draftPreviewAverage {
                            HStack(spacing: 6) {
                                Text(String(format: "%.2f", preview))
                                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(AppTheme.gradeColor(for: preview))

                                if let current = currentAverageForComparison {
                                    deltaPill(delta: preview - current)
                                }
                            }
                        } else {
                            Text("—")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    Button {
                        addDraftGrade()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle.fill")
                                .font(.subheadline.weight(.bold))
                            Text(l10n.t("grades.simulator.add"))
                                .font(.subheadline.weight(.semibold))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .foregroundStyle(.white)
                        .background(subjectAccent, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .shadow(color: subjectAccent.opacity(0.24), radius: 8, x: 0, y: 4)
                    }
                    .buttonStyle(SpringCardButtonStyle())
                }
                .padding(12)
                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                // 4. Stacked Simulated Grades List
                if !simulatedGrades.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(l10n.t("grades.simulator.addedGrades", simulatedGrades.count))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(simulatedGrades) { sim in
                                    let tint = AppTheme.gradeColor(for: Double(sim.grade))
                                    HStack(spacing: 7) {
                                        Text("\(sim.grade)")
                                            .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                                            .foregroundStyle(tint)
                                            .frame(width: 24, height: 24)
                                            .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                                        Text("\(sim.weightPercent)%")
                                            .font(.caption.weight(.semibold).monospacedDigit())
                                            .foregroundStyle(.primary)

                                        Button {
                                            Haptics.selection()
                                            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                                                simulatedGrades.removeAll { $0.id == sim.id }
                                            }
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.caption)
                                                .foregroundStyle(.tertiary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.leading, 6)
                                    .padding(.trailing, 8)
                                    .padding(.vertical, 5)
                                    .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                                            .foregroundStyle(tint.opacity(0.45))
                                    )
                                }
                            }
                        }

                        Label(l10n.t("grades.simulator.disclaimer"), systemImage: "info.circle")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .surfaceCard(padding: 16, tint: simulatedGrades.isEmpty ? nil : subjectAccent)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if isWeightFieldFocused {
                    Spacer()
                    Button(l10n.t("common.done")) {
                        normalizeWeightInput()
                        isWeightFieldFocused = false
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    @ViewBuilder
    private func deltaPill(delta: Double) -> some View {
        if abs(delta) < 0.005 {
            StatusPill(l10n.t("grades.simulator.noChange"), tint: .secondary)
        } else {
            let formatted = String(format: "%+.2f", delta)
            StatusPill(formatted, tint: delta > 0 ? .green : .red)
        }
    }

    private func handleWeightTextChange(_ raw: String) {
        let filtered = String(raw.filter { $0.isASCII && $0.isNumber }.prefix(3))
        if filtered != raw {
            weightInput = filtered
        }
        guard !filtered.isEmpty, let value = Int(filtered) else {
            return
        }
        let clamped = GradeCalculator.clampWeight(value)
        draftWeight = clamped
        if value > GradeCalculator.maxWeightPercent {
            weightInput = "\(clamped)"
        }
    }

    private func normalizeWeightInput() {
        let parsed = Int(weightInput) ?? draftWeight
        draftWeight = GradeCalculator.clampWeight(parsed)
        weightInput = "\(draftWeight)"
    }

    private func adjustWeight(by delta: Int) {
        Haptics.selection()
        isWeightFieldFocused = false
        let updated = GradeCalculator.clampWeight(draftWeight + delta)
        draftWeight = updated
        weightInput = "\(updated)"
    }

    private func addDraftGrade() {
        normalizeWeightInput()
        isWeightFieldFocused = false
        Haptics.impact(.light)
        let entry = SimulatedGrade(grade: draftGrade, weightPercent: draftWeight)
        withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
            simulatedGrades.append(entry)
        }
    }
}
