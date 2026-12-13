import AppKit
import Foundation
import Observation
import SwiftUI

public enum HUDAccent: String, CaseIterable, Identifiable, Sendable {
    case cyan = "cyan"
    case emerald = "emerald"
    case amber = "amber"
    case crimson = "crimson"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .cyan: return "シアン"
        case .emerald: return "グリーン"
        case .amber: return "アンバー"
        case .crimson: return "レッド"
        }
    }

    public var primaryColor: Color {
        switch self {
        case .cyan: return Color(red: 0.20, green: 0.80, blue: 0.99)
        case .emerald: return Color(red: 0.18, green: 0.88, blue: 0.56)
        case .amber: return Color(red: 1.00, green: 0.72, blue: 0.16)
        case .crimson: return Color(red: 1.00, green: 0.30, blue: 0.42)
        }
    }

    public var secondaryColor: Color {
        switch self {
        case .cyan: return Color(red: 0.20, green: 0.88, blue: 0.65)
        case .emerald: return Color(red: 0.25, green: 0.82, blue: 0.98)
        case .amber: return Color(red: 0.98, green: 0.42, blue: 0.22)
        case .crimson: return Color(red: 0.98, green: 0.68, blue: 0.20)
        }
    }
}

public enum UpdateMode: String, CaseIterable, Identifiable, Sendable {
    case notifyOnly = "notifyOnly"
    case automatic = "automatic"
    case manual = "manual"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .notifyOnly: return "通知してクリック更新"
        case .automatic: return "自動で更新・再起動"
        case .manual: return "自動確認しない"
        }
    }

    public var shortLabel: String {
        switch self {
        case .notifyOnly: return "クリック更新"
        case .automatic: return "自動更新"
        case .manual: return "手動のみ"
        }
    }
}

public struct DisplayInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let resolutionText: String
    public let isMain: Bool
}

@MainActor
@Observable
public final class AppSettings {
    private enum Keys {
        static let backgroundColorHex = "dt.bgColorHex"
        static let backgroundOpacity = "dt.bgOpacity"
        static let hudOpacity = "dt.hudOpacity"
        static let hudAutoScale = "dt.hudAutoScale"
        static let hudScale = "dt.hudScale"
        static let pauseWhenOccluded = "dt.pauseWhenOccluded"
        static let enableScanSweep = "dt.enableScanSweep"
        static let enableSmoothTransition = "dt.enableSmoothTransition"
        static let accent = "dt.accent"
        static let refreshInterval = "dt.refreshInterval"
        static let disabledDisplays = "dt.disabledDisplays"
        static let isVisible = "dt.isVisible"
        static let showCPUInMenuBar = "dt.showCPUInMenuBar"
        static let updateMode = "dt.updateMode"
    }

    private let defaults: UserDefaults

    public var backgroundColorHex: String {
        didSet { defaults.set(backgroundColorHex, forKey: Keys.backgroundColorHex) }
    }

    public var backgroundOpacity: Double {
        didSet { defaults.set(backgroundOpacity, forKey: Keys.backgroundOpacity) }
    }

    public var hudOpacity: Double {
        didSet { defaults.set(hudOpacity, forKey: Keys.hudOpacity) }
    }

    public var hudAutoScale: Bool {
        didSet { defaults.set(hudAutoScale, forKey: Keys.hudAutoScale) }
    }

    public var hudScale: Double {
        didSet { defaults.set(hudScale, forKey: Keys.hudScale) }
    }

    public var pauseWhenOccluded: Bool {
        didSet { defaults.set(pauseWhenOccluded, forKey: Keys.pauseWhenOccluded) }
    }

    public var enableScanSweep: Bool {
        didSet { defaults.set(enableScanSweep, forKey: Keys.enableScanSweep) }
    }

    public var enableSmoothTransition: Bool {
        didSet { defaults.set(enableSmoothTransition, forKey: Keys.enableSmoothTransition) }
    }

    public var accent: HUDAccent {
        didSet { defaults.set(accent.rawValue, forKey: Keys.accent) }
    }

    public var refreshInterval: Double {
        didSet { defaults.set(refreshInterval, forKey: Keys.refreshInterval) }
    }

    public var disabledDisplayIDs: Set<String> {
        didSet { defaults.set(Array(disabledDisplayIDs), forKey: Keys.disabledDisplays) }
    }

    public var isVisible: Bool {
        didSet { defaults.set(isVisible, forKey: Keys.isVisible) }
    }

    public var showCPUInMenuBar: Bool {
        didSet { defaults.set(showCPUInMenuBar, forKey: Keys.showCPUInMenuBar) }
    }

    public var updateMode: UpdateMode {
        didSet { defaults.set(updateMode.rawValue, forKey: Keys.updateMode) }
    }

    public var backgroundColor: Color {
        get { Color(hex: backgroundColorHex) ?? .black }
        set {
            if let hex = newValue.toHexString() {
                backgroundColorHex = hex
            }
        }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        self.backgroundColorHex = defaults.string(forKey: Keys.backgroundColorHex) ?? "#000000"

        let savedBgOpacity = defaults.object(forKey: Keys.backgroundOpacity) as? Double
        self.backgroundOpacity = savedBgOpacity.map { min(1.0, max(0.0, $0)) } ?? 1.0

        let savedHudOpacity = defaults.object(forKey: Keys.hudOpacity) as? Double
        self.hudOpacity = savedHudOpacity.map { min(1.0, max(0.25, $0)) } ?? 0.96

        if defaults.object(forKey: Keys.hudAutoScale) != nil {
            self.hudAutoScale = defaults.bool(forKey: Keys.hudAutoScale)
        } else {
            self.hudAutoScale = true
        }

        let savedHudScale = defaults.object(forKey: Keys.hudScale) as? Double
        self.hudScale = savedHudScale.map { min(1.5, max(0.75, $0)) } ?? 1.0

        if defaults.object(forKey: Keys.pauseWhenOccluded) != nil {
            self.pauseWhenOccluded = defaults.bool(forKey: Keys.pauseWhenOccluded)
        } else {
            self.pauseWhenOccluded = true
        }

        if defaults.object(forKey: Keys.enableScanSweep) != nil {
            self.enableScanSweep = defaults.bool(forKey: Keys.enableScanSweep)
        } else {
            self.enableScanSweep = false
        }

        if defaults.object(forKey: Keys.enableSmoothTransition) != nil {
            self.enableSmoothTransition = defaults.bool(forKey: Keys.enableSmoothTransition)
        } else {
            self.enableSmoothTransition = true
        }

        if let raw = defaults.string(forKey: Keys.accent), let parsed = HUDAccent(rawValue: raw) {
            self.accent = parsed
        } else {
            self.accent = .cyan
        }

        let savedInterval = defaults.object(forKey: Keys.refreshInterval) as? Double
        self.refreshInterval = savedInterval.map { min(10.0, max(0.5, $0)) } ?? 1.0

        let savedDisabled = defaults.stringArray(forKey: Keys.disabledDisplays) ?? []
        self.disabledDisplayIDs = Set(savedDisabled)

        if defaults.object(forKey: Keys.isVisible) != nil {
            self.isVisible = defaults.bool(forKey: Keys.isVisible)
        } else {
            self.isVisible = true
        }

        if defaults.object(forKey: Keys.showCPUInMenuBar) != nil {
            self.showCPUInMenuBar = defaults.bool(forKey: Keys.showCPUInMenuBar)
        } else {
            // ノッチ付き MacBook 等でメニューバー幅不足により自動非表示になるのを防ぐため、
            // 初回は最小幅（アイコンのみ）をデフォルトとする
            self.showCPUInMenuBar = false
        }

        if let rawMode = defaults.string(forKey: Keys.updateMode),
           let parsedMode = UpdateMode(rawValue: rawMode) {
            self.updateMode = parsedMode
        } else {
            self.updateMode = .notifyOnly
        }
    }

    public func isDisplayEnabled(_ id: String) -> Bool {
        !disabledDisplayIDs.contains(id)
    }

    public func setDisplay(_ id: String, enabled: Bool) {
        if enabled {
            disabledDisplayIDs.remove(id)
        } else {
            disabledDisplayIDs.insert(id)
        }
    }
}

public extension Color {
    init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let intVal = UInt64(cleaned, radix: 16) else { return nil }
        let r = Double((intVal >> 16) & 0xFF) / 255.0
        let g = Double((intVal >> 8) & 0xFF) / 255.0
        let b = Double(intVal & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }

    func toHexString() -> String? {
        let nsColor = NSColor(self).usingColorSpace(.sRGB)
        guard let nsColor else { return nil }
        let r = Int(round(nsColor.redComponent * 255))
        let g = Int(round(nsColor.greenComponent * 255))
        let b = Int(round(nsColor.blueComponent * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
