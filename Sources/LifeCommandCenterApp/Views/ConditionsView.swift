import Charts
import LifeCommandCenterCore
import SwiftUI

struct ConditionsView: View {
    let model: LCCAppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("João Pessoa / Cabedelo — Wind & Tide")
                            .font(.title2.bold())
                        Text("Open-Meteo real wind · Brazilian Navy DNPVN 2026 44-component tide table (Carta 830)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let wind = model.currentWind {
                        Text("Updated \(wind.fetchedAt.formatted(date: .omitted, time: .shortened))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                if let err = model.weatherError {
                    Text("Wind fetch error: \(err)")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4),
                    spacing: 12
                ) {
                    MetricBox(
                        title: "Wind",
                        value: model.currentWind.map { "\($0.speedKt) kt \($0.directionLabel)" } ?? "—",
                        subtitle: "Min \(model.settings.minWindKt) kt",
                        ok: model.verdict.windOk
                    )
                    MetricBox(
                        title: "Gusts",
                        value: model.currentWind.map { "\($0.gustsKt) kt" } ?? "—",
                        subtitle: "Max \(model.settings.maxGustsKt) kt",
                        ok: model.verdict.gustsOk
                    )
                    MetricBox(
                        title: "Tide Level",
                        value: model.tideReading.map { "\($0.formattedHeight) \($0.trend.arrow)" } ?? "—",
                        subtitle: {
                            let base = model.tideReading?.trend.label ?? "DNPVN"
                            return (model.tideReading?.isEstimated == true) ? "\(base) · EST (post-2026)" : base
                        }(),
                        ok: model.verdict.tideOk
                    )
                    MetricBox(
                        title: "Verdict",
                        value: model.verdict.headline,
                        subtitle: model.verdict.badgeText,
                        ok: model.verdict.state == .go
                    )
                }

                GroupBox("Today's DNPVN Tide Curve") {
                    if model.todayTideCurve.isEmpty {
                        Text("No DNPVN tide points for today.")
                            .foregroundStyle(.secondary)
                            .padding()
                    } else {
                        Chart {
                            ForEach(model.todayTideCurve) { pt in
                                AreaMark(
                                    x: .value("Time", pt.timestamp),
                                    y: .value("Meters", pt.height)
                                )
                                .foregroundStyle(.blue.opacity(0.15))

                                LineMark(
                                    x: .value("Time", pt.timestamp),
                                    y: .value("Meters", pt.height)
                                )
                                .foregroundStyle(.blue)
                            }
                            RuleMark(x: .value("Now", model.now))
                                .foregroundStyle(.orange)
                                .lineStyle(StrokeStyle(lineWidth: 2))
                            RuleMark(y: .value("Max Safe", model.settings.maxTideM))
                                .foregroundStyle(.red.opacity(0.5))
                                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        }
                        .frame(height: 220)
                        .padding(.top, 8)
                    }

                    if !model.nextExtremes.isEmpty {
                        HStack(spacing: 16) {
                            ForEach(model.nextExtremes) { ev in
                                Text("\(ev.type == "H" ? "High" : "Low") \(ev.iso.suffix(5)): \(String(format: "%.2f", ev.height))m")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.top, 6)
                    }
                }

                GroupBox("48-Hour Wind & Gust Forecast (kt)") {
                    if model.forecast48h.isEmpty {
                        ContentUnavailableView(
                            "No 48h Wind Forecast",
                            systemImage: "wind",
                            description: Text("Tap Refresh to fetch Open-Meteo hourly wind.")
                        )
                        .frame(height: 210)
                    } else {
                        Chart {
                            ForEach(model.kiteWindows) { w in
                                RectangleMark(
                                    xStart: .value("Start", w.start),
                                    xEnd: .value("End", w.end)
                                )
                                .foregroundStyle(.green.opacity(0.14))
                            }
                            ForEach(model.forecast48h) { pt in
                                LineMark(
                                    x: .value("Hour", pt.timestamp),
                                    y: .value("Speed (kt)", pt.speedKt),
                                    series: .value("Series", "Wind")
                                )
                                .foregroundStyle(.teal)

                                LineMark(
                                    x: .value("Hour", pt.timestamp),
                                    y: .value("Gusts (kt)", pt.gustsKt),
                                    series: .value("Series", "Gusts")
                                )
                                .foregroundStyle(.orange.opacity(0.7))
                                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                            }
                            RuleMark(y: .value("Min Kite Wind", model.settings.minWindKt))
                                .foregroundStyle(.green)
                                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                        }
                        .chartForegroundStyleScale([
                            "Wind": Color.teal,
                            "Gusts": Color.orange,
                        ])
                        .frame(height: 220)
                        .padding(.top, 8)
                    }
                }

                GroupBox("Next 48h Daylight Kite Windows") {
                    if model.kiteWindows.isEmpty {
                        Text(model.forecast48h.isEmpty
                             ? "Refresh forecast to detect upcoming kite windows."
                             : "No qualifying daylight kite windows meet your thresholds in the next 48 hours.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 6)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(model.kiteWindows) { window in
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(window.start.formatted(date: .abbreviated, time: .shortened)) – \(window.end.formatted(date: .omitted, time: .shortened))")
                                            .font(.callout.weight(.semibold))
                                        Text("\(Int(window.minWindKt.rounded()))–\(Int(window.maxWindKt.rounded())) kt \(window.directionLabel) · Gusts ≤ \(Int(window.maxGustKt.rounded())) kt · Tide \(String(format: "%.2f", window.minTideM))–\(String(format: "%.2f", window.maxTideM))m")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Remind") {
                                        model.scheduleKiteWindowInReminders(window)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    Button("Calendar") {
                                        model.scheduleKiteWindowInCalendar(window)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                }
                                .padding(8)
                                .background(Color.green.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .padding(24)
        }
        .navigationTitle("Conditions & Tide")
    }
}

private struct MetricBox: View {
    let title: String
    let value: String
    let subtitle: String
    let ok: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.bold().monospacedDigit())
                .foregroundStyle(ok == true ? Color.green : (ok == false ? Color.orange : Color.primary))
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
