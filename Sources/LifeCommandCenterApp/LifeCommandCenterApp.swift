import AppKit
import LifeCommandCenterCore
import SwiftUI

@main
struct LifeCommandCenterApp: App {
    @State private var model = LCCAppModel()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("Life Command Center") {
            MainContentView(model: model)
                .frame(minWidth: 1080, minHeight: 720)
                .onAppear {
                    model.start()
                }
        }
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Command Center") {
                Button("Refresh Wind, Tide & Calendar") {
                    model.reloadDerivedState()
                    model.refreshCalendar()
                    Task { await model.refreshWeather() }
                }
                .keyboardShortcut("r", modifiers: .command)

                Button("Settings…") {
                    model.showingSettings = true
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}

private struct MainContentView: View {
    @Bindable var model: LCCAppModel

    var body: some View {
        NavigationSplitView {
            List(LCCSidebarTab.allCases, selection: $model.selectedTab) { tab in
                Label(tab.rawValue, systemImage: tab.symbol)
                    .tag(tab)
            }
            .navigationTitle("LIFE_OS")
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(StateStore.dateKey(for: model.now))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if let active = model.activeSession {
                        Text("⏱ \(active.projectName) (\(model.activeSessionElapsedString()))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.blue)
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
                        model.reloadDerivedState()
                        model.refreshCalendar()
                        Task { await model.refreshWeather() }
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .disabled(model.isRefreshingWeather)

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
        .frame(width: 440, height: 390)
    }
}
