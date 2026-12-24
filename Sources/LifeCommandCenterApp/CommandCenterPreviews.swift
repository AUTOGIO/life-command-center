import Foundation
import LifeCommandCenterCore
import SwiftUI

#if DEBUG
@MainActor
private enum CommandPreviewFixture {
    static let date = StateStore.parseDateKey("2026-06-15")!
    static func model() -> LCCAppModel {
        let store = StateStore(stateURL: URL(fileURLWithPath: "/dev/null"), now: date)
        let model = LCCAppModel(store: store)
        model.now = date
        model.heatmap28 = store.heatmap28(endingOn: date)
        model.weekSummary = store.buildWeekSummary(endingOn: date)
        model.habitSnapshots = store.habitSnapshots(at: date)
        model.todayTideCurve = (try? TideEngine.loadDefault().dailyCurve(on: "2026-06-15", stepMinutes: 30)) ?? []
        model.forecast48h = (0..<24).map { hour in
            let time = date.addingTimeInterval(Double(hour - 12) * 3600)
            return WindHourlyPoint(timeISO: "fixture-\(hour)", timestamp: time, speedKt: 12 + Double(hour % 7), gustsKt: 18 + Double(hour % 5), directionDeg: 90)
        }
        return model
    }
}

#Preview("Tier 1 · Tide & Wind") {
    TideWindCard(model: CommandPreviewFixture.model(), selection: CommandSelection(date: CommandPreviewFixture.date))
        .padding().frame(width: 820, height: 300).background(CommandTokens.canvas).preferredColorScheme(.dark)
}

#Preview("Tier 2 · Habits & Week") {
    let model = CommandPreviewFixture.model()
    let selection = CommandSelection(date: CommandPreviewFixture.date)
    HStack(alignment: .top, spacing: 12) {
        HabitHeatmapCard(model: model, selection: selection)
        WeekReviewCard(model: model, selection: selection)
    }.padding().frame(width: 820, height: 300).background(CommandTokens.canvas).preferredColorScheme(.dark)
}

#Preview("Command Center Shell") {
    MainContentView(model: CommandPreviewFixture.model(), selection: CommandSelection(date: CommandPreviewFixture.date))
        .frame(width: 1400, height: 900)
}
#endif
