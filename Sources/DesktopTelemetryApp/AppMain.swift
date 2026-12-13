import AppKit
import SwiftUI

@main
@MainActor
final class DesktopTelemetryAppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private let store = TelemetryStore()
    private let launchAtLogin = LaunchAtLoginManager()
    private let updater = AppUpdater()
    private var windowManager: DesktopWindowManager?
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var workspaceObservers: [NSObjectProtocol] = []

    static func main() {
        let app = NSApplication.shared
        let delegate = DesktopTelemetryAppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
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

    func applicationWillTerminate(_ notification: Notification) {
        let nc = NSWorkspace.shared.notificationCenter
        for obs in workspaceObservers {
            nc.removeObserver(obs)
        }
        workspaceObservers.removeAll()
        updater.stop()
        store.stop()
        windowManager?.stop()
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
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(
                systemSymbolName: "gauge.with.dots.needle.67percent",
                accessibilityDescription: "DesktopTelemetry"
            )
            button.imagePosition = .imageLeading
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.action = #selector(togglePopover(_:))
            button.target = self
        }
        self.statusItem = item

        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        pop.contentSize = NSSize(width: 325, height: 675)
        pop.contentViewController = NSHostingController(
            rootView: MenuBarPopoverView(
                settings: settings,
                store: store,
                launchAtLogin: launchAtLogin,
                updater: updater,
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
                onQuit: {
                    NSApp.terminate(nil)
                }
            )
        )
        self.popover = pop
        updateMenuBarTitle(cpuPercent: 0)
    }

    private func updateMenuBarTitle(cpuPercent: Double) {
        guard let button = statusItem?.button else { return }
        if settings.showCPUInMenuBar {
            button.title = String(format: " %2.0f%%", cpuPercent)
        } else {
            button.title = ""
        }
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem?.button, let popover else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            launchAtLogin.refresh()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}
