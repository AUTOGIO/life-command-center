import Foundation
import LifeCommandCenterCore
import XCTest

final class TideEngineTests: XCTestCase {
    private var tideJSONURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/LifeCommandCenterCore/Resources/tides2026.json")
    }

    func testLoadsRealDNPVN2026DatasetAndInterpolates() throws {
        let engine = try TideEngine.loadDefault(explicitURL: tideJSONURL)
        XCTAssertEqual(engine.events.count, 1411)

        // First event in tides2026.json: 2026-01-01T02:21 height 2.09 H; second: 08:27 height 0.32 L
        let jan1Events = engine.events(on: "2026-01-01")
        XCTAssertGreaterThanOrEqual(jan1Events.count, 3)

        let ms0 = try XCTUnwrap(TideEngine.isoToMs("2026-01-01T02:21"))
        let ms1 = try XCTUnwrap(TideEngine.isoToMs("2026-01-01T08:27"))
        let midDate = Date(timeIntervalSince1970: ((ms0 + ms1) / 2.0) / 1000.0)

        let reading = try XCTUnwrap(engine.tide(at: midDate))
        XCTAssertEqual(reading.trend, .falling)
        // Cosine midpoint equals arithmetic mean (2.09 + 0.32) / 2 = 1.205
        XCTAssertEqual(reading.height, 1.205, accuracy: 0.01)
    }

    func testNextExtremesAndDailyCurve() throws {
        let engine = try TideEngine.loadDefault(explicitURL: tideJSONURL)
        let ms = try XCTUnwrap(TideEngine.isoToMs("2026-06-15T10:00"))
        let date = Date(timeIntervalSince1970: ms / 1000.0)

        let next4 = engine.nextExtremes(after: date, count: 4)
        XCTAssertEqual(next4.count, 4)

        let curve = engine.dailyCurve(on: "2026-06-15", stepMinutes: 30)
        XCTAssertEqual(curve.count, 49)
    }

    func testPost2026TideFallbackEstimatesAndExtremesContinueSmoothly() throws {
        let engine = try TideEngine.loadDefault(explicitURL: tideJSONURL)
        let jan2027Ms = try XCTUnwrap(TideEngine.isoToMs("2027-01-05T12:00"))
        let jan2027 = Date(timeIntervalSince1970: jan2027Ms / 1000.0)

        XCTAssertFalse(engine.isWithinCoverage(at: jan2027))

        let reading = try XCTUnwrap(engine.tide(at: jan2027))
        XCTAssertTrue(reading.isEstimated)
        XCTAssertNotEqual(reading.trend, .unknown)
        XCTAssertGreaterThan(reading.height, -0.5)
        XCTAssertLessThan(reading.height, 3.0)

        let next4 = engine.nextExtremes(after: jan2027, count: 4)
        XCTAssertEqual(next4.count, 4)
        XCTAssertTrue(next4[0].iso.hasPrefix("2027-01-"))

        let curve2027 = engine.dailyCurve(on: "2027-01-05", stepMinutes: 60)
        XCTAssertEqual(curve2027.count, 25)
    }
}
