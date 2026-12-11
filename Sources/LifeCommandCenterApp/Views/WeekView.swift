import Charts
import LifeCommandCenterCore
import SwiftUI

struct WeekView: View {
    let model: LCCAppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("7-Day Review")
                    .font(.title2.bold())

                if let report = model.weekSummary {
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4),
                        spacing: 12
                    ) {
                        WeekKPI(title: "Habit Completion", value: "\(report.habitCompletionPct)%")
                        WeekKPI(title: "AI Project Hours", value: String(format: "%.1fh", report.totalSessionHours))
                        WeekKPI(title: "Best Streak", value: "\(report.bestStreak)d")
                        WeekKPI(title: "Kite vs Gym Days", value: "\(report.kiteDays) / \(report.gymDays)")
                    }

                    HStack(alignment: .top, spacing: 16) {
                        GroupBox("Habit Completion (Last 7 Days)") {
                            VStack(alignment: .leading, spacing: 10) {
                                ForEach(report.perHabitPct, id: \.habit.id) { item in
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text("\(item.habit.emoji) \(item.habit.name)")
                                                .font(.callout)
                                            Spacer()
                                            Text("\(item.pct)%")
                                                .font(.caption.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }
                                        ProgressView(value: Double(item.pct), total: 100.0)
                                    }
                                }
                            }
                            .padding(.vertical, 6)
                        }
                        .frame(maxWidth: .infinity)

                        GroupBox("AI Project Session Hours") {
                            Chart(report.days) { day in
                                BarMark(
                                    x: .value("Day", day.dayLabel),
                                    y: .value("Hours", day.sessionHours)
                                )
                                .foregroundStyle(.blue.gradient)
                                .cornerRadius(4)
                            }
                            .frame(height: 190)
                            .padding(.top, 8)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    GroupBox("Week Summary Narrative") {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(report.narrative, id: \.self) { line in
                                Text("• \(line)")
                                    .font(.callout)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 4)
                    }
                }
            }
            .padding(24)
        }
        .navigationTitle("Week Review")
    }
}

private struct WeekKPI: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title2.bold().monospacedDigit())
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
