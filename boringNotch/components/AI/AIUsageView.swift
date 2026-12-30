//
//  AIUsageView.swift
//  boringNotch
//
//  AI plan usage panel for the notch, plus its settings pane.
//

import Defaults
import SwiftUI

/// Opens the settings window directly on the AI Usage pane.
func openAIUsageSettings() {
    DispatchQueue.main.async {
        SettingsWindowController.shared.showWindow()
        // On a cold open the pane starts observing only after the window mounts.
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .openAISettings, object: nil)
        }
    }
}

// MARK: - Notch panel

struct AIUsageView: View {
    @ObservedObject private var store = AIUsageStore.shared
    @Default(.aiSortByLowest) private var sortByLowest
    @Default(.aiCompactCards) private var compactCards
    // Observed so toggling manual plans updates an already open notch.
    @Default(.aiShowManualPlans) private var showManualPlans
    @State private var emptyStateHovering = false

    private var visibleEntries: [AIUsageEntry] {
        let base = store.notchEntries
        return sortByLowest
            ? base.sorted { $0.clampedPercent < $1.clampedPercent }
            : base
    }

    private var summaryText: String {
        let count = visibleEntries.count
        guard count > 0 else { return "No plans" }
        guard let lowest = store.lowestRemaining else { return "Sign-in needed" }
        let lowestText = "lowest \(Int(lowest.rounded()))%"
        if store.lowPlanCount > 0 {
            let lowNoun = store.lowPlanCount == 1 ? "plan low" : "plans low"
            return "\(store.lowPlanCount) \(lowNoun) · \(lowestText)"
        }
        return "\(count) \(count == 1 ? "plan" : "plans") · \(lowestText)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NotchPanelStyle.spacing) {
            header

            if visibleEntries.isEmpty {
                emptyState
                Spacer(minLength: 0)
            } else {
                // Keeps the countdowns moving while the notch stays open.
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    AIUsageCardStrip(entries: visibleEntries, compact: compactCards)
                }
            }
        }
        .padding(.horizontal, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        NotchPanelHeader(
            icon: "sparkles",
            title: "AI usage",
            detail: summaryText,
            detailTint: store.lowPlanCount > 0 ? .orange : NotchPanelStyle.secondaryText
        ) {
            HStack(spacing: 4) {
                if !store.syncing.isEmpty {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.7)
                        .accessibilityLabel("Syncing usage")
                } else if !store.accounts.isEmpty {
                    headerButton("arrow.clockwise", label: "Refresh usage") {
                        store.refreshAll()
                    }
                }

                headerButton("slider.horizontal.3", label: "AI usage settings") {
                    openAIUsageSettings()
                }
            }
        }
    }

    private func headerButton(
        _ icon: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.65))
                .padding(4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private var emptyState: some View {
        Button {
            openAIUsageSettings()
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.06))
                    Image(systemName: "sparkles")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Track your AI limits")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Sign in to a supported provider, or add a manual plan like Grok in AI settings.")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(2)
                }

                Spacer()

                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(emptyStateHovering ? 0.65 : 0.35))
            }
            .notchEmptyStateChrome(hovering: emptyStateHovering)
        }
        .buttonStyle(.plain)
        .onHover { emptyStateHovering = $0 }
    }
}

// MARK: - Usage cards

/// Lays out plan cards. Shared by the notch and the settings preview.
private struct AIUsageCardStrip: View {
    let entries: [AIUsageEntry]
    let compact: Bool

    private let spacing: CGFloat = 8

    var body: some View {
        if compact {
            ScrollView(.vertical) {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(), spacing: spacing),
                        count: min(max(entries.count, 1), 3)
                    ),
                    spacing: spacing
                ) {
                    ForEach(entries) { AIUsageCard(entry: $0, compact: true) }
                }
                .padding(1)
            }
            .scrollIndicators(.never)
        } else {
            ScrollView(.horizontal) {
                HStack(spacing: spacing) {
                    ForEach(entries) { entry in
                        AIUsageCard(entry: entry, compact: false)
                            .containerRelativeFrame(.horizontal) { length, _ in
                                cardWidth(in: length - 2)
                            }
                    }
                }
                .padding(1)
            }
            .scrollIndicators(.never)
        }
    }

    /// Up to three cards share the full width. With more, the next card peeks in
    /// from the edge to show that the row scrolls.
    private func cardWidth(in length: CGFloat) -> CGFloat {
        let count = CGFloat(entries.count)
        guard entries.count > 3 else {
            return max(0, (length - spacing * (count - 1)) / max(count, 1))
        }
        return max(0, length * 0.3)
    }
}

private struct AIUsageCard: View {
    let entry: AIUsageEntry
    let compact: Bool

    @ObservedObject private var store = AIUsageStore.shared
    @Default(.aiColorStyle) private var colorStyle
    @Default(.aiLowUsageThreshold) private var lowThreshold
    @State private var hovering = false

    /// The most meters a full-size card has room for.
    private static let maxMeters = 3
    private static let compactContentHeight: CGFloat = 28

    private var windows: [AIUsageWindow] {
        store.liveWindows[entry.provider] ?? []
    }

    private var needsSignIn: Bool { store.needsSignIn(entry) }

    /// Every reported limit, or the tightest ones when they do not all fit.
    private var meters: [AIUsageWindow] {
        guard !windows.isEmpty else {
            return [
                AIUsageWindow(
                    label: "Remaining",
                    percentRemaining: entry.clampedPercent,
                    resetDate: entry.resetDate
                )
            ]
        }
        guard windows.count > Self.maxMeters else { return windows }
        let tightest = Set(
            windows
                .sorted { $0.percentRemaining < $1.percentRemaining }
                .prefix(Self.maxMeters)
                .map(\.id)
        )
        return windows.filter { tightest.contains($0.id) }
    }

    private var percentageText: String {
        Self.percent(entry.clampedPercent)
    }

    var body: some View {
        Group {
            if needsSignIn {
                Button(action: openAIUsageSettings) { signInContent }
                    .buttonStyle(.plain)
            } else if compact {
                compactContent
            } else {
                fullContent
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: compact ? nil : .infinity, alignment: .topLeading)
        .notchCardChrome(hovering: hovering)
        .onHover { hovering = $0 }
        .contextMenu { AIUsageCardMenu(entry: entry) }
        .help(helpText)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(helpText)
        .accessibilityAddTraits(needsSignIn ? .isButton : [])
        .accessibilityAction {
            if needsSignIn { openAIUsageSettings() }
        }
    }

    // MARK: Layouts

    private var fullContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            title {
                Text(percentageText)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(headlineColor)
                    .contentTransition(.numericText())
            }

            if meters.count < Self.maxMeters {
                Text(entry.displayPlanName)
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(NotchPanelStyle.secondaryText)
                    .lineLimit(1)
                    .padding(.top, 1)
            }

            Spacer(minLength: 5)

            VStack(spacing: 5) {
                ForEach(meters) { meter in
                    meterRow(meter)
                }
            }
        }
    }

    private var compactContent: some View {
        VStack(alignment: .leading, spacing: 7) {
            title {
                HStack(spacing: 5) {
                    if let reset = entry.resetDate {
                        Text(AIUsageEntry.shortCountdown(to: reset))
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                            .foregroundStyle(NotchPanelStyle.secondaryText)
                    }
                    Text(percentageText)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(headlineColor)
                        .contentTransition(.numericText())
                }
                .monospacedDigit()
                .fixedSize()
            }

            NotchMeterBar(value: entry.clampedPercent / 100, tint: tint(for: entry.clampedPercent))
        }
        .frame(height: Self.compactContentHeight, alignment: .top)
    }

    private var signInContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            title { EmptyView() }

            if !compact { Spacer(minLength: 5) }

            HStack(spacing: 4) {
                Text(compact ? "Sign in again" : "Your sign-in expired. Sign in again to see live usage.")
                    .lineLimit(compact ? 1 : 3)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
            }
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .foregroundStyle(.white.opacity(hovering ? 0.8 : 0.55))
        }
        .frame(height: compact ? Self.compactContentHeight : nil, alignment: .top)
        .contentShape(Rectangle())
    }

    // MARK: Pieces

    private func title<Trailing: View>(@ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 6) {
            Image(systemName: entry.provider.iconName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(colorStyle == .provider ? entry.provider.tint : .white.opacity(0.75))
                .frame(width: 14)

            Text(entry.provider.label)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.95))
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            if needsSignIn || store.error(for: entry.provider) != nil {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.orange)
            }

            Spacer(minLength: 4)

            trailing()
        }
        // Keeps titles aligned between cards with and without a percentage.
        .frame(height: compact ? 15 : 19)
    }

    private func meterRow(_ meter: AIUsageWindow) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 5) {
                Text(meter.label)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)

                Spacer(minLength: 4)

                Group {
                    if let reset = meter.resetDate {
                        Text(AIUsageEntry.shortCountdown(to: reset))
                            .foregroundStyle(NotchPanelStyle.secondaryText)
                    }
                    // A single meter would only repeat the headline number.
                    if meters.count > 1 {
                        Text(Self.percent(meter.percentRemaining))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(minWidth: 24, alignment: .trailing)
                    }
                }
                .monospacedDigit()
                .fixedSize()
            }
            .font(.system(size: 9, weight: .medium, design: .rounded))

            NotchMeterBar(
                value: meter.percentRemaining / 100,
                tint: tint(for: meter.percentRemaining)
            )
        }
    }

    private var headlineColor: Color {
        entry.isLow(threshold: lowThreshold) ? .orange : .white
    }

    private func tint(for percent: Double) -> Color {
        colorStyle.color(for: entry.provider, percentRemaining: percent)
    }

    private static func percent(_ value: Double) -> String {
        "\(Int(value.rounded()))%"
    }

    private var helpText: String {
        if needsSignIn {
            return "\(entry.provider.label). Your sign-in expired. Sign in again to see live usage."
        }

        var parts = ["\(entry.provider.label), \(entry.displayPlanName)"]
        if windows.isEmpty {
            parts.append("\(percentageText) remaining. \(entry.resetText)")
        } else {
            parts += windows.map { window in
                let reset = window.resetDate.map {
                    ", resets \($0.formatted(.dateTime.month(.abbreviated).day().hour().minute()))"
                } ?? ""
                return "\(window.label): \(Self.percent(window.percentRemaining)) remaining\(reset)"
            }
        }
        if let error = store.error(for: entry.provider) {
            parts.append(error)
        }
        return parts.joined(separator: "\n")
    }
}

private struct AIUsageCardMenu: View {
    let entry: AIUsageEntry
    @ObservedObject private var store = AIUsageStore.shared

    var body: some View {
        if store.isConnected(entry.provider) {
            Button(store.isSyncing(entry.provider) ? "Refreshing…" : "Refresh usage") {
                Task { await store.fetchLive(provider: entry.provider, force: true) }
            }
            .disabled(store.isSyncing(entry.provider))

            if let account = store.account(for: entry.provider) {
                Text("Signed in as \(account.accountLabel)")
            }
            if let error = store.error(for: entry.provider) {
                Text(error)
            }
            Divider()
        } else if entry.provider.supportsLiveUsage {
            Button("Sign in for live usage…") {
                openAIUsageSettings()
            }
            Divider()
        }

        // The next sync would overwrite manual changes to a live plan.
        if !store.isConnected(entry.provider) {
            Button("Mark as full") {
                store.setPercent(id: entry.id, to: 100)
            }
            Button("Used 5%") {
                store.decrement(id: entry.id, by: 5)
            }
            Button("Used 10%") {
                store.decrement(id: entry.id, by: 10)
            }
            Button("Reset in \(entry.provider.resetIntervalLabel)") {
                store.update(id: entry.id) {
                    $0.resetDate = $0.defaultResetDate
                }
            }
            Divider()
        }
        Button("Open AI settings") {
            openAIUsageSettings()
        }
    }
}

private struct AILiveBadge: View {
    var body: some View {
        Text("Live")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.primary.opacity(0.07)))
    }
}

// MARK: - Settings

struct AIUsageSettings: View {
    @ObservedObject private var store = AIUsageStore.shared

    @Default(.showAITab) private var showAITab
    @Default(.aiSortByLowest) private var sortByLowest
    @Default(.aiCompactCards) private var compactCards
    @Default(.aiColorStyle) private var colorStyle
    @Default(.aiShowManualPlans) private var showManualPlans
    @Default(.aiAutoReset) private var autoReset
    @Default(.aiLowUsageAlerts) private var lowUsageAlerts
    @Default(.aiLowUsageThreshold) private var lowThreshold

    private var availableProviders: [AIProvider] {
        AIProvider.allCases.filter { provider in
            !store.entries.contains { $0.provider == provider }
        }
    }

    private var previewEntries: [AIUsageEntry] {
        let base = store.notchEntries
        return sortByLowest
            ? base.sorted { $0.clampedPercent < $1.clampedPercent }
            : base
    }

    private var promptBinding: Binding<AISignInPrompt?> {
        Binding(
            get: { store.authPrompt },
            set: { value in
                if value == nil {
                    store.cancelSignIn()
                } else {
                    store.authPrompt = value
                }
            }
        )
    }

    var body: some View {
        Form {
            connectionSection
            overviewSection
            displaySection
            automationSection
            trackedSection
            maintenanceSection
        }
        .tint(.primary)
        .navigationTitle("AI Usage")
        .sheet(item: promptBinding) { prompt in
            AISignInSheet(prompt: prompt) {
                store.cancelSignIn()
            }
        }
    }

    // MARK: Accounts

    private var connectionSection: some View {
        Section {
            Defaults.Toggle(key: .aiLiveSync) {
                Label("Sync usage from signed-in accounts", systemImage: "arrow.triangle.2.circlepath")
            }

            ForEach(AIProvider.liveProviders) { provider in
                accountRow(for: provider)
            }

            if !store.accounts.isEmpty {
                HStack(spacing: 8) {
                    if let last = store.lastLiveFetch {
                        Text("Last synced \(last.formatted(.relative(presentation: .named)))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Waiting for the first sync")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button("Refresh now") {
                        store.refreshAll()
                    }
                    .controlSize(.small)
                }
            }
        } header: {
            Text("Accounts")
        } footer: {
            Text("Sign in once and Notching it up reads the same usage numbers your provider shows. Tokens stay in this app’s private storage and are only sent to your provider. Cursor, Gemini, Grok, and OpenCode are tracked manually.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func accountRow(for provider: AIProvider) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                Image(systemName: provider.iconName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.7))
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(provider.label)
                        .fontWeight(.medium)

                    if store.isConnected(provider) {
                        AILiveBadge()
                    }
                }

                if let account = store.account(for: provider) {
                    Text(account.accountLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text(provider.signInHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let error = store.error(for: provider) {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 8)

            if store.isSyncing(provider) {
                ProgressView()
                    .controlSize(.small)
            } else if store.isConnected(provider) {
                Button("Refresh now") {
                    Task { await store.fetchLive(provider: provider, force: true) }
                }
                .controlSize(.small)

                Button("Sign out") {
                    store.disconnect(provider)
                }
                .controlSize(.small)
                .foregroundStyle(.secondary)
            } else {
                Button(store.error(for: provider) == nil ? "Sign in" : "Sign in again") {
                    store.connect(provider)
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
            }
        }
    }

    // MARK: Overview

    private var overviewSection: some View {
        Section {
            Defaults.Toggle(key: .showAITab) {
                Label("Show AI Usage tab in the notch", systemImage: "sparkles")
            }

            if showAITab {
                preview
            }
        } header: {
            Text("Overview")
        } footer: {
            Text("Signed-in providers appear automatically. Manual plans stay out of the notch unless you turn them on below.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Notch preview")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            if previewEntries.isEmpty {
                Text("No plans visible")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.45))
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                AIUsageCardStrip(entries: previewEntries, compact: compactCards)
                    .frame(height: 106)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.black)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: Display

    private var displaySection: some View {
        Section {
            Toggle("Sort by lowest remaining", isOn: $sortByLowest)
            Toggle("Compact cards", isOn: $compactCards)

            Picker("Meter color", selection: $colorStyle) {
                ForEach(AIUsageColorStyle.allCases) { style in
                    Text(style.label).tag(style)
                }
            }
            .pickerStyle(.segmented)

            Toggle("Show manual plans in the notch", isOn: $showManualPlans)
        } header: {
            Text("Display")
        } footer: {
            Text("Sorting, card size, and meter color apply to the notch panel and the preview above.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Automation

    private var automationSection: some View {
        Section {
            Toggle("Reset plans automatically", isOn: $autoReset)

            Toggle("Notify when a plan runs low", isOn: $lowUsageAlerts)
                .onChange(of: lowUsageAlerts) { _, enabled in
                    if enabled {
                        store.requestAlertAuthorization()
                    }
                }

            if lowUsageAlerts {
                HStack(spacing: 10) {
                    Text("Alert at")
                    Slider(value: $lowThreshold, in: 5...50, step: 5)
                    Text("\(Int(lowThreshold))%")
                        .monospacedDigit()
                        .frame(width: 38, alignment: .trailing)
                }

                Button("Send test notification") {
                    store.sendTestAlert()
                }
            }
        } header: {
            Text("Automation")
        } footer: {
            Text("When a window ends, the plan returns to 100% and its countdown advances automatically. Low-usage alerts are sent once per window.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Tracked providers

    private var trackedSection: some View {
        Section {
            if store.entries.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(.secondary)
                    Text("No AI plans added yet")
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.vertical, 4)
            }

            ForEach(store.entries) { entry in
                AIUsageEntryEditor(
                    entry: binding(for: entry.id),
                    isLive: store.isConnected(entry.provider),
                    isSyncing: store.isSyncing(entry.provider),
                    error: store.error(for: entry.provider),
                    onRefresh: {
                        Task { await store.fetchLive(provider: entry.provider, force: true) }
                    },
                    onRemove: { store.remove(id: entry.id) }
                )
            }

            Menu {
                ForEach(availableProviders) { provider in
                    Button {
                        store.add(provider)
                        if store.accounts[provider] == nil {
                            showManualPlans = true
                        }
                    } label: {
                        Label(provider.label, systemImage: provider.iconName)
                    }
                }
            } label: {
                Label("Add plan", systemImage: "plus.circle.fill")
            }
            .disabled(availableProviders.isEmpty)
        } header: {
            HStack {
                Text("Tracked plans")
                Spacer()
                Text("\(store.entries.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } footer: {
            Text("Select a plan to view live usage or adjust it manually.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Maintenance

    private var maintenanceSection: some View {
        Section {
            Menu {
                Button("Mark all plans as full") {
                    store.markAllFull()
                }
                Button("Restart all countdowns") {
                    store.restartCountdowns()
                }
                Button("Restore default providers") {
                    store.restoreDefaults()
                }
            } label: {
                Text("Maintenance actions")
            }
        } footer: {
            Text("These actions apply to every tracked plan.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func binding(for id: UUID) -> Binding<AIUsageEntry> {
        Binding(
            get: {
                store.entry(with: id) ?? AIUsageEntry(provider: .claude)
            },
            set: { newValue in
                store.update(id: id) { $0 = newValue }
            }
        )
    }
}

private struct AIUsageEntryEditor: View {
    @Binding var entry: AIUsageEntry
    let isLive: Bool
    let isSyncing: Bool
    let error: String?
    let onRefresh: () -> Void
    let onRemove: () -> Void

    @Default(.aiLowUsageThreshold) private var lowThreshold
    @State private var isExpanded = false

    private var resetEnabled: Binding<Bool> {
        Binding(
            get: { entry.resetDate != nil },
            set: { enabled in
                entry.resetDate = enabled
                    ? (entry.resetDate ?? entry.defaultResetDate)
                    : nil
            }
        )
    }

    private var resetDate: Binding<Date> {
        Binding(
            get: { entry.resetDate ?? entry.defaultResetDate },
            set: { entry.resetDate = $0 }
        )
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                if isLive {
                    liveDetails
                } else {
                    manualDetails
                }

                HStack {
                    Button(action: onRemove) {
                        Label("Remove", systemImage: "trash")
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)

                    Spacer()

                    Text(isLive ? "Live from your account" : "Window: \(entry.provider.resetIntervalLabel)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
            }
            .padding(.vertical, 6)
        } label: {
            rowLabel
        }
    }

    @ViewBuilder
    private var liveDetails: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.primary.opacity(0.7))
                Text(entry.lastSyncDate == nil ? "Checking your account…" : "Synced automatically")
                    .font(.caption.weight(.medium))

                if let last = entry.lastSyncDate {
                    Text("· \(last.formatted(.relative(presentation: .named)))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button(isSyncing ? "Refreshing…" : "Refresh now", action: onRefresh)
                    .controlSize(.small)
                    .disabled(isSyncing)
            }

            if let account = entry.accountLabel {
                LabeledContent("Account", value: account)
                    .font(.caption)
            }

            LabeledContent("Plan", value: entry.displayPlanName)
                .font(.caption)

            LabeledContent("Remaining", value: "\(Int(entry.clampedPercent.rounded()))%")
                .font(.caption)

            if let reset = entry.resetDate {
                LabeledContent(
                    "Resets",
                    value: reset.formatted(.dateTime.weekday(.abbreviated).hour().minute())
                )
                .font(.caption)
            }

            if let error, !error.isEmpty {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var manualDetails: some View {
        if entry.provider.supportsLiveUsage {
            Text("Sign in from Accounts above to keep this plan in sync automatically.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        TextField(
            "Plan name",
            text: $entry.planName,
            prompt: Text(entry.provider.defaultPlanName)
        )
        .textFieldStyle(.roundedBorder)

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Remaining")
                Spacer()
                Text("\(Int(entry.clampedPercent.rounded()))%")
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }

            Slider(value: $entry.percentRemaining, in: 0...100, step: 1)
                .tint(.primary)

            HStack(spacing: 6) {
                ForEach([100, 75, 50, 25, 0], id: \.self) { value in
                    Button("\(value)%") {
                        entry.percentRemaining = Double(value)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }

        VStack(alignment: .leading, spacing: 8) {
            Toggle("Reset time", isOn: resetEnabled)

            if entry.resetDate != nil {
                HStack(spacing: 8) {
                    DatePicker(
                        "",
                        selection: resetDate,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .labelsHidden()

                    Button("In \(entry.provider.resetIntervalLabel)") {
                        entry.resetDate = entry.defaultResetDate
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()

                    Button("Clear") {
                        entry.resetDate = nil
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
    }

    private var rowLabel: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                Image(systemName: entry.provider.iconName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.7))
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(entry.provider.label)
                        .fontWeight(.medium)

                    if isLive {
                        AILiveBadge()
                    }

                    if entry.isLow(threshold: lowThreshold) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.primary.opacity(0.7))
                    }

                    if error != nil {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.primary.opacity(0.7))
                    }
                }

                HStack(spacing: 4) {
                    Text(entry.displayPlanName)
                    Text("·")
                    Text(entry.resetText)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text("\(Int(entry.clampedPercent.rounded()))%")
                .font(.system(.caption, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(Color.primary.opacity(0.07))
                )

            Toggle("", isOn: $entry.enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .help(entry.enabled ? "Hide from the notch" : "Show in the notch")
        }
    }
}

// MARK: - Sign-in sheet

struct AISignInSheet: View {
    let prompt: AISignInPrompt
    let onCancel: () -> Void

    @Environment(\.openURL) private var openURL

    private var provider: AIProvider { prompt.provider }

    private var title: String {
        switch prompt {
        case .browser:
            return "Sign in to \(provider.label)"
        case .deviceCode:
            return "Connect \(provider.label)"
        }
    }

    private var subtitle: String {
        switch prompt {
        case .browser:
            return "A browser window is open. Finish signing in there."
        case .deviceCode:
            return "Enter the code below on \(provider.label)’s website."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                    Image(systemName: provider.iconName)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.7))
                }
                .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.title3.weight(.semibold))
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            switch prompt {
            case .browser(_, let url):
                VStack(alignment: .leading, spacing: 10) {
                    Text("Your browser should have opened automatically. If it didn’t, open it again below.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button("Open browser again") {
                        openURL(url)
                    }
                }

            case .deviceCode(_, let userCode, let url):
                VStack(alignment: .leading, spacing: 10) {
                    Text("Enter this code on the website:")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    Text(userCode)
                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )

                    Button(openButtonTitle(for: url)) {
                        openURL(url)
                    }
                }
            }

            HStack(spacing: 9) {
                ProgressView()
                    .controlSize(.small)
                Text("Waiting for approval…")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(22)
        .frame(width: 430)
        .interactiveDismissDisabled()
    }

    private func openButtonTitle(for url: URL) -> String {
        switch provider {
        case .copilot: return "Open GitHub"
        case .codex:   return "Open ChatGPT"
        case .claude:  return "Open Claude"
        case .antigravity: return "Open Google"
        default: return "Open Provider"
        }
    }
}
