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

    /// 57 * M2 lunar semidiurnal period (~29.4989 days) aligns both semidiurnal phase and spring-neap cycle.
    public static let harmonicFallbackCycleMs: Double = 57.0 * 12.4206012 * 3600.0 * 1000.0

    public static let fortalezaTimeZone = TimeZone(identifier: "America/Fortaleza") ?? TimeZone(secondsFromGMT: -3 * 3600)!

    public let events: [IndexedEvent]

    public init(events: [TideEvent]) {
        var seenISO = Set<String>()
        let indexed = events.compactMap { ev -> IndexedEvent? in
            guard seenISO.insert(ev.iso).inserted,
                  let ms = TideEngine.isoToMs(ev.iso) else { return nil }
            return IndexedEvent(event: ev, timestampMs: ms)
        }.sorted { $0.timestampMs < $1.timestampMs }
        self.events = indexed
    }

    public var coverageEndDate: Date? {
        events.last.map { Date(timeIntervalSince1970: $0.timestampMs / 1000.0) }
    }

    public func isWithinCoverage(at date: Date = Date()) -> Bool {
        guard let first = events.first, let last = events.last else { return false }
        let ms = date.timeIntervalSince1970 * 1000.0
        return ms >= first.timestampMs && ms <= last.timestampMs
    }

    public static func loadDefault(explicitURL: URL? = nil) throws -> TideEngine {
        guard let url = resolveTideJSONURL(explicitURL: explicitURL) else {
            throw LCCError.missingResource("Could not locate tides2026.json in app resources or repo")
        }
        var combinedEvents: [TideEvent] = []
        let urlsToLoad: [URL]
        if explicitURL != nil {
            urlsToLoad = [url]
        } else {
            urlsToLoad = resolveAllYearTideURLs(primaryURL: url)
        }

        for fileURL in urlsToLoad {
            let data = try Data(contentsOf: fileURL)
            let payload = try JSONDecoder().decode(TidePayload.self, from: data)
            combinedEvents.append(contentsOf: payload.events)
        }

        guard !combinedEvents.isEmpty else {
            throw LCCError.invalidData("tides2026.json contains zero tide events")
        }
        return TideEngine(events: combinedEvents)
    }

    private static func resolveAllYearTideURLs(primaryURL: URL) -> [URL] {
        let fm = FileManager.default
        let dir = primaryURL.deletingLastPathComponent()
        var urls: [URL] = [primaryURL]
        for year in 2027...2035 {
            let sibling = dir.appendingPathComponent("tides\(year).json")
            if fm.fileExists(atPath: sibling.path) {
                urls.append(sibling)
            }
        }
        if let envDir = ProcessInfo.processInfo.environment["LCC_TIDES_DIR"], !envDir.isEmpty {
            let extraDir = URL(fileURLWithPath: envDir, isDirectory: true)
            for year in 2026...2035 {
                let candidate = extraDir.appendingPathComponent("tides\(year).json")
                if fm.fileExists(atPath: candidate.path), !urls.contains(candidate) {
                    urls.append(candidate)
                }
            }
        }
        return urls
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

    /// Formats epoch ms into `"YYYY-MM-DDTHH:MM"` in `America/Fortaleza` (UTC-3).
    public static func msToISO(_ ms: Double) -> String {
        let fmt = DateFormatter()
        fmt.timeZone = fortalezaTimeZone
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return fmt.string(from: Date(timeIntervalSince1970: ms / 1000.0))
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
        if let last = events.last, targetMs > last.timestampMs, events.count >= 2 {
            return projectedTide(atMs: targetMs)
        }
        return exactTide(atMs: targetMs, shiftMs: 0, isEstimated: false)
    }

    private func exactTide(atMs targetMs: Double, shiftMs: Double, isEstimated: Bool) -> TideReading? {
        let idx = bisectRight(targetMs: targetMs)
        if idx < 0 {
            let first = shiftedEvent(events[0], byMs: shiftMs)
            return TideReading(
                height: first.height,
                trend: .unknown,
                prev: nil,
                next: first,
                fraction: 0,
                isEstimated: isEstimated
            )
        }

        let prev = events[idx]
        guard idx + 1 < events.count else {
            let shiftedPrev = shiftedEvent(prev, byMs: shiftMs)
            return TideReading(
                height: shiftedPrev.height,
                trend: .unknown,
                prev: shiftedPrev,
                next: nil,
                fraction: 1,
                isEstimated: isEstimated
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
            prev: shiftedEvent(prev, byMs: shiftMs),
            next: shiftedEvent(next, byMs: shiftMs),
            fraction: frac,
            isEstimated: isEstimated
        )
    }

    private func projectedTide(atMs targetMs: Double) -> TideReading? {
        guard let last = events.last, let first = events.first else { return nil }
        let cycle = Self.harmonicFallbackCycleMs
        // Ensure shifted timestamp lands within [first.timestampMs, last.timestampMs]
        let delta = targetMs - last.timestampMs
        let k = floor(delta / cycle) + 1.0
        let shiftMs = k * cycle
        var mappedMs = targetMs - shiftMs
        if mappedMs < first.timestampMs {
            // Table shorter than 1 synodic cycle (e.g. small unit test fixture): wrap inside available span
            let span = max(1.0, last.timestampMs - first.timestampMs)
            let steps = floor((targetMs - first.timestampMs) / span)
            let localShift = steps * span
            mappedMs = targetMs - localShift
            return exactTide(atMs: mappedMs, shiftMs: localShift, isEstimated: true)
        }
        return exactTide(atMs: mappedMs, shiftMs: shiftMs, isEstimated: true)
    }

    private func shiftedEvent(_ indexed: IndexedEvent, byMs shiftMs: Double) -> TideEvent {
        guard shiftMs != 0 else { return indexed.event }
        return TideEvent(
            iso: Self.msToISO(indexed.timestampMs + shiftMs),
            height: indexed.event.height,
            type: indexed.event.type
        )
    }

    public func nextExtremes(after date: Date = Date(), count: Int = 4) -> [TideEvent] {
        guard !events.isEmpty, count > 0 else { return [] }
        let targetMs = date.timeIntervalSince1970 * 1000.0
        var results: [TideEvent] = []
        let idx = bisectRight(targetMs: targetMs)
        let start = max(0, idx + 1)
        if start < events.count {
            let end = min(events.count, start + count)
            results.append(contentsOf: events[start..<end].map(\.event))
        }

        if results.count < count, let last = events.last, let first = events.first {
            let cycle = Self.harmonicFallbackCycleMs
            let tableSpan = max(1.0, last.timestampMs - first.timestampMs)
            let effectiveCycle = tableSpan >= cycle ? cycle : tableSpan
            var k = 1.0
            let maxCycles = 24
            while results.count < count && Int(k) <= maxCycles {
                let shiftMs = k * effectiveCycle
                let windowStartMs = last.timestampMs - effectiveCycle
                for indexed in events where indexed.timestampMs > windowStartMs {
                    let projectedMs = indexed.timestampMs + shiftMs
                    if projectedMs > targetMs {
                        results.append(shiftedEvent(indexed, byMs: shiftMs))
                        if results.count >= count { break }
                    }
                }
                k += 1.0
            }
        }
        return results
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
