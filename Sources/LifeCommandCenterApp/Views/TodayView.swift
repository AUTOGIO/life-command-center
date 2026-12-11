import LifeCommandCenterCore
import SwiftUI

struct TodayView: View {
    @Bindable var model: LCCAppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                nudgeBanner
                if model.settings.shoulderDaysLeft > 0 {
                    shoulderRecoveryBar
                }
                verdictCard
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) {
                        scheduleSection
                        calendarSection
                    }
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 16) {
                        habitsSection
                        projectsSection
                        moodAndNotesSection
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(24)
        }
        .navigationTitle("Today")
    }

    private var nudgeBanner: some View {
        HStack(spacing: 12) {
            Text(model.nudge.icon)
                .font(.title2)
            Text(model.nudge.message)
                .font(.callout.weight(.medium))
            Spacer()
            ForEach(model.nudge.tags, id: \.self) { tag in
                Text(tag)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.accentColor.opacity(0.16))
                    .clipShape(Capsule())
            }
        }
        .padding(14)
        .background(.background.secondary)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var shoulderRecoveryBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("SHOULDER RECOVERY · \(model.settings.shoulderDaysLeft) DAY(S) LEFT")
                    .font(.caption.bold())
                    .foregroundStyle(.orange)
                Text("Muay Thai is locked until cleared.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("-1 Day") {
                model.decrementShoulder()
            }
            .buttonStyle(.bordered)
            Button("Healed") {
                model.healShoulder()
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
        }
        .padding(12)
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var verdictCard: some View {
        let stateColor: Color = {
            switch model.verdict.state {
            case .go: return .green
            case .nogo: return .orange
            case .blocked: return .red
            case .checking: return .blue
            }
        }()

        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.verdict.headline)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(stateColor)
                Text(model.verdict.reason)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Text(model.verdict.badgeText)
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(stateColor.opacity(0.2))
                    .foregroundStyle(stateColor)
                    .clipShape(Capsule())
                Button(model.settings.kiteStatus == .ready ? "Kites: Ready" : "Kites: Repair (Tap)") {
                    model.toggleKiteStatus()
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
        }
        .padding(16)
        .background(stateColor.opacity(0.08))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(stateColor.opacity(0.35), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var scheduleSection: some View {
        GroupBox("Daily Blocks (Fortaleza)") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(ConditionsAndNudgeEngine.scheduleBlocks.enumerated()), id: \.element.id) { idx, block in
                    let active = idx == model.currentBlockIdx
                    HStack(spacing: 10) {
                        Text(block.time)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(active ? Color.accentColor : Color.secondary)
                            .frame(width: 44, alignment: .leading)
                        Text(block.icon)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(block.name)
                                .font(.callout.weight(active ? .bold : .regular))
                            Text(block.detail)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if active {
                            Text("NOW")
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.2))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(.vertical, 3)
                    .padding(.horizontal, 6)
                    .background(active ? Color.accentColor.opacity(0.09) : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var calendarSection: some View {
        GroupBox("macOS Calendar (Today)") {
            if model.calendarAccess == .notDetermined {
                HStack {
                    Text("Connect macOS Calendar to display real iCloud & Google events.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Grant Access") {
                        model.requestCalendarAccess()
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.vertical, 6)
            } else if model.calendarAccess == .denied {
                Text("Calendar permission denied in System Settings → Privacy & Security.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            } else if model.calendarEvents.isEmpty {
                Text("No Calendar events scheduled for today.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(model.calendarEvents) { ev in
                        HStack {
                            Text(ev.isAllDay ? "All day" : ev.startDate.formatted(date: .omitted, time: .shortened))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 56, alignment: .leading)
                            Text(ev.title)
                                .font(.callout)
                            Spacer()
                            Text(ev.calendarTitle)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var habitsSection: some View {
        GroupBox("Habits & 28-Day Heatmap") {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(model.habitSnapshots) { snap in
                    Button {
                        model.toggleHabit(snap.habit.id)
                    } label: {
                        HStack {
                            Image(systemName: snap.habit.blocked ? "lock.fill" : (snap.doneToday ? "checkmark.circle.fill" : "circle"))
                                .foregroundStyle(snap.habit.blocked ? .orange : (snap.doneToday ? .green : .secondary))
                            Text("\(snap.habit.emoji) \(snap.habit.name)")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(snap.habit.blocked ? "Locked" : "\(snap.streakDays)d streak")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(snap.habit.blocked)
                }

                Divider()

                LazyVGrid(columns: Array(repeating: GridItem(.fixed(14), spacing: 4), count: 14), spacing: 4) {
                    ForEach(model.heatmap28) { cell in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(heatmapColor(completed: cell.completedCount, available: cell.availableCount))
                            .frame(width: 14, height: 14)
                            .help("\(cell.dateKey): \(cell.completedCount)/\(cell.availableCount)")
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func heatmapColor(completed: Int, available: Int) -> Color {
        guard completed > 0, available > 0 else { return Color.secondary.opacity(0.18) }
        let ratio = Double(completed) / Double(available)
        if ratio >= 0.99 { return .green }
        if ratio >= 0.5 { return .green.opacity(0.6) }
        return .green.opacity(0.32)
    }

    private var projectsSection: some View {
        GroupBox("AI Projects & Deep-Work Timer") {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(model.projects) { project in
                    let isRunning = model.activeSession?.projectId == project.id
                    HStack {
                        Circle()
                            .fill(priorityColor(project.priority))
                            .frame(width: 8, height: 8)
                        Text(project.name)
                            .font(.callout)
                        Spacer()
                        if isRunning {
                            Text(model.activeSessionElapsedString())
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.blue)
                        }
                        Button {
                            model.toggleSession(for: project)
                        } label: {
                            Image(systemName: isRunning ? "stop.fill" : "play.fill")
                        }
                        .buttonStyle(.bordered)

                        Button {
                            model.removeProject(project.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 8) {
                    TextField("Add AI project…", text: $model.newProjectName)
                        .textFieldStyle(.roundedBorder)
                    Picker("", selection: $model.newProjectPriority) {
                        Text("High").tag(ProjectPriority.high)
                        Text("Med").tag(ProjectPriority.medium)
                        Text("Low").tag(ProjectPriority.low)
                    }
                    .frame(width: 80)
                    Button("Add") {
                        model.addProject()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func priorityColor(_ p: ProjectPriority) -> Color {
        switch p {
        case .high: return .red
        case .medium: return .orange
        case .low: return .green
        }
    }

    private var moodAndNotesSection: some View {
        GroupBox("Mood & Daily Notes") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text("Mood:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(["🔥", "💪", "😌", "😴", "🤕"], id: \.self) { emoji in
                        Button(emoji) {
                            model.setMood(emoji)
                        }
                        .buttonStyle(.bordered)
                        .tint(model.selectedMood == emoji ? .accentColor : .secondary)
                    }
                }

                TextEditor(text: Binding(
                    get: { model.notesText },
                    set: { model.saveNotes($0) }
                ))
                .font(.callout)
                .frame(height: 90)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.2)))
            }
            .padding(.vertical, 4)
        }
    }
}
