import Foundation

/// DNPVN 2026 harmonic tide engine for Porto de Cabedelo, PB (UTC-3, Carta 830).
/// Implements O(log n) binary search + cosine interpolation over all 1,411 events.
public struct TideEngine: Sendable {
    private struct TidePayload: Decodable {
        let events: [TideEvent]
    }

    public struct IndexedEvent: Sendable {
        public let event: TideEvent
        public let timestampMs: Double
    }

    public static let fortalezaTimeZone = TimeZone(identifier: "America/Fortaleza") ?? TimeZone(secondsFromGMT: -3 * 3600)!

    public let events: [IndexedEvent]

    public init(events: [TideEvent]) {
        let indexed = events.compactMap { ev -> IndexedEvent? in
            guard let ms = TideEngine.isoToMs(ev.iso) else { return nil }
            return IndexedEvent(event: ev, timestampMs: ms)
        }.sorted { $0.timestampMs < $1.timestampMs }
        self.events = indexed
    }

    public static func loadDefault(explicitURL: URL? = nil) throws -> TideEngine {
        guard let url = resolveTideJSONURL(explicitURL: explicitURL) else {
            throw LCCError.missingResource("Could not locate tides2026.json in app resources or repo")
        }
        let data = try Data(contentsOf: url)
        let payload = try JSONDecoder().decode(TidePayload.self, from: data)
        guard !payload.events.isEmpty else {
            throw LCCError.invalidData("tides2026.json contains zero tide events")
        }
        return TideEngine(events: payload.events)
    }

    /// Safe multi-path resolution that never invokes fatal Bundle.module on copied standalone CLI binaries.
    public static func resolveTideJSONURL(explicitURL: URL? = nil) -> URL? {
        let fm = FileManager.default
        if let explicitURL, fm.fileExists(atPath: explicitURL.path) {
            return explicitURL
        }

        var candidates: [URL] = []
        if let envPath = ProcessInfo.processInfo.environment["LCC_TIDES_JSON"], !envPath.isEmpty {
            candidates.append(URL(fileURLWithPath: envPath))
        }
        if let resourceURL = Bundle.main.resourceURL {
            candidates.append(resourceURL.appendingPathComponent("tides2026.json"))
            candidates.append(resourceURL.appendingPathComponent("LifeCommandCenter_LifeCommandCenterCore.bundle/Contents/Resources/tides2026.json"))
            candidates.append(resourceURL.appendingPathComponent("LifeCommandCenter_LifeCommandCenterCore.bundle/Resources/tides2026.json"))
            candidates.append(resourceURL.appendingPathComponent("LifeCommandCenter_LifeCommandCenterCore.bundle/tides2026.json"))
        }

        let execDir = URL(fileURLWithPath: CommandLine.arguments.first ?? "").resolvingSymlinksInPath().deletingLastPathComponent()
        if !execDir.path.isEmpty {
            candidates.append(execDir.appendingPathComponent("tides2026.json"))
            candidates.append(execDir.appendingPathComponent("LifeCommandCenter_LifeCommandCenterCore.bundle/Contents/Resources/tides2026.json"))
            candidates.append(execDir.appendingPathComponent("LifeCommandCenter_LifeCommandCenterCore.bundle/Resources/tides2026.json"))
            candidates.append(execDir.appendingPathComponent("LifeCommandCenter_LifeCommandCenterCore.bundle/tides2026.json"))
        }

        let coreBundleURL = Bundle(for: BundleAnchor.self).bundleURL
        candidates.append(coreBundleURL.appendingPathComponent("Contents/Resources/tides2026.json"))
        candidates.append(coreBundleURL.appendingPathComponent("tides2026.json"))
        candidates.append(
            coreBundleURL.deletingLastPathComponent()
                .appendingPathComponent("LifeCommandCenter_LifeCommandCenterCore.bundle/Contents/Resources/tides2026.json")
        )
        candidates.append(
            coreBundleURL.deletingLastPathComponent()
                .appendingPathComponent("LifeCommandCenter_LifeCommandCenterCore.bundle/tides2026.json")
        )

        let home = URL(fileURLWithPath: NSHomeDirectory())
        candidates.append(home.appendingPathComponent("Applications/my-apps/LifeCommandCenter.app/Contents/Resources/tides2026.json"))
        candidates.append(home.appendingPathComponent("Workspace/20-29_Projects/22_apple-native/life-command-center/Sources/LifeCommandCenterCore/Resources/tides2026.json"))

        let sourceFallback = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/tides2026.json")
        candidates.append(sourceFallback)

        return candidates.first { fm.fileExists(atPath: $0.path) }
    }

    /// Fast zero-allocation UTC-3 parser for `"YYYY-MM-DDTHH:MM"` (or `":SS"`).
    public static func isoToMs(_ iso: String) -> Double? {
        let bytes = Array(iso.utf8)
        guard bytes.count >= 16, bytes[4] == 45, bytes[7] == 45, bytes[10] == 84, bytes[13] == 58 else {
            let withOffset = iso.count == 16 ? "\(iso):00-03:00" : "\(iso)-03:00"
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]
            return formatter.date(from: withOffset).map { $0.timeIntervalSince1970 * 1000.0 }
        }
        func digits(_ start: Int, _ len: Int) -> Int? {
            var val = 0
            for i in start..<(start + len) {
                let b = bytes[i]
                guard b >= 48, b <= 57 else { return nil }
                val = val * 10 + Int(b - 48)
            }
            return val
        }
        guard let y0 = digits(0, 4),
              let m = digits(5, 2),
              let d = digits(8, 2),
              let hh = digits(11, 2),
              let mm = digits(14, 2) else { return nil }
        let ss: Int
        if bytes.count >= 19, bytes[16] == 58, let parsedSS = digits(17, 2) {
            ss = parsedSS
        } else {
            ss = 0
        }
        // Howard Hinnant days_from_civil algorithm (Unix epoch 1970-01-01 == 0)
        let y = y0 - (m <= 2 ? 1 : 0)
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        let days = era * 146097 + doe - 719468
        // Local time is UTC-3 -> UTC seconds adds +3 hours
        let utcSeconds = Int64(days) * 86400 + Int64(hh + 3) * 3600 + Int64(mm) * 60 + Int64(ss)
        return Double(utcSeconds) * 1000.0
    }

    public static func cosineInterp(h1: Double, h2: Double, fraction: Double) -> Double {
        let clamped = max(0.0, min(1.0, fraction))
        let mu = (1.0 - cos(Double.pi * clamped)) / 2.0
        return h1 + (h2 - h1) * mu
    }

    public func bisectRight(targetMs: Double) -> Int {
        var lo = 0
        var hi = events.count - 1
        var result = -1
        while lo <= hi {
            let mid = (lo + hi) >> 1
            if events[mid].timestampMs <= targetMs {
                result = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return result
    }

    public func tide(at date: Date = Date()) -> TideReading? {
        guard !events.isEmpty else { return nil }
        let targetMs = date.timeIntervalSince1970 * 1000.0
        let idx = bisectRight(targetMs: targetMs)
        if idx < 0 {
            return TideReading(
                height: events[0].event.height,
                trend: .unknown,
                prev: nil,
                next: events[0].event,
                fraction: 0
            )
        }

        let prev = events[idx]
        guard idx + 1 < events.count else {
            return TideReading(
                height: prev.event.height,
                trend: .unknown,
                prev: prev.event,
                next: nil,
                fraction: 1
            )
        }

        let next = events[idx + 1]
        let span = next.timestampMs - prev.timestampMs
        let frac = span > 0 ? (targetMs - prev.timestampMs) / span : 0
        let height = TideEngine.cosineInterp(h1: prev.event.height, h2: next.event.height, fraction: frac)

        let trend: TideTrend
        if prev.event.type == "H" && next.event.type == "L" {
            trend = .falling
        } else if prev.event.type == "L" && next.event.type == "H" {
            trend = .rising
        } else if prev.event.type == "H" {
            trend = .high
        } else {
            trend = .low
        }

        return TideReading(
            height: height,
            trend: trend,
            prev: prev.event,
            next: next.event,
            fraction: frac
        )
    }

    public func nextExtremes(after date: Date = Date(), count: Int = 4) -> [TideEvent] {
        guard !events.isEmpty, count > 0 else { return [] }
        let idx = bisectRight(targetMs: date.timeIntervalSince1970 * 1000.0)
        let start = max(0, idx + 1)
        let end = min(events.count, start + count)
        guard start < end else { return [] }
        return events[start..<end].map(\.event)
    }

    public func events(on dateKey: String) -> [TideEvent] {
        events.filter { $0.event.iso.hasPrefix(dateKey) }.map(\.event)
    }

    public func dailyCurve(on dateKey: String, stepMinutes: Int = 30) -> [TidePoint] {
        guard let startMs = TideEngine.isoToMs("\(dateKey)T00:00") else { return [] }
        let startDate = Date(timeIntervalSince1970: startMs / 1000.0)
        let steps = (24 * 60) / max(5, stepMinutes)
        return (0...steps).compactMap { step in
            let ts = startDate.addingTimeInterval(Double(step * stepMinutes * 60))
            guard let reading = tide(at: ts) else { return nil }
            return TidePoint(timestamp: ts, height: reading.height)
        }
    }
}

private final class BundleAnchor {}
