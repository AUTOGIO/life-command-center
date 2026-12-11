import Foundation

/// Async Open-Meteo wind client (no API key required).
public struct WeatherService: Sendable {
    public static let kmhToKt: Double = 0.539957

    private struct CurrentResponse: Decodable {
        struct CurrentPayload: Decodable {
            let wind_speed_10m: Double
            let wind_direction_10m: Double
            let wind_gusts_10m: Double
            let temperature_2m: Double
        }
        let current: CurrentPayload
    }

    private struct ForecastResponse: Decodable {
        struct HourlyPayload: Decodable {
            let time: [String]
            let wind_speed_10m: [Double]
            let wind_gusts_10m: [Double]
            let wind_direction_10m: [Double]
        }
        let hourly: HourlyPayload
    }

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public static func windDirectionLabel(_ degrees: Double) -> String {
        let dirs = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let idx = Int((degrees / 45.0).rounded()) % 8
        return dirs[(idx + 8) % 8]
    }

    public func fetchCurrentWind(lat: Double, lon: Double) async throws -> WindCurrent {
        guard let url = URL(
            string: "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=wind_speed_10m,wind_direction_10m,wind_gusts_10m,temperature_2m&wind_speed_unit=kmh&timezone=America%2FFortaleza"
        ) else {
            throw LCCError.networkError("Invalid Open-Meteo URL")
        }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw LCCError.networkError("Open-Meteo HTTP error")
        }
        let decoded = try JSONDecoder().decode(CurrentResponse.self, from: data)
        let cur = decoded.current
        let speedKt = (cur.wind_speed_10m * Self.kmhToKt * 10.0).rounded() / 10.0
        let gustsKt = (cur.wind_gusts_10m * Self.kmhToKt * 10.0).rounded() / 10.0
        return WindCurrent(
            speedKt: speedKt,
            gustsKt: gustsKt,
            speedKmh: cur.wind_speed_10m,
            gustsKmh: cur.wind_gusts_10m,
            directionDeg: cur.wind_direction_10m,
            directionLabel: Self.windDirectionLabel(cur.wind_direction_10m),
            temperatureC: cur.temperature_2m.rounded(),
            fetchedAt: Date()
        )
    }

    public func fetch48hWind(lat: Double, lon: Double) async throws -> [WindHourlyPoint] {
        guard let url = URL(
            string: "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&hourly=wind_speed_10m,wind_gusts_10m,wind_direction_10m&wind_speed_unit=kmh&forecast_hours=48&timezone=America%2FFortaleza"
        ) else {
            throw LCCError.networkError("Invalid Open-Meteo 48h URL")
        }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw LCCError.networkError("Open-Meteo 48h HTTP error")
        }
        let decoded = try JSONDecoder().decode(ForecastResponse.self, from: data)
        let h = decoded.hourly
        let count = min(h.time.count, h.wind_speed_10m.count, h.wind_gusts_10m.count, h.wind_direction_10m.count)

        var points: [WindHourlyPoint] = []
        points.reserveCapacity(count)
        for i in 0..<count {
            let iso = h.time[i]
            let ms = TideEngine.isoToMs(iso) ?? Date().timeIntervalSince1970 * 1000.0
            let ts = Date(timeIntervalSince1970: ms / 1000.0)
            points.append(WindHourlyPoint(
                timeISO: iso,
                timestamp: ts,
                speedKt: (h.wind_speed_10m[i] * Self.kmhToKt * 10.0).rounded() / 10.0,
                gustsKt: (h.wind_gusts_10m[i] * Self.kmhToKt * 10.0).rounded() / 10.0,
                directionDeg: h.wind_direction_10m[i]
            ))
        }
        return points
    }
}
