import AppKit
import GMTBrandKit
import LifeCommandCenterCore
import SwiftUI

@main
struct LifeCommandCenterApp: App {
    @State private var model = LCCAppModel.shared

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("Life Command Center", id: "main") {
            ZoomedContent(scale: model.fontScale) {
                MainContentView(model: model)
                    .environment(\.lccPalette, model.palette)
            }
                .frame(minWidth: 1080, minHeight: 720)
                .preferredColorScheme(model.colorMode == .bloomberg ? .dark : nil)
                .tint(model.palette.accent)
                .background(model.palette.background)
                .companyBrandWatermark(corner: .bottomLeading)
                .onAppear {
                    model.start()
                }
        }
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Command Center") {
                Button("Refresh Wind, Tide, Calendar & Reminders") {
                    model.reloadDerivedState()
                    model.refreshCalendar()
                    model.refreshPulse()
                    model.refreshCockpit()
                    Task {
                        await model.refreshReminders()
                        await model.refreshWeather()
                    }
                }
                .keyboardShortcut("r", modifiers: .command)

                Button("Export Today to Obsidian") {
                    _ = model.exportTodayToObsidian()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])

                Button(model.colorMode == .bloomberg ? "Use Standard Colors" : "Use Bloomberg Colors") {
                    model.toggleBloombergPalette()
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])

                Button("Settings…") {
                    model.showingSettings = true
                }
                .keyboardShortcut(",", modifiers: .command)

                Divider()

                Button("Larger Text") {
                    model.increaseFontScale()
                }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(!model.canIncreaseFontScale)

                Button("Smaller Text") {
                    model.decreaseFontScale()
                }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(!model.canDecreaseFontScale)

                Button("Actual Size") {
                    model.resetFontScale()
                }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(model.isDefaultFontScale)
            }
        }

        MenuBarExtra {
            LCCMenuBarView(model: model)
                .environment(\.lccPalette, model.palette)
                .preferredColorScheme(model.colorMode == .bloomberg ? .dark : nil)
        } label: {
            Text(model.menuBarLabel)
                .monospacedDigit()
        }
        .menuBarExtraStyle(.window)
    }
}

/// Scales content and keeps hit-testing aligned with the drawn controls.
private struct ZoomedContent<Content: View>: View {
    let scale: CGFloat
    @ViewBuilder var content: () -> Content

    var body: some View {
        GeometryReader { proxy in
            let safeScale = max(scale, 0.01)
            content()
                .frame(
                    width: proxy.size.width / safeScale,
                    height: proxy.size.height / safeScale
                )
                .scaleEffect(safeScale, anchor: .topLeading)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
    }
}

struct MainContentView: View {
    @Bindable var model: LCCAppModel
    @State private var selection: CommandSelection

    init(model: LCCAppModel, selection: CommandSelection = CommandSelection(date: Date())) {
        self.model = model
        _selection = State(initialValue: selection)
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $model.selectedTab) {
                Section("Workspaces") {
                    ForEach(LCCSidebarTab.allCases) { tab in
                        Label(tab.rawValue, systemImage: tab.symbol).tag(tab)
                    }
                }
                Section("Feeds") {
                    ForEach(["All", "Tide", "Wind", "Habits"], id: \.self) { feed in
                        Button {
                            selection.selectedFeed = feed
                            model.selectedTab = .command
                        } label: {
                            Label(feed, systemImage: "circle.fill")
                                .foregroundStyle(selection.selectedFeed == feed ? CommandTokens.cyan : .secondary)
                        }.buttonStyle(.plain)
                    }
                }
                Section("Habits") {
                    ForEach(model.habitSnapshots) { habit in
                        Button {
                            selection.selectedHabitID = habit.id
                            model.selectedTab = .command
                        } label: {
                            Label(habit.habit.name, systemImage: "circle.fill")
                                .foregroundStyle(habit.habit.blocked ? CommandTokens.amber : CommandTokens.cyan)
                        }.buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("LIFE_OS")
            .navigationSplitViewColumnWidth(min: 220, ideal: 230, max: 240)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(StateStore.dateKey(for: model.now))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if let active = model.activeSession {
                        Text("SESSION \(active.projectName) (\(model.activeSessionElapsedString()))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(model.palette.info)
                            .lineLimit(1)
                    } else {
                        Text("Verdict: \(model.verdict.badgeText)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ultraThinMaterial)
            }
        } detail: {
            Group {
                switch model.selectedTab {
                case .command:
                    CommandCenterView(model: model, selection: selection)
                case .habits:
                    TodayView(model: model)
                case .today:
                    TodayView(model: model)
                case .conditions:
                    ConditionsView(model: model)
                case .week:
                    WeekView(model: model)
                case .cockpit:
                    CockpitView(model: model)
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        model.decreaseFontScale()
                    } label: {
                        Label("Smaller Text", systemImage: "textformat.size.smaller")
                    }
                    .disabled(!model.canDecreaseFontScale)
                    .help("Decrease text size")

                    Button {
                        model.increaseFontScale()
                    } label: {
                        Label("Larger Text", systemImage: "textformat.size.larger")
                    }
                    .disabled(!model.canIncreaseFontScale)
                    .help("Increase text size")

                    Button {
                        model.reloadDerivedState()
                        model.refreshCalendar()
                        model.refreshPulse()
                        model.refreshCockpit()
                        Task {
                            await model.refreshReminders()
                            await model.refreshWeather()
                        }
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .disabled(model.isRefreshingWeather)

                    Button {
                        model.toggleBloombergPalette()
                    } label: {
                        Label(model.colorMode.buttonTitle, systemImage: "paintpalette")
                    }

                    Button {
                        model.showingSettings = true
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $model.showingSettings) {
                SettingsSheetView(initial: model.settings) { updated in
                    model.saveSettings(updated)
                } onCancel: {
                    model.showingSettings = false
                }
            }
        }
        .background(model.colorMode == .bloomberg ? model.palette.background : Color.clear)
    }
}

private struct SettingsSheetView: View {
    @State var draft: LCCSettings
    let onSave: (LCCSettings) -> Void
    let onCancel: () -> Void

    init(initial: LCCSettings, onSave: @escaping (LCCSettings) -> Void, onCancel: @escaping () -> Void) {
        _draft = State(initialValue: initial)
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Life Command Center Settings")
                .font(.title3.bold())

            Form {
                TextField("Spot Latitude", value: $draft.lat, format: .number)
                TextField("Spot Longitude", value: $draft.lon, format: .number)
                TextField("Min Wind (kt)", value: $draft.minWindKt, format: .number)
                TextField("Max Gusts (kt)", value: $draft.maxGustsKt, format: .number)
                TextField("Max Tide (m)", value: $draft.maxTideM, format: .number)
                Stepper("Shoulder Recovery: \(draft.shoulderDaysLeft) day(s)", value: $draft.shoulderDaysLeft, in: 0...60)
                Picker("Kite Status", selection: $draft.kiteStatus) {
                    ForEach(KiteStatus.allCases, id: \.self) { status in
                        Text(status.label).tag(status)
                    }
                }
                Toggle("Notify when GO KITE opens", isOn: $draft.enableKiteNotifications)
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                Button("Save") { onSave(draft) }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 440, height: 430)
    }
}
