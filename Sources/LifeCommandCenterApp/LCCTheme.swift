import LifeCommandCenterCore
import SwiftUI

enum LCCColorMode: String, CaseIterable {
    case standard
    case bloomberg

    var buttonTitle: String {
        switch self {
        case .standard: return "Bloomberg"
        case .bloomberg: return "Standard"
        }
    }
}

enum LCCMood: String, CaseIterable, Identifiable {
    case high = "HIGH"
    case good = "GOOD"
    case flat = "FLAT"
    case low = "LOW"
    case rest = "REST"

    var id: String { rawValue }

    var legacyValues: [String] {
        switch self {
        case .high: return ["🔥"]
        case .good: return ["💪"]
        case .flat: return ["😌"]
        case .low: return ["😴"]
        case .rest: return ["🤕"]
        }
    }

    static func canonical(_ stored: String?) -> String? {
        guard let stored, !stored.isEmpty else { return nil }
        if let match = allCases.first(where: { $0.rawValue == stored || $0.legacyValues.contains(stored) }) {
            return match.rawValue
        }
        return stored
    }
}

struct LCCPalette: Equatable {
    var mode: LCCColorMode

    var isBloomberg: Bool { mode == .bloomberg }

    var background: Color {
        isBloomberg ? Color(lccHex: 0x000000) : Color.clear
    }

    var surface: Color {
        isBloomberg ? Color(lccHex: 0x0D0D0D) : Color.clear
    }

    var border: Color {
        isBloomberg ? Color(lccHex: 0x262626) : Color.secondary.opacity(0.2)
    }

    var amber: Color { Color(lccHex: 0xFFA028) }
    var white: Color { Color(lccHex: 0xFFFFFF) }
    var muted: Color { Color(lccHex: 0x8E8E93) }
    var mint: Color { Color(lccHex: 0x4AF6C3) }
    var red: Color { Color(lccHex: 0xFF433D) }
    var blue: Color { Color(lccHex: 0x0068FF) }
    var cyan: Color { Color(lccHex: 0x28B8D5) }
    var yellow: Color { Color(lccHex: 0xFBFF00) }

    var accent: Color {
        isBloomberg ? amber : Color.accentColor
    }

    var ok: Color {
        isBloomberg ? mint : Color.green
    }

    var warn: Color {
        isBloomberg ? amber : Color.orange
    }

    var danger: Color {
        isBloomberg ? red : Color.red
    }

    var info: Color {
        isBloomberg ? blue : Color.blue
    }

    func verdict(_ state: VerdictState) -> Color {
        switch state {
        case .go: return ok
        case .nogo: return warn
        case .blocked: return danger
        case .checking: return info
        }
    }
}

private struct LCCPaletteKey: EnvironmentKey {
    static let defaultValue = LCCPalette(mode: .standard)
}

extension EnvironmentValues {
    var lccPalette: LCCPalette {
        get { self[LCCPaletteKey.self] }
        set { self[LCCPaletteKey.self] = newValue }
    }
}

extension Color {
    init(lccHex: UInt32) {
        let r = Double((lccHex >> 16) & 0xFF) / 255.0
        let g = Double((lccHex >> 8) & 0xFF) / 255.0
        let b = Double(lccHex & 0xFF) / 255.0
        self = Color(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}
