import Charts
import LifeCommandCenterCore
import Observation
import SwiftUI

@Observable
final class CommandSelection {
    var selectedDate: Date
    var selectedFeed = "All"
    var selectedHabitID: String?
    var range = "Today"
    var query = ""
    var showInspector = true
    init(date: Date) { selectedDate = date }
}

enum CommandTokens {
    static let canvas = Color(lccHex: 0x101419)
    static let card = Color(lccHex: 0x1A222A)
    static let border = Color.white.opacity(0.12)
    static let cyan = Color(lccHex: 0x53D8E5)
    static let amber = Color(lccHex: 0xF5B35C)
}

struct CommandCenterView: View {
    let model: LCCAppModel
    @Bindable var selection: CommandSelection

    var body: some View {
        CommandCanvas(model: model, selection: selection)
            .inspector(isPresented: $selection.showInspector) {
                CommandInspector(model: model, selection: selection)
                    .inspectorColumnWidth(min: 280, ideal: 300, max: 320)
            }
    }
}

struct CommandCanvas: View {
    let model: LCCAppModel
    @Bindable var selection: CommandSelection
    private let ranges = ["Today", "7D", "28D", "90D"]
    private let feeds = ["All", "Tide", "Wind", "Habits"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 7) {
                    ForEach(ranges, id: \.self) { range in
                        Button(range) { selection.range = range }
                            .buttonStyle(.bordered)
                            .tint(selection.range == range ? CommandTokens.cyan : .secondary)
                    }
                    Divider().frame(height: 20)
                    ForEach(feeds, id: \.self) { feed in
                        Button(feed) { selection.selectedFeed = feed }
                            .buttonStyle(.bordered)
                            .tint(selection.selectedFeed == feed ? CommandTokens.cyan : .secondary)
                    }
                    Spacer(minLength: 4)
                    TextField("Search activity", text: $selection.query)
                        .textFieldStyle(.roundedBorder).frame(minWidth: 100, idealWidth: 135, maxWidth: 150)
                    Text(model.currentWind.map { "Wind " + $0.fetchedAt.formatted(date: .omitted, time: .shortened) } ?? "Wind unavailable")
                        .font(.caption2.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                    Button { selection.showInspector.toggle() } label: { Image(systemName: "sidebar.right") }
                        .help("Toggle inspector")
                }.controlSize(.small)
                Text("COMMAND CENTER").font(.caption.bold()).tracking(1.4).foregroundStyle(CommandTokens.cyan)
                TideWindCard(model: model, selection: selection).frame(minHeight: 240)
                HStack(alignment: .top, spacing: 12) {
                    HabitHeatmapCard(model: model, selection: selection)
                    WeekReviewCard(model: model, selection: selection)
                }.frame(minHeight: 245)
                ActivityCard(model: model, selection: selection).frame(minHeight: 150)
            }
            .padding(16)
        }
        .frame(minWidth: 600)
        .background(CommandTokens.canvas)
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
    }
}

private struct CommandCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content
        }
        .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CommandTokens.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(CommandTokens.border, lineWidth: 1))
    }
}

struct TideWindCard: View {
    let model: LCCAppModel
    @Bindable var selection: CommandSelection
    @State private var chartSelection: Date?
    private var tide: [TidePoint] {
        guard StateStore.dateKey(for: selection.selectedDate) == StateStore.dateKey(for: model.now) else { return [] }
        return model.todayTideCurve
    }
    private var wind: [WindHourlyPoint] {
        model.forecast48h.filter { StateStore.dateKey(for: $0.timestamp) == StateStore.dateKey(for: selection.selectedDate) }
    }
    var body: some View {
        CommandCard(title: "Tide & Wind · Selected day") {
            HStack {
                Text("Tide (m)").foregroundStyle(CommandTokens.cyan)
                Text("Wind / gusts (kt), scaled ÷ 10").foregroundStyle(CommandTokens.amber)
                Spacer()
                Text("DNPVN · Open-Meteo").foregroundStyle(.secondary)
            }.font(.caption)
            if tide.isEmpty && wind.isEmpty {
                ContentUnavailableView("No readings for this date", systemImage: "chart.xyaxis.line", description: Text("Tide is available for today; wind depends on the current forecast."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Chart {
                    ForEach(model.kiteWindows.filter { StateStore.dateKey(for: $0.start) == StateStore.dateKey(for: selection.selectedDate) }) { window in
                        RectangleMark(xStart: .value("Window start", window.start), xEnd: .value("Window end", window.end))
                            .foregroundStyle(CommandTokens.cyan.opacity(0.09))
                    }
                    if selection.selectedFeed != "Wind" && selection.selectedFeed != "Habits" {
                        ForEach(tide) { point in
                            AreaMark(x: .value("Time", point.timestamp), y: .value("Tide", point.height)).foregroundStyle(CommandTokens.cyan.opacity(0.15))
                            LineMark(x: .value("Time", point.timestamp), y: .value("Tide", point.height), series: .value("Series", "Tide")).foregroundStyle(CommandTokens.cyan)
                        }
                        RuleMark(y: .value("Maximum tide", model.settings.maxTideM)).foregroundStyle(CommandTokens.cyan.opacity(0.6)).lineStyle(StrokeStyle(dash: [4, 4]))
                    }
                    if selection.selectedFeed != "Tide" && selection.selectedFeed != "Habits" {
                        ForEach(wind) { point in
                            LineMark(x: .value("Time", point.timestamp), y: .value("Wind ÷ 10", point.speedKt / 10), series: .value("Series", "Wind")).foregroundStyle(CommandTokens.cyan.opacity(0.65))
                            LineMark(x: .value("Time", point.timestamp), y: .value("Gust ÷ 10", point.gustsKt / 10), series: .value("Series", "Gusts")).foregroundStyle(CommandTokens.amber)
                        }
                        RuleMark(y: .value("Minimum wind ÷ 10", model.settings.minWindKt / 10)).foregroundStyle(CommandTokens.amber.opacity(0.5)).lineStyle(StrokeStyle(dash: [3, 4]))
                        RuleMark(y: .value("Maximum gust ÷ 10", model.settings.maxGustsKt / 10)).foregroundStyle(CommandTokens.amber.opacity(0.5)).lineStyle(StrokeStyle(dash: [2, 4]))
                    }
                    RuleMark(x: .value("Selection", selection.selectedDate))
                        .foregroundStyle(.white.opacity(0.75))
                        .annotation(position: .top, alignment: .leading) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(selection.selectedDate.formatted(date: .omitted, time: .shortened))
                                if let point = tide.min(by: { abs($0.timestamp.timeIntervalSince(selection.selectedDate)) < abs($1.timestamp.timeIntervalSince(selection.selectedDate)) }) {
                                    Text("Tide \(point.height, specifier: "%.2f") m")
                                }
                                if let point = wind.min(by: { abs($0.timestamp.timeIntervalSince(selection.selectedDate)) < abs($1.timestamp.timeIntervalSince(selection.selectedDate)) }), abs(point.timestamp.timeIntervalSince(selection.selectedDate)) < 3600 {
                                    Text("Wind \(point.speedKt, specifier: "%.1f") · gust \(point.gustsKt, specifier: "%.1f") kt")
                                }
                            }.font(.caption2.monospacedDigit()).padding(5).background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 4))
                        }
                }
                .chartXSelection(value: $chartSelection)
                .onChange(of: chartSelection) { _, date in if let date { selection.selectedDate = date } }
                .chartLegend(.hidden)
            }
        }
    }
}

struct HabitHeatmapCard: View {
    let model: LCCAppModel
    @Bindable var selection: CommandSelection
    var body: some View {
        CommandCard(title: "28-Day Habit Heatmap") {
            Text(selection.selectedHabitID.flatMap { id in model.habitSnapshots.first { $0.id == id }?.habit.name } ?? "All available habits")
                .font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                ForEach(model.heatmap28) { cell in
                    let completed = selection.selectedHabitID.map { cell.completedHabits.contains($0) ? 1 : 0 } ?? cell.completedCount
                    let available = selection.selectedHabitID == nil ? cell.availableCount : 1
                    Button {
                        if let date = StateStore.parseDateKey(cell.dateKey) { selection.selectedDate = date }
                    } label: {
                        Text(String(cell.dateKey.suffix(2))).font(.caption2.monospacedDigit())
                            .frame(maxWidth: .infinity, minHeight: 28)
                            .background(completed == 0 ? CommandTokens.amber.opacity(0.25) : CommandTokens.cyan.opacity(0.25 + 0.7 * Double(completed) / Double(max(available, 1))), in: RoundedRectangle(cornerRadius: 4))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(StateStore.dateKey(for: selection.selectedDate) == cell.dateKey ? Color.white : .clear, lineWidth: 1))
                    }.buttonStyle(.plain).help("\(cell.dateKey): \(completed)/\(available)")
                }
            }
        }
    }
}

struct WeekReviewCard: View {
    let model: LCCAppModel
    @Bindable var selection: CommandSelection
    var body: some View {
        CommandCard(title: "7-Day Week Review") {
            ForEach(model.weekSummary?.days ?? []) { day in
                Button {
                    if let date = StateStore.parseDateKey(day.dateKey) { selection.selectedDate = date }
                } label: {
                    HStack(spacing: 8) {
                        Text(day.dayLabel).frame(width: 38, alignment: .leading)
                        ProgressView(value: Double(day.completedCount), total: Double(max(day.availableCount, 1))).tint(CommandTokens.cyan)
                        Text("\(day.completedCount)/\(day.availableCount)").frame(width: 32)
                        Text(model.store.state.dailyNotes[day.dateKey]?.replacingOccurrences(of: "\n", with: " ") ?? "No reflection")
                            .foregroundStyle(.secondary).lineLimit(1).frame(width: 100, alignment: .leading)
                    }.font(.caption2.monospacedDigit())
                }.buttonStyle(.plain)
            }
            Text("Condition windows are available in the forecast, not historical records.").font(.caption2).foregroundStyle(.secondary)
        }
    }
}

private struct ActivityCard: View {
    let model: LCCAppModel
    @Bindable var selection: CommandSelection
    @State private var selectedRow: WeekDayCell.ID?
    private var rows: [WeekDayCell] {
        let count = ["Today": 1, "7D": 7, "28D": 28, "90D": 90][selection.range] ?? 1
        return Array(model.heatmap28.suffix(count)).filter { selection.query.isEmpty || $0.dateKey.localizedCaseInsensitiveContains(selection.query) || $0.dayLabel.localizedCaseInsensitiveContains(selection.query) }
    }
    var body: some View {
        CommandCard(title: "Activity · \(selection.range)\(selection.range == "90D" ? " (28 days available)" : "")") {
            Table(rows, selection: $selectedRow) {
                TableColumn("Date") { day in Text(day.dateKey).monospacedDigit() }
                TableColumn("Habits") { day in Text("\(day.completedCount)/\(day.availableCount)").monospacedDigit() }
                TableColumn("Focus hours") { day in Text(day.sessionHours, format: .number.precision(.fractionLength(1))).monospacedDigit() }
            }
            .onChange(of: selectedRow) { _, key in
                if let key, let date = StateStore.parseDateKey(key) { selection.selectedDate = date }
            }
            .onChange(of: selection.selectedDate) { _, date in
                selectedRow = StateStore.dateKey(for: date)
            }
            .frame(minHeight: 95)
            if let day = rows.first(where: { $0.dateKey == StateStore.dateKey(for: selection.selectedDate) }) {
                Text("Selected: \(day.dateKey) · \(day.completedCount)/\(day.availableCount) habits").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }
}

private struct CommandInspector: View {
    let model: LCCAppModel
    @Bindable var selection: CommandSelection
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("DAY & CONDITIONS").font(.caption.bold()).foregroundStyle(CommandTokens.cyan)
                Text(selection.selectedDate.formatted(date: .complete, time: .shortened)).font(.headline.monospacedDigit())
                Text(abs(selection.selectedDate.timeIntervalSince(model.now)) < 1800 ? model.verdict.badgeText : "SELECTED TIME")
                    .font(.caption.bold()).padding(6).background(CommandTokens.cyan.opacity(0.18), in: Capsule())
                Divider()
                Text("Environmental readings").font(.headline)
                if let wind = model.forecast48h.min(by: { abs($0.timestamp.timeIntervalSince(selection.selectedDate)) < abs($1.timestamp.timeIntervalSince(selection.selectedDate)) }), abs(wind.timestamp.timeIntervalSince(selection.selectedDate)) < 3600 {
                    Text("Wind \(wind.speedKt, specifier: "%.1f") kt · Gusts \(wind.gustsKt, specifier: "%.1f") kt").monospacedDigit()
                    Text("Open-Meteo forecast · \(wind.timestamp.formatted(date: .abbreviated, time: .shortened))").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                } else { Text("No wind reading for this selection").foregroundStyle(.secondary) }
                if StateStore.dateKey(for: selection.selectedDate) == StateStore.dateKey(for: model.now), let point = model.todayTideCurve.min(by: { abs($0.timestamp.timeIntervalSince(selection.selectedDate)) < abs($1.timestamp.timeIntervalSince(selection.selectedDate)) }) {
                    Text("Tide \(point.height, specifier: "%.2f") m · DNPVN").monospacedDigit()
                }
                Divider()
                Text("Habits & streaks").font(.headline)
                Button("All habits") { selection.selectedHabitID = nil }.buttonStyle(.borderless)
                ForEach(model.habitSnapshots) { habit in
                    Button { selection.selectedHabitID = habit.id } label: {
                        HStack { Circle().fill(habit.habit.blocked ? CommandTokens.amber : CommandTokens.cyan).frame(width: 7, height: 7); Text(habit.habit.name); Spacer(); Text(habit.habit.blocked ? "Locked" : "\(habit.streakDays)d").monospacedDigit() }
                    }.buttonStyle(.plain)
                }
                Divider()
                Text("Reflection").font(.headline)
                Text(model.store.state.dailyNotes[StateStore.dateKey(for: selection.selectedDate)] ?? "No reflection for this day.").foregroundStyle(.secondary).textSelection(.enabled)
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }.background(CommandTokens.canvas).preferredColorScheme(.dark)
    }
}
