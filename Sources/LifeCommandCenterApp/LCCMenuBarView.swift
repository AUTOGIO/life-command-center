import LifeCommandCenterCore
import SwiftUI

struct LCCMenuBarView: View {
    @Bindable var model: LCCAppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.verdict.badgeText)
                        .font(.headline.bold())
                    Text(model.verdict.reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer()
                if let tide = model.tideReading {
                    Text("\(tide.formattedHeight) \(tide.trend.arrow)")
                        .font(.caption.monospacedDigit().bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.blue.opacity(0.15))
                        .clipShape(Capsule())
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Habits")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                ForEach(model.habitSnapshots) { snap in
                    Button {
                        model.toggleHabit(snap.habit.id)
                    } label: {
                        HStack {
                            Image(systemName: snap.habit.blocked ? "lock.fill" : (snap.doneToday ? "checkmark.circle.fill" : "circle"))
                                .foregroundStyle(snap.habit.blocked ? .orange : (snap.doneToday ? .green : .secondary))
                            Text(snap.habit.name)
                                .font(.callout)
                            Spacer()
                            Text("\(snap.streakDays)d")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(snap.habit.blocked)
                }
            }

            if model.reminderAccess == .authorized {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text("Reminders (\(model.openRemindersCount))")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)

                    let nonZeroDivs = model.reminderListDivisions.filter { !$0.items.isEmpty }
                    if !nonZeroDivs.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(nonZeroDivs) { div in
                                    Text("\(div.title): \(div.items.count)")
                                        .font(.caption2.monospacedDigit())
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.secondary.opacity(0.14))
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }

                    let topItems = model.reminderBands.flatMap(\.items).prefix(4)
                    if topItems.isEmpty {
                        Text("No open reminders due soon.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(topItems)) { item in
                            Button {
                                model.completeReminder(item)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "circle")
                                        .font(.caption)
                                        .foregroundStyle(.blue)
                                    Text(item.title)
                                        .font(.caption)
                                        .lineLimit(1)
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if let pulse = model.pulseSummary {
                Divider()
                HStack {
                    Text("ProjectPulse: \(pulse.attentionCount) attention")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Daily Pulse") {
                        model.openDailyPulse()
                    }
                    .font(.caption)
                    .buttonStyle(.borderless)
                }
            }

            if let active = model.activeSession {
                Divider()
                HStack {
                    Text("SESSION \(active.projectName) (\(model.activeSessionElapsedString()))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.blue)
                    Spacer()
                    Button("Stop") {
                        model.stopActiveSession()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            Divider()

            HStack {
                Button("Open Window") {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button("Export Obsidian") {
                    _ = model.exportTodayToObsidian()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(model.colorMode.buttonTitle) {
                    model.toggleBloombergPalette()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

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
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(14)
        .frame(width: 320)
        .background(model.colorMode == .bloomberg ? model.palette.background : Color.clear)
        .onAppear {
            model.start()
        }
    }
}
