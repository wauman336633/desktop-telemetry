import AppKit
import SwiftUI

private extension Notification.Name {
    static let desktopTelemetryShowSettings = Notification.Name("io.github.wauman336633.DesktopTelemetry.showSettings")
}

@main
@MainActor
final class DesktopTelemetryAppDelegate: NSObject, NSApplicationDelegate {
    private static let statusItemAutosaveName = "io.github.wauman336633.DesktopTelemetry.statusItem"

    private let settings = AppSettings()
    private let store = TelemetryStore()
    private let launchAtLogin = LaunchAtLoginManager()
    private let updater = AppUpdater()
    private var windowManager: DesktopWindowManager?
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var settingsWindow: NSWindow?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObserver: NSObjectProtocol?

    static func main() {
        let app = NSApplication.shared
        let delegate = DesktopTelemetryAppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            app.run()
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // すでに別プロセスで起動済みの場合は既存インスタンスの設定ウィンドウを前面表示して終了する
        // （メニューバーアイコンがノッチ等で隠れたときに、アプリを再度開くだけで設定へアクセス可能にする）
        if forwardToExistingInstanceIfRunning() {
            NSApp.terminate(nil)
            return
        }

        let manager = DesktopWindowManager(settings: settings, store: store)
        manager.onOcclusionChanged = { [weak self] isVisible in
            guard let self else { return }
            if isVisible {
                self.store.refreshNowIfNeeded()
            }
        }
        self.windowManager = manager
        manager.start()

        setupMenuBar()
        setupWorkspaceObservers()
        setupDistributedObservers()
        updater.startPeriodicChecks { [weak self] in
            self?.settings.updateMode ?? .notifyOnly
        }

        store.start(
            intervalProvider: { [weak self] in
                self?.settings.refreshInterval ?? 1.0
            },
            shouldRenderHUD: { [weak self] in
                guard let self else { return false }
                guard self.settings.isVisible else { return false }
                if self.settings.pauseWhenOccluded {
                    return self.windowManager?.hasVisibleOverlay ?? true
                }
                return true
            },
            shouldUpdateMenuBar: { [weak self] in
                self?.settings.showCPUInMenuBar ?? false
            },
            smoothTransitionEnabled: { [weak self] in
                self?.settings.enableSmoothTransition ?? true
            },
            onMenuBarCPUUpdate: { [weak self] cpuPercent in
                self?.updateMenuBarTitle(cpuPercent: cpuPercent)
            }
        )
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettingsWindow()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        let nc = NSWorkspace.shared.notificationCenter
        for obs in workspaceObservers {
            nc.removeObserver(obs)
        }
        workspaceObservers.removeAll()
        if let distributedObserver {
            DistributedNotificationCenter.default().removeObserver(distributedObserver)
            self.distributedObserver = nil
        }
        updater.stop()
        store.stop()
        windowManager?.stop()
    }

    private func forwardToExistingInstanceIfRunning() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty else {
            return false
        }
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let existing = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != currentPID && !$0.isTerminated }
        guard !existing.isEmpty else {
            return false
        }
        DistributedNotificationCenter.default().postNotificationName(
            .desktopTelemetryShowSettings,
            object: bundleID,
            userInfo: nil,
            deliverImmediately: true
        )
        return true
    }

    private func setupDistributedObservers() {
        let bundleID = Bundle.main.bundleIdentifier
        distributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: .desktopTelemetryShowSettings,
            object: bundleID,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.showSettingsWindow()
            }
        }
    }

    private func setupWorkspaceObservers() {
        let nc = NSWorkspace.shared.notificationCenter

        let sleepNames: [NSNotification.Name] = [
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification
        ]
        for name in sleepNames {
            let obs = nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.store.setSystemAsleep(true)
                }
            }
            workspaceObservers.append(obs)
        }

        let wakeNames: [NSNotification.Name] = [
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]
        for name in wakeNames {
            let obs = nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.store.setSystemAsleep(false)
                }
            }
            workspaceObservers.append(obs)
        }
    }

    private func setupMenuBar() {
        createStatusItem()

        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        pop.contentSize = NSSize(width: 325, height: 675)
        let popVC = NSHostingController(rootView: makeSettingsRootView(showMenuBarHint: false))
        popVC.preferredContentSize = NSSize(width: 325, height: 675)
        pop.contentViewController = popVC
        self.popover = pop
    }

    private func createStatusItem(resetSavedPosition: Bool = false) {
        if let existing = statusItem {
            NSStatusBar.system.removeStatusItem(existing)
            statusItem = nil
        }

        if resetSavedPosition {
            let defaults = UserDefaults.standard
            defaults.removeObject(forKey: "NSStatusItem Preferred Position \(Self.statusItemAutosaveName)")
            defaults.removeObject(forKey: "NSStatusItem Visible \(Self.statusItemAutosaveName)")
            defaults.synchronize()
        }

        let initialLength = settings.showCPUInMenuBar ? NSStatusItem.variableLength : NSStatusItem.squareLength
        let item = NSStatusBar.system.statusItem(withLength: initialLength)
        item.autosaveName = Self.statusItemAutosaveName
        item.isVisible = true

        if let button = item.button {
            button.image = Self.makeStatusBarIcon()
            button.imageScaling = .scaleProportionallyDown
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.toolTip = "DesktopTelemetry"
            button.action = #selector(togglePopover(_:))
            button.target = self
        }
        self.statusItem = item
        updateMenuBarTitle(cpuPercent: store.snapshot.cpu.totalUsage)
    }

    private static func makeStatusBarIcon() -> NSImage {
        let candidates = [
            "gauge.with.dots.needle.67percent",
            "gauge.medium",
            "gauge",
            "cpu"
        ]
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        for name in candidates {
            if let symbol = NSImage(systemSymbolName: name, accessibilityDescription: "DesktopTelemetry") {
                let configured = symbol.withSymbolConfiguration(config) ?? symbol
                configured.isTemplate = true
                return configured
            }
        }

        let fallback = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            NSColor.labelColor.setStroke()
            let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 2.5, dy: 2.5))
            circle.lineWidth = 1.6
            circle.stroke()
            let needle = NSBezierPath()
            needle.move(to: NSPoint(x: rect.midX, y: rect.midY))
            needle.line(to: NSPoint(x: rect.maxX - 4, y: rect.maxY - 4))
            needle.lineWidth = 1.6
            needle.stroke()
            return true
        }
        fallback.isTemplate = true
        return fallback
    }

    private func makeSettingsRootView(showMenuBarHint: Bool) -> MenuBarPopoverView {
        MenuBarPopoverView(
            settings: settings,
            store: store,
            launchAtLogin: launchAtLogin,
            updater: updater,
            showMenuBarRecoveryBanner: showMenuBarHint,
            displaysProvider: { [weak self] in
                self?.windowManager?.availableDisplays() ?? []
            },
            onDisplayConfigChanged: { [weak self] in
                self?.windowManager?.rebuildWindows()
                self?.store.refreshNowIfNeeded()
            },
            onBackdropChanged: { [weak self] in
                self?.windowManager?.updateWindowOpacityConfiguration()
            },
            onMenuBarDisplayChanged: { [weak self] in
                guard let self else { return }
                self.updateMenuBarTitle(cpuPercent: self.store.snapshot.cpu.totalUsage)
            },
            onResetMenuBarIcon: { [weak self] in
                self?.createStatusItem(resetSavedPosition: true)
            },
            onOpenMenuBarSystemSettings: {
                Self.openMenuBarSystemSettings()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )
    }

    private static func openMenuBarSystemSettings() {
        let urls = [
            "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension",
            "x-apple.systempreferences:"
        ]
        for raw in urls {
            if let url = URL(string: raw), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    private func showSettingsWindow() {
        launchAtLogin.refresh()
        popover?.performClose(nil)

        // アプリ本体を開き直して設定ウィンドウを表示した際は、メニューバーアイコンが
        // ノッチや macOS Tahoe のメニューバー設定で隠れているケースが多いため常に救済バナーを出す
        let contentView = makeSettingsRootView(showMenuBarHint: true)
        let defaultSize = NSSize(width: 350, height: 680)

        if let existing = settingsWindow {
            let currentSize = existing.contentLayoutRect.size
            let targetSize = NSSize(
                width: max(340, currentSize.width),
                height: max(480, currentSize.height)
            )
            if let hosting = existing.contentView as? NSHostingView<MenuBarPopoverView> {
                hosting.rootView = contentView
                hosting.frame = NSRect(origin: .zero, size: targetSize)
                hosting.needsLayout = true
                hosting.layoutSubtreeIfNeeded()
            } else {
                let hosting = NSHostingView(rootView: contentView)
                hosting.frame = NSRect(origin: .zero, size: targetSize)
                hosting.autoresizingMask = [.width, .height]
                existing.contentView = hosting
                existing.setContentSize(targetSize)
                hosting.layoutSubtreeIfNeeded()
            }
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: defaultSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "DesktopTelemetry 設定"
        window.minSize = NSSize(width: 340, height: 480)
        window.isReleasedWhenClosed = false

        // macOS 15/26 (Tahoe) で NSHostingController + ScrollView が高さ 0 に潰れて
        // 空ウィンドウになる現象を防ぐため、NSHostingView + 明示フレームで配置する
        let hostingView = NSHostingView(rootView: contentView)
        hostingView.frame = NSRect(origin: .zero, size: defaultSize)
        hostingView.autoresizingMask = [.width, .height]
        window.contentView = hostingView
        window.setContentSize(defaultSize)
        hostingView.needsLayout = true
        hostingView.layoutSubtreeIfNeeded()
        window.center()
        self.settingsWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func updateMenuBarTitle(cpuPercent: Double) {
        guard let item = statusItem, let button = item.button else { return }
        if settings.showCPUInMenuBar {
            item.length = NSStatusItem.variableLength
            button.imagePosition = .imageLeading
            button.title = String(format: " %2.0f%%", cpuPercent)
        } else {
            item.length = NSStatusItem.squareLength
            button.imagePosition = .imageOnly
            button.title = ""
        }
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem?.button, let popover else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            launchAtLogin.refresh()
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}
