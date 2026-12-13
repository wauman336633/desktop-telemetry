import AppKit
import SwiftUI

final class DesktopOverlayWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class DesktopWindowManager {
    private let settings: AppSettings
    private let store: TelemetryStore
    private var windowsByDisplayID: [String: DesktopOverlayWindow] = [:]
    private var screenObserver: NSObjectProtocol?
    private var occlusionObserver: NSObjectProtocol?

    public var onOcclusionChanged: ((Bool) -> Void)?
    public private(set) var hasVisibleOverlay: Bool = true

    init(settings: AppSettings, store: TelemetryStore) {
        self.settings = settings
        self.store = store
    }

    func start() {
        rebuildWindows()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.rebuildWindows()
            }
        }

        occlusionObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let window = notification.object as? DesktopOverlayWindow else { return }
            Task { @MainActor in
                guard let self, self.windowsByDisplayID.values.contains(where: { $0 === window }) else { return }
                self.recomputeOcclusionState()
            }
        }
    }

    func stop() {
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
            screenObserver = nil
        }
        if let observer = occlusionObserver {
            NotificationCenter.default.removeObserver(observer)
            occlusionObserver = nil
        }
        for window in windowsByDisplayID.values {
            window.orderOut(nil)
            window.close()
        }
        windowsByDisplayID.removeAll()
    }

    func availableDisplays() -> [DisplayInfo] {
        let mainID = NSScreen.main.map(Self.displayID(for:))
        return NSScreen.screens.enumerated().map { index, screen in
            let id = Self.displayID(for: screen)
            let size = screen.frame.size
            let name = screen.localizedName.isEmpty ? "Display \(index + 1)" : screen.localizedName
            return DisplayInfo(
                id: id,
                name: name,
                resolutionText: "\(Int(size.width))×\(Int(size.height))",
                isMain: id == mainID
            )
        }
    }

    func updateWindowOpacityConfiguration() {
        let fullyOpaque = settings.backgroundOpacity >= 0.999
        let opaqueBG = NSColor(settings.backgroundColor).withAlphaComponent(1.0)
        for window in windowsByDisplayID.values {
            window.isOpaque = fullyOpaque
            window.backgroundColor = fullyOpaque ? opaqueBG : .clear
            if let layer = window.contentView?.layer {
                layer.backgroundColor = fullyOpaque ? opaqueBG.cgColor : NSColor.clear.cgColor
            }
        }
    }

    func rebuildWindows() {
        let screens = NSScreen.screens
        let activeIDs = Set(screens.map(Self.displayID(for:)))

        // 切断されたディスプレイのウィンドウを破棄
        for (id, window) in windowsByDisplayID where !activeIDs.contains(id) {
            window.orderOut(nil)
            window.close()
            windowsByDisplayID.removeValue(forKey: id)
        }

        for screen in screens {
            let id = Self.displayID(for: screen)
            let shouldShow = settings.isVisible && settings.isDisplayEnabled(id)

            if shouldShow {
                let window: DesktopOverlayWindow
                if let existing = windowsByDisplayID[id] {
                    window = existing
                } else {
                    window = createWindow(for: screen)
                    windowsByDisplayID[id] = window
                }
                window.setFrame(screen.frame, display: true)
                if let hosting = window.contentView as? NSHostingView<DesktopCanvasView> {
                    hosting.rootView = DesktopCanvasView(
                        settings: settings,
                        store: store,
                        safeInsets: Self.safeInsets(for: screen)
                    )
                }
                window.orderBack(nil)
            } else if let existing = windowsByDisplayID[id] {
                existing.orderOut(nil)
            }
        }

        updateWindowOpacityConfiguration()
        recomputeOcclusionState()
    }

    private func recomputeOcclusionState() {
        let activeWindows = windowsByDisplayID.values.filter { $0.isVisible }
        let anyVisible: Bool
        if activeWindows.isEmpty {
            anyVisible = false
        } else {
            anyVisible = activeWindows.contains { $0.occlusionState.contains(.visible) }
        }

        if anyVisible != hasVisibleOverlay {
            hasVisibleOverlay = anyVisible
            onOcclusionChanged?(anyVisible)
        }
    }

    private func createWindow(for screen: NSScreen) -> DesktopOverlayWindow {
        let window = DesktopOverlayWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )

        // 壁紙の直上・デスクトップアイコンの背後
        let desktopLevel = Int(CGWindowLevelForKey(.desktopWindow))
        window.level = NSWindow.Level(rawValue: desktopLevel)

        // OS標準の「デスクトップを表示」や Mission Control でも動かさず全Spacesに常駐
        window.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle,
            .fullScreenAuxiliary
        ]

        let fullyOpaque = settings.backgroundOpacity >= 0.999
        let opaqueBG = NSColor(settings.backgroundColor).withAlphaComponent(1.0)
        window.isOpaque = fullyOpaque
        window.backgroundColor = fullyOpaque ? opaqueBG : .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false

        let rootView = DesktopCanvasView(
            settings: settings,
            store: store,
            safeInsets: Self.safeInsets(for: screen)
        )
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = fullyOpaque ? opaqueBG.cgColor : NSColor.clear.cgColor
        window.contentView = hostingView

        return window
    }

    static func safeInsets(for screen: NSScreen) -> EdgeInsets {
        let full = screen.frame
        let visible = screen.visibleFrame
        let top = max(0, full.maxY - visible.maxY)
        let bottom = max(0, visible.minY - full.minY)
        let leading = max(0, visible.minX - full.minX)
        let trailing = max(0, full.maxX - visible.maxX)
        return EdgeInsets(top: top, leading: leading, bottom: bottom, trailing: trailing)
    }

    static func displayID(for screen: NSScreen) -> String {
        if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return String(number.uint32Value)
        }
        return "\(Int(screen.frame.origin.x))_\(Int(screen.frame.origin.y))_\(Int(screen.frame.width))"
    }
}
