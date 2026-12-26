import LifeCommandCenterCore
import SwiftUI

struct TodayView: View {
    @Bindable var model: LCCAppModel
    @State private var pendingDeleteListTitle: String?
    @State private var showingScheduleEditor = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                nudgeBanner
                if let banner = model.statusBannerMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.blue)
                        Text(banner)
                            .font(.caption)
                        Spacer()
                        Button("Dismiss") {
                            model.statusBannerMessage = nil
                        }
                        .buttonStyle(.borderless)
                        .font(.caption)
                    }
                    .padding(10)
                    .background(Color.blue.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                if model.settings.shoulderDaysLeft > 0 {
                    shoulderRecoveryBar
                }
                verdictCard
                remindersSection
                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 12) {
                        scheduleSection
                        calendarSection
                    }
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 12) {
                        habitsSection
                        workspacePulseSection
                        projectsSection
                        moodAndNotesSection
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .navigationTitle("Today")
        .sheet(isPresented: $showingScheduleEditor) {
            ScheduleEditorSheet(blocks: model.scheduleBlocks) { updated in
                model.saveScheduleBlocks(updated)
                showingScheduleEditor = false
            } onCancel: {
                showingScheduleEditor = false
            }
        }
    }

    private var nudgeBanner: some View {
        HStack(spacing: 12) {
            Text(model.nudge.message)
                .font(.callout.weight(.semibold))
                .foregroundStyle(.white)
            Spacer()
            ForEach(model.nudge.tags, id: \.self) { tag in
                Text(tag)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color(lccHex: 0xC9A227).opacity(0.22))
                    .foregroundStyle(Color(lccHex: 0xE8C766))
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            LinearGradient(colors: [Color(lccHex: 0x0B2440), Color(lccHex: 0x07182E)], startPoint: .leading, endPoint: .trailing)
        )
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(lccHex: 0xC9A227).opacity(0.35), lineWidth: 1))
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
            Button("Remind me") {
                model.addShoulderClearReminder()
            }
            .buttonStyle(.bordered)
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
        let stateColor: Color = model.palette.verdict(model.verdict.state)
        let gold = Color(lccHex: 0xC9A227)

        return HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 3) {
                Text(model.verdict.headline)
                    .font(.system(size: 34, weight: .bold, design: .monospaced))
                    .foregroundStyle(stateColor)
                Text(model.verdict.reason)
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(2)
            }
            .layoutPriority(1)

            Spacer(minLength: 12)

            HStack(spacing: 10) {
                if let wind = model.currentWind {
                    metricChip(
                        label: "WIND",
                        value: String(format: "%.1f kt", wind.speedKt),
                        detail: "need \(String(format: "%.0f", model.settings.minWindKt))+ · gusts \(String(format: "%.0f", wind.gustsKt))",
                        tint: model.verdict.windOk == true ? model.palette.ok : model.palette.warn
                    )
                }
                if let tide = model.tideReading {
                    metricChip(
                        label: "TIDE",
                        value: tide.formattedHeight,
                        detail: "max \(String(format: "%.1f", model.settings.maxTideM))m",
                        tint: model.verdict.tideOk == true ? model.palette.ok : model.palette.warn
                    )
                }
            }

            VStack(alignment: .trailing, spacing: 7) {
                Text(model.verdict.badgeText)
                    .font(.caption.bold())
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(stateColor.opacity(0.22))
                    .foregroundStyle(stateColor)
                    .overlay(Capsule().stroke(stateColor.opacity(0.55), lineWidth: 1))
                    .clipShape(Capsule())
                Button(model.settings.kiteStatus == .ready ? "Kites: Ready" : "Kites: Repair (Tap)") {
                    model.toggleKiteStatus()
                }
                .buttonStyle(.borderless)
                .font(.caption.weight(.medium))
                .foregroundStyle(Color(lccHex: 0xE8C766))
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(
            LinearGradient(colors: [Color(lccHex: 0x0D2A4A), Color(lccHex: 0x07182E)], startPoint: .leading, endPoint: .trailing)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(gold.opacity(0.5), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func metricChip(label: String, value: String, detail: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2.bold())
                .foregroundStyle(Color(lccHex: 0xE8C766))
            Text(value)
                .font(.title3.monospacedDigit().bold())
                .foregroundStyle(.white)
            Text(detail)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.white.opacity(0.62))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.06))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(tint.opacity(0.45), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var scheduleSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(model.scheduleBlocks.enumerated()), id: \.element.id) { idx, block in
                    let active = idx == model.currentBlockIdx
                    HStack(spacing: 10) {
                        Text(block.time)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(active ? Color.accentColor : Color.secondary)
                            .frame(width: 44, alignment: .leading)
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
                    .padding(.vertical, 2)
                    .padding(.horizontal, 6)
                    .background(active ? Color.accentColor.opacity(0.09) : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            .padding(.vertical, 4)
        } label: {
            HStack {
                Text("Daily Blocks (Fortaleza)")
                Spacer()
                Button("Customize") {
                    showingScheduleEditor = true
                }
            }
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

    private var remindersSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Label("Apple Reminders", systemImage: "checklist")
                        .font(.headline)

                    if model.reminderAccess == .authorized {
                        Text("\(model.openRemindersCount) open")
                            .font(.caption.monospacedDigit().bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.14))
                            .clipShape(Capsule())
                    }

                    Spacer()

                    if model.reminderAccess == .authorized {
                        if model.remindersDisplayMode == .byList {
                            Toggle("Show empty", isOn: Binding(
                                get: { model.showEmptySecondaryLists },
                                set: { model.setShowEmptySecondaryLists($0) }
                            ))
                            .toggleStyle(.checkbox)
                            .font(.caption)
                        }

                        Picker("", selection: $model.remindersDisplayMode) {
                            ForEach(RemindersDisplayMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 170)
                    }
                }

                if model.reminderAccess == .authorized {
                    HStack(spacing: 8) {
                        TextField("New list…", text: $model.newListTitle)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { model.createReminderList() }
                        Button("Add list") {
                            model.createReminderList()
                        }
                        .buttonStyle(.bordered)
                        .disabled(model.newListTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                if model.reminderAccess == .notDetermined {
                    HStack {
                        Text("Connect Apple Reminders to view your lists (To Do, Appointments, Computer, Supermarket, Home) and check off tasks here.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Grant Access") {
                            model.requestRemindersAccess()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 6)
                } else if model.reminderAccess == .denied {
                    HStack {
                        Text("Reminders permission denied in System Settings → Privacy & Security.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Settings") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Reminders") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.vertical, 6)
                } else {
                    if !model.reminderFocus.isEmpty {
                        focusHighlightsCard(model.reminderFocus)
                    }

                    if model.remindersDisplayMode == .byList {
                        LazyVGrid(
                            columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: max(1, min(model.reminderListDivisions.count, 4))),
                            alignment: .leading,
                            spacing: 12
                        ) {
                            ForEach(model.reminderListDivisions) { division in
                                reminderDivisionCard(division)
                            }
                        }
                    } else {
                        if model.reminderBands.isEmpty {
                            Text("No open reminders due in your ±5-day window.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 2)
                        } else {
                            VStack(alignment: .leading, spacing: 10) {
                                ForEach(model.reminderBands) { band in
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text("\(band.kind.title.uppercased()) (\(band.items.count))")
                                            .font(.caption2.bold())
                                            .foregroundStyle(bandTint(band.kind))

                                        ForEach(band.items.prefix(8)) { item in
                                            Button {
                                                model.completeReminder(item)
                                            } label: {
                                                HStack(spacing: 8) {
                                                    Image(systemName: "circle")
                                                        .foregroundStyle(bandTint(band.kind))
                                                    VStack(alignment: .leading, spacing: 1) {
                                                        Text(item.title)
                                                            .font(.callout)
                                                            .foregroundStyle(.primary)
                                                            .lineLimit(1)
                                                        Text(item.detailLabel(relativeTo: model.now))
                                                            .font(.caption2)
                                                            .foregroundStyle(.secondary)
                                                    }
                                                    Spacer()
                                                }
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Divider()

                    HStack(spacing: 8) {
                        TextField("Quick-add reminder…", text: $model.newReminderTitle)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { model.addQuickReminder() }

                        if !model.reminderLists.isEmpty {
                            Picker("", selection: $model.newReminderList) {
                                ForEach(model.reminderLists, id: \.self) { list in
                                    Text(list).tag(list)
                                }
                            }
                            .frame(width: 130)
                        }

                        Toggle("Due today", isOn: $model.newReminderDueToday)
                            .toggleStyle(.checkbox)
                            .font(.caption)

                        Button("Add") {
                            model.addQuickReminder()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.newReminderTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .padding(.vertical, 4)
        }
        .confirmationDialog(
            "Delete empty list?",
            isPresented: Binding(
                get: { pendingDeleteListTitle != nil },
                set: { if !$0 { pendingDeleteListTitle = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let title = pendingDeleteListTitle {
                    model.deleteReminderList(title)
                }
                pendingDeleteListTitle = nil
            }
            Button("Cancel", role: .cancel) {
                pendingDeleteListTitle = nil
            }
        } message: {
            Text("This removes '\(pendingDeleteListTitle ?? "")' from Apple Reminders. Lists with reminders cannot be deleted.")
        }
    }

    private func focusHighlightsCard(_ focus: ReminderFocusSummary) -> some View {
        HStack(alignment: .top, spacing: 12) {
            focusColumn(
                title: "URGENT",
                systemImage: "exclamationmark.triangle.fill",
                tint: .red,
                items: focus.urgent,
                emptyText: "Nothing urgent"
            )
            Divider()
            focusColumn(
                title: "TODAY",
                systemImage: "sun.max.fill",
                tint: .blue,
                items: focus.today,
                emptyText: "Nothing due today"
            )
        }
        .padding(10)
        .background(
            LinearGradient(
                colors: [Color.red.opacity(0.07), Color(lccHex: 0x0B2440).opacity(0.35)],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func focusColumn(
        title: String,
        systemImage: String,
        tint: Color,
        items: [ReminderItem],
        emptyText: String
    ) -> some View {
        let maxVisible = 4
        let visible = Array(items.prefix(maxVisible))
        let hiddenCount = max(0, items.count - maxVisible)

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.bold())
                    .foregroundStyle(tint)
                Text("\(items.count)")
                    .font(.caption.monospacedDigit().bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(tint.opacity(0.18))
                    .foregroundStyle(tint)
                    .clipShape(Capsule())
                Spacer(minLength: 0)
            }

            if visible.isEmpty {
                Text(emptyText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 2)
            } else {
                ForEach(visible) { item in
                    Button {
                        model.completeReminder(item)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "circle")
                                .font(.caption)
                                .foregroundStyle(tint)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(item.detailLabel(relativeTo: model.now))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Complete \(item.title)")
                }

                if hiddenCount > 0 {
                    Text("+\(hiddenCount) more")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(tint)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func reminderDivisionCard(_ division: ReminderListDivision) -> some View {
        let isExpanded = model.expandedListIDs.contains(division.id)
        let maxCollapsed = 5
        let visibleItems = isExpanded ? division.items : Array(division.items.prefix(maxCollapsed))
        let hiddenCount = max(0, division.items.count - maxCollapsed)
        let tint = divisionColor(division.tintName)
        let isSelectedForQuickAdd = RemindersBridge.normalizeListName(model.newReminderList) == division.id

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: division.systemImage)
                    .foregroundStyle(tint)
                Text(division.title)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("\(division.items.count)")
                    .font(.caption.monospacedDigit().bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(tint.opacity(0.16))
                    .foregroundStyle(tint)
                    .clipShape(Capsule())
                Button {
                    model.selectQuickAddList(division.title)
                } label: {
                    Image(systemName: isSelectedForQuickAdd ? "plus.circle.fill" : "plus.circle")
                        .foregroundStyle(isSelectedForQuickAdd ? tint : .secondary)
                }
                .buttonStyle(.plain)
                .help("Target \(division.title) in Quick Add below")
                if division.items.isEmpty {
                    Button {
                        pendingDeleteListTitle = division.title
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Delete empty list \(division.title)")
                }
            }

            if division.items.isEmpty {
                Text("No open items")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 2)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(visibleItems) { item in
                        let isOverdue = isReminderOverdue(item)
                        Button {
                            model.completeReminder(item)
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Image(systemName: "circle")
                                    .font(.caption)
                                    .foregroundStyle(isOverdue ? .red : tint)
                                Text(item.title)
                                    .font(.caption)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                if let due = item.dueDate {
                                    Text(shortReminderDate(due, hasTime: item.hasTime))
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(isOverdue ? .red : .secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    if hiddenCount > 0 {
                        Button(isExpanded ? "Show less" : "+\(hiddenCount) more") {
                            model.toggleExpandList(division.id)
                        }
                        .font(.caption2.weight(.medium))
                        .buttonStyle(.borderless)
                        .foregroundStyle(tint)
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(.background.secondary)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelectedForQuickAdd ? tint.opacity(0.45) : Color.secondary.opacity(0.15), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func divisionColor(_ tintName: String) -> Color {
        switch tintName {
        case "blue": return .blue
        case "yellow": return .yellow
        case "indigo": return .indigo
        case "orange": return .orange
        case "teal": return .teal
        case "green": return .green
        default: return .secondary
        }
    }

    private func isReminderOverdue(_ item: ReminderItem) -> Bool {
        guard let due = item.dueDate else { return false }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TideEngine.fortalezaTimeZone
        return due < cal.startOfDay(for: model.now)
    }

    private func shortReminderDate(_ date: Date, hasTime: Bool) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TideEngine.fortalezaTimeZone
        if cal.isDate(date, inSameDayAs: model.now) {
            return hasTime ? date.formatted(date: .omitted, time: .shortened) : "Today"
        }
        let fmt = DateFormatter()
        fmt.timeZone = TideEngine.fortalezaTimeZone
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "MMM d"
        return fmt.string(from: date)
    }

    private func bandTint(_ kind: ReminderBandKind) -> Color {
        switch kind {
        case .overdue: return .orange
        case .today: return .blue
        case .upcoming: return .teal
        }
    }

    private var workspacePulseSection: some View {
        GroupBox("Workspace Pulse (Daily Pulse)") {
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

                    if let briefTitle = pulse.briefTitle {
                        Text("\(briefTitle) \(pulse.briefGeneratedAt.map { "(\($0))" } ?? "")")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    if pulse.attentionRepos.isEmpty {
                        Text("All local repositories are clean.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(pulse.attentionRepos.prefix(5)) { repo in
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

    private var habitsSection: some View {
        GroupBox("Habits & 28-Day Heatmap") {
            VStack(alignment: .leading, spacing: 7) {
                ForEach(model.habitSnapshots) { snap in
                    HStack {
                        Button {
                            model.toggleHabit(snap.habit.id)
                        } label: {
                            HStack {
                                Image(systemName: snap.habit.blocked ? "lock.fill" : (snap.doneToday ? "checkmark.circle.fill" : "circle"))
                                    .foregroundStyle(snap.habit.blocked ? .orange : (snap.doneToday ? .green : .secondary))
                                Text(snap.habit.name)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text(snap.habit.blocked ? "Locked" : "\(snap.streakDays)d streak")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(snap.habit.blocked)

                        Button {
                            model.removeHabit(snap.habit.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 8) {
                    TextField("Add habit…", text: $model.newHabitName)
                        .textFieldStyle(.roundedBorder)
                    Button("Add") {
                        model.addHabit()
                    }
                    .buttonStyle(.borderedProminent)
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
                    ForEach(LCCMood.allCases) { mood in
                        Button(mood.rawValue) {
                            model.setMood(mood.rawValue)
                        }
                        .buttonStyle(.bordered)
                        .tint(LCCMood.canonical(model.selectedMood) == mood.rawValue ? .accentColor : .secondary)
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

                HStack {
                    Text("Syncs conditions, habits, safe deep-work & notes.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        _ = model.exportTodayToObsidian()
                    } label: {
                        Label("Export → Obsidian", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

private struct ScheduleDraftRow: Identifiable, Equatable {
    var id: String
    var timeText: String
    var name: String
    var detail: String
    var icon: String

    init(block: ScheduleBlock) {
        id = block.id
        timeText = block.time
        name = block.name
        detail = block.detail
        icon = block.icon
    }

    init(id: String, timeText: String, name: String, detail: String, icon: String) {
        self.id = id
        self.timeText = timeText
        self.name = name
        self.detail = detail
        self.icon = icon
    }
}

private struct ScheduleEditorSheet: View {
    @State private var rows: [ScheduleDraftRow]
    let onSave: ([ScheduleBlock]) -> Void
    let onCancel: () -> Void

    init(blocks: [ScheduleBlock], onSave: @escaping ([ScheduleBlock]) -> Void, onCancel: @escaping () -> Void) {
        _rows = State(initialValue: blocks.map(ScheduleDraftRow.init(block:)))
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Customize Daily Blocks")
                .font(.title3.bold())
            Text("Each block runs until the next start time. The last block wraps to the first.")
                .font(.caption)
                .foregroundStyle(.secondary)

            ScrollView {
                VStack(spacing: 8) {
                    ForEach($rows) { $row in
                        HStack(spacing: 8) {
                            TextField("HH:mm", text: $row.timeText)
                                .frame(width: 72)
                            TextField("Name", text: $row.name)
                            TextField("Detail", text: $row.detail)
                            Button {
                                rows.removeAll { $0.id == row.id }
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                            .disabled(rows.count <= 1)
                            .help("Remove block")
                        }
                    }
                }
            }

            if let validationMessage {
                Text(validationMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Button("Add Block") {
                    rows.append(ScheduleDraftRow(id: UUID().uuidString, timeText: "12:00", name: "", detail: "", icon: ""))
                }
                Button("Reset to Fortaleza defaults") {
                    rows = ScheduleBlock.defaults.map(ScheduleDraftRow.init(block:))
                }
                Spacer()
                Button("Cancel", action: onCancel)
                Button("Save") {
                    if let blocks = parsedBlocks() {
                        onSave(blocks)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(validationMessage != nil)
            }
        }
        .padding(20)
        .frame(width: 680, height: 520)
    }

    private var validationMessage: String? {
        if rows.isEmpty {
            return "Add at least one block."
        }
        var seen: Set<Int> = []
        for row in rows {
            if row.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "Every block needs a name."
            }
            guard let minutes = Self.minutes(from: row.timeText) else {
                return "Use HH:mm for each start time."
            }
            if !seen.insert(minutes).inserted {
                return "Start times must be unique."
            }
        }
        return nil
    }

    private func parsedBlocks() -> [ScheduleBlock]? {
        guard validationMessage == nil else { return nil }
        return rows.map { row in
            let minutes = Self.minutes(from: row.timeText) ?? 0
            return ScheduleBlock(
                id: row.id,
                name: row.name.trimmingCharacters(in: .whitespacesAndNewlines),
                icon: row.icon,
                detail: row.detail.trimmingCharacters(in: .whitespacesAndNewlines),
                startHour: minutes / 60,
                startMinute: minutes % 60,
                endHour: 0,
                endMinute: 0
            )
        }
    }

    private static func minutes(from text: String) -> Int? {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let hour = Int(parts[0]),
              let minute = Int(parts[1]),
              parts[1].count == 2,
              (0...23).contains(hour),
              (0...59).contains(minute) else {
            return nil
        }
        return hour * 60 + minute
    }
}
