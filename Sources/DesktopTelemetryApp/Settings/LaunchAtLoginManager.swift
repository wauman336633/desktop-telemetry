import AppKit
import Foundation
import Observation
import ServiceManagement

@MainActor
@Observable
public final class LaunchAtLoginManager {
    public private(set) var isEnabled: Bool = false
    public private(set) var statusDescription: String = ""
    public private(set) var requiresApproval: Bool = false
    public private(set) var lastErrorMessage: String?

    public var isRunningFromAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension.lowercased() == "app"
    }

    public init() {
        refresh()
    }

    public func refresh() {
        guard isRunningFromAppBundle else {
            isEnabled = false
            requiresApproval = false
            statusDescription = ".app 経由の起動時のみ登録可能"
            return
        }

        let status = SMAppService.mainApp.status
        switch status {
        case .enabled:
            isEnabled = true
            requiresApproval = false
            statusDescription = "有効（システム設定のログイン項目に登録済）"
        case .requiresApproval:
            isEnabled = true
            requiresApproval = true
            statusDescription = "システム設定 ＞ ログイン項目で許可が必要です"
        case .notRegistered:
            isEnabled = false
            requiresApproval = false
            statusDescription = "無効"
        case .notFound:
            isEnabled = false
            requiresApproval = false
            statusDescription = "アプリバンドルを検出できません"
        @unknown default:
            isEnabled = false
            requiresApproval = false
            statusDescription = "状態不明"
        }
    }

    public func setEnabled(_ enabled: Bool) {
        lastErrorMessage = nil
        guard isRunningFromAppBundle else {
            lastErrorMessage = "build/DesktopTelemetry.app から起動してください"
            refresh()
            return
        }

        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            lastErrorMessage = "登録変更に失敗: \(error.localizedDescription)"
        }
        refresh()
    }

    public func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
