import AppKit
import LifeCommandCenterCore
import SwiftUI

struct CockpitView: View {
    @Bindable var model: LCCAppModel
    @State private var query: String = ""
    @FocusState private var searchFocused: Bool

    private var filteredItems: [InstalledAppItem] {
        NativeAppsBridge.filter(model.installedApps, query: query)
    }

    private var groupedItems: [CompanionCategoryGroup] {
        NativeAppsBridge.grouped(filteredItems)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                healthStrip
                pulseSection
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    shortcutRow(title: "Pinned", items: model.cockpitPinnedItems, empty: "Pin companions with the star on a card. Cmd-1…9 opens the first nine.")
                    shortcutRow(title: "Recent", items: Array(model.cockpitRecentItems.prefix(6)), empty: "Opened companions show up here.")
                }
                catalog
            }
            .padding(24)
        }
        .navigationTitle("System Cockpit")
        .onAppear {
            model.refreshCockpit()
            searchFocused = true
        }
        .background { pinShortcuts }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Apple-Native Personal OS Suite")
                    .font(.title2.bold())
                Text("Apps, launchers, and CLI tools from ~/Applications/my-apps.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                TextField("Search companions…", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 240)
                    .focused($searchFocused)
                    .onSubmit { openTopMatch() }
                Text("\(filteredItems.count) of \(model.installedApps.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var healthStrip: some View {
        let appCount = model.installedApps.filter { $0.kind == .app }.count
        let pulseValue: String = {
            guard let pulse = model.pulseSummary else { return "—" }
            return pulse.isStale ? "\(pulse.attentionCount) · stale" : "\(pulse.attentionCount)"
        }()
        return LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 5),
            spacing: 12
        ) {
            CockpitKPI(title: "Companion apps", value: "\(appCount)", subtitle: "in my-apps")
            CockpitKPI(
                title: "Pulse attention",
                value: pulseValue,
                subtitle: model.pulseSummary.map { "\($0.localGit) local repos" } ?? "status.json missing"
            )
            CockpitKPI(
                title: "Deep work",
                value: model.activeSession == nil ? "Idle" : model.activeSessionElapsedString(),
                subtitle: model.activeSession?.projectName ?? "No active session"
            )
            CockpitKPI(
                title: "Overdue reminders",
                value: model.reminderAccess == .authorized ? "\(model.overdueRemindersCount)" : "—",
                subtitle: model.reminderAccess == .authorized ? "Apple Reminders" : "Reminders not connected"
            )
            CockpitKPI(
                title: "my-apps install",
                value: model.myAppsInstallStamp ?? "—",
                subtitle: "Last generated README stamp"
            )
        }
    }

    private var pulseSection: some View {
        GroupBox("Workspace Pulse") {
            if let pulse = model.pulseSummary {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("\(pulse.attentionCount) repo(s) need attention · \(pulse.localGit) local")
                            .font(.callout.weight(.medium))
                        Spacer()
                        if pulse.isStale {
                            Text("OLDER THAN TODAY")
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.18))
                                .foregroundStyle(.orange)
                                .clipShape(Capsule())
                        }
                        Button("Open Daily Pulse") {
                            model.openDailyPulse()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    if pulse.attentionRepos.isEmpty {
                        Text("All local repositories are clean.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(pulse.attentionRepos.prefix(6)) { repo in
                            HStack(spacing: 8) {
                                Text(repo.name)
                                    .font(.callout)
                                    .lineLimit(1)
                                Text(repo.branch)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                Text("(\(repo.changes))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.orange)
                                Spacer()
                                Button {
                                    model.startSessionForPulseRepo(repo)
                                } label: {
                                    Label("Focus", systemImage: "play.fill")
                                        .font(.caption2)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            } else {
                HStack {
                    Text("ProjectPulse status.json not found.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Open Daily Pulse") {
                        model.openDailyPulse()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func shortcutRow(title: String, items: [InstalledAppItem], empty: String) -> some View {
        GroupBox(title) {
            if items.isEmpty {
                Text(empty)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                            Button {
                                model.openApp(item)
                            } label: {
                                HStack(spacing: 6) {
                                    companionIcon(item)
                                        .frame(width: 16, height: 16)
                                    Text(item.name)
                                        .lineLimit(1)
                                    if title == "Pinned", idx < 9 {
                                        Text("⌘\(idx + 1)")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(!item.isInstalled)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private var catalog: some View {
        VStack(alignment: .leading, spacing: 16) {
            if groupedItems.isEmpty {
                ContentUnavailableView(
                    "No matching companions",
                    systemImage: "square.grid.2x2",
                    description: Text("Try a different search, or reinstall my-apps.")
                )
                .frame(maxWidth: .infinity, minHeight: 180)
            } else {
                ForEach(groupedItems) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(group.category.title)
                                .font(.headline)
                            Text("\(group.items.count)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            if group.category == .finance {
                                Text("Launch only")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.secondary.opacity(0.14))
                                    .clipShape(Capsule())
                            }
                        }
                        LazyVGrid(
                            columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3),
                            spacing: 14
                        ) {
                            ForEach(group.items) { item in
                                companionCard(item)
                            }
                        }
                    }
                }
            }
        }
    }

    private func companionCard(_ item: InstalledAppItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                companionIcon(item)
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.headline)
                        .lineLimit(1)
                    Text("\(item.kind.label) · \(item.category.title)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    model.toggleCockpitPin(item)
                } label: {
                    Image(systemName: model.isCockpitPinned(item) ? "star.fill" : "star")
                        .foregroundStyle(model.isCockpitPinned(item) ? .yellow : .secondary)
                }
                .buttonStyle(.plain)
                .help(model.isCockpitPinned(item) ? "Unpin" : "Pin")
            }

            Text(statusLine(for: item))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            if item.name == "Daily Pulse", let pulse = model.pulseSummary {
                Text("\(pulse.attentionCount) attention · \(pulse.localGit) local repos")
                    .font(.caption2)
                    .foregroundStyle(pulse.attentionCount > 0 ? .orange : .green)
            }

            HStack(spacing: 6) {
                Button("Open") {
                    model.openApp(item)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(!item.isInstalled)

                Button("Reveal") {
                    model.revealCompanion(item)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Copy path") {
                    model.copyCompanionPath(item)
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
                Spacer()
            }
        }
        .padding(14)
        .background(.background.secondary)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func statusLine(for item: InstalledAppItem) -> String {
        var parts: [String] = []
        if !item.isInstalled {
            parts.append("Not installed")
        } else if item.kind == .app, model.isCompanionRunning(item) {
            parts.append("Running")
        } else {
            parts.append(item.isFinanceLauncher ? "Launch only" : "Installed")
        }
        if let version = item.bundleVersion, !version.isEmpty {
            parts.append("v\(version)")
        }
        if let modified = item.modifiedAt {
            parts.append(modified.formatted(date: .abbreviated, time: .omitted))
        }
        if let scan = model.lastScanDate(for: item) {
            parts.append("Last scan \(scan.formatted(date: .abbreviated, time: .shortened))")
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func companionIcon(_ item: InstalledAppItem) -> some View {
        if item.kind == .app {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.path))
                .resizable()
                .aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: item.kind == .launcher ? "terminal" : "chevron.left.forwardslash.chevron.right")
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var pinShortcuts: some View {
        let pinned = Array(model.cockpitPinnedItems.prefix(9))
        return ZStack {
            ForEach(Array(pinned.enumerated()), id: \.element.id) { idx, item in
                Button("") {
                    model.openApp(item)
                }
                .keyboardShortcut(KeyEquivalent(Character("\(idx + 1)")), modifiers: .command)
                .opacity(0)
                .frame(width: 0, height: 0)
            }
        }
    }

    private func openTopMatch() {
        guard let first = filteredItems.first(where: \.isInstalled) else { return }
        model.openApp(first)
    }
}

private struct CockpitKPI: View {
    let title: String
    let value: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.bold().monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
