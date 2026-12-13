import Foundation
import Observation
import TelemetryCore

@MainActor
@Observable
public final class TelemetryStore {
    /// 離散レイヤー（ヘッダー・プロセス一覧・ログ・HEX/CRCなど）：サンプル間隔ごとに1回だけ更新
    public private(set) var discreteSnapshot: TelemetrySnapshot = .empty

    /// 動的ゲージレイヤー（リング・波形・レーダー・コアLED・ルーラーなど）：遷移中のみ24〜30fpsで補間し完了後は0fps静止
    public private(set) var smoothState: SmoothTelemetryState = .empty

    public private(set) var isPowerSavingPaused: Bool = false

    public var snapshot: TelemetrySnapshot { discreteSnapshot }

    private let engine: TelemetryEngine
    private var loopTask: Task<Void, Never>?
    private var transitionTask: Task<Void, Never>?
    private var onMenuBarCPUUpdate: ((Double) -> Void)?
    private var shouldRenderHUDProvider: (() -> Bool)?
    private var shouldUpdateMenuBarProvider: (() -> Bool)?
    private var smoothTransitionProvider: (() -> Bool)?
    private var intervalProvider: (() -> Double)?
    private var isSystemAsleep: Bool = false
    /// 直前の確定サンプル（波形スライドウィンドウの基準配列を崩さないために保持）
    private var lastCommittedSmooth: SmoothTelemetryState = .empty

    public init(engine: TelemetryEngine = TelemetryEngine()) {
        self.engine = engine
    }

    public func start(
        intervalProvider: @escaping @MainActor () -> Double,
        shouldRenderHUD: @escaping @MainActor () -> Bool,
        shouldUpdateMenuBar: @escaping @MainActor () -> Bool,
        smoothTransitionEnabled: @escaping @MainActor () -> Bool,
        onMenuBarCPUUpdate: @escaping @MainActor (Double) -> Void
    ) {
        stop()
        self.intervalProvider = intervalProvider
        self.shouldRenderHUDProvider = shouldRenderHUD
        self.shouldUpdateMenuBarProvider = shouldUpdateMenuBar
        self.smoothTransitionProvider = smoothTransitionEnabled
        self.onMenuBarCPUUpdate = onMenuBarCPUUpdate

        loopTask = Task { [weak self] in
            guard let self else { return }
            // 初回はCPU/Network/DiskIO/libproc差分基準を作るために素早く1回ウォームアップ
            let warmup = await self.engine.collectSnapshot()
            self.discreteSnapshot = warmup
            let warmupSmooth = SmoothTelemetryState(snapshot: warmup)
            self.lastCommittedSmooth = warmupSmooth
            self.smoothState = warmupSmooth
            self.onMenuBarCPUUpdate?(warmup.cpu.totalUsage)

            try? await Task.sleep(for: .milliseconds(380))

            while !Task.isCancelled {
                if self.isSystemAsleep {
                    self.cancelTransition()
                    self.isPowerSavingPaused = true
                    try? await Task.sleep(for: .seconds(2.0))
                    continue
                }

                let renderHUD = self.shouldRenderHUDProvider?() ?? true
                let updateMenuBar = self.shouldUpdateMenuBarProvider?() ?? true

                if renderHUD {
                    self.isPowerSavingPaused = false
                    let sampleStart = ProcessInfo.processInfo.systemUptime
                    let next = await self.engine.collectSnapshot()
                    self.onMenuBarCPUUpdate?(next.cpu.totalUsage)
                    let interval = max(0.5, intervalProvider())
                    self.applySnapshot(next, interval: interval)
                    // collectSnapshot() の実行時間を差し引いて正確な周期で次のサンプルを刻む
                    let collectElapsed = ProcessInfo.processInfo.systemUptime - sampleStart
                    let sleepTime = max(0.05, interval - collectElapsed)
                    try? await Task.sleep(for: .seconds(sleepTime))
                } else {
                    // HUDが他アプリの裏に隠れている／非表示の間はSwiftUI再描画ゼロ
                    self.cancelTransition()
                    self.isPowerSavingPaused = true
                    if updateMenuBar {
                        let cpu = await self.engine.sampleCPUUsageOnly()
                        self.onMenuBarCPUUpdate?(cpu)
                        let interval = max(1.5, intervalProvider())
                        try? await Task.sleep(for: .seconds(interval))
                    } else {
                        try? await Task.sleep(for: .seconds(2.0))
                    }
                }
            }
        }
    }

    public func setSystemAsleep(_ asleep: Bool) {
        isSystemAsleep = asleep
        if asleep {
            cancelTransition()
        } else {
            refreshNowIfNeeded()
        }
    }

    /// 背面から復帰した瞬間に待ち時間なしで最新フレームを反映する
    public func refreshNowIfNeeded() {
        guard !isSystemAsleep else { return }
        guard shouldRenderHUDProvider?() ?? true else { return }
        isPowerSavingPaused = false
        Task { [weak self] in
            guard let self else { return }
            let next = await self.engine.collectSnapshot()
            self.onMenuBarCPUUpdate?(next.cpu.totalUsage)
            let interval = max(0.5, self.intervalProvider?() ?? 1.0)
            self.applySnapshot(next, interval: interval)
        }
    }

    public func stop() {
        cancelTransition()
        loopTask?.cancel()
        loopTask = nil
    }

    private func cancelTransition() {
        transitionTask?.cancel()
        transitionTask = nil
    }

    /// 2層更新（ドリフトゼロ実時間ベース省エネ連続補間）:
    /// - 離散データ（テキスト/テーブル/ログ）は1サンプル1回のみ更新
    /// - 連続データ（全ゲージ・バー・64ブロック・波形水平スクロール・レーダー）は単調増加クロックで途切れなく接続
    private func applySnapshot(_ target: TelemetrySnapshot, interval: Double) {
        cancelTransition()

        // 1. 離散レイヤーは1サンプルにつき1回だけ更新
        discreteSnapshot = target

        let targetSmooth = SmoothTelemetryState(snapshot: target)
        let smoothEnabled = smoothTransitionProvider?() ?? true
        let prevCommitted = lastCommittedSmooth
        lastCommittedSmooth = targetSmooth

        guard smoothEnabled, !prevCommitted.cpuHistory.isEmpty else {
            smoothState = targetSmooth
            return
        }

        // 前回補間が途中で終わった場合でも、ゲージの始点は「画面に今表示されている値」から引き継いでジャンプを防ぐ
        // ただし波形配列だけは前回確定配列（prevCommitted）を基準にして 61点スライドウィンドウの接続精度を 100% 保つ
        let currentDisplayed = smoothState
        let fromState = SmoothTelemetryState(
            snapshot: TelemetrySnapshot(
                timestamp: currentDisplayed.timestamp,
                cpu: CPUMetrics(
                    totalUsage: currentDisplayed.cpuTotal,
                    userUsage: currentDisplayed.cpuUser,
                    systemUsage: currentDisplayed.cpuSystem,
                    idleUsage: currentDisplayed.cpuIdle,
                    coreUsages: currentDisplayed.coreUsages
                ),
                memory: MemoryMetrics(
                    usedBytes: currentDisplayed.memoryUsedBytes,
                    totalBytes: currentDisplayed.memoryTotalBytes,
                    activeBytes: currentDisplayed.memoryActiveBytes,
                    wiredBytes: currentDisplayed.memoryWiredBytes,
                    compressedBytes: currentDisplayed.memoryCompressedBytes,
                    swapUsedBytes: currentDisplayed.memorySwapUsedBytes,
                    swapTotalBytes: currentDisplayed.memorySwapTotalBytes
                ),
                gpu: GPUMetrics(
                    usagePercent: currentDisplayed.gpuUsagePercent,
                    available: currentDisplayed.gpuAvailable,
                    rendererPercent: currentDisplayed.gpuRendererPercent,
                    tilerPercent: currentDisplayed.gpuTilerPercent,
                    inUseMemoryBytes: currentDisplayed.gpuInUseMemoryBytes,
                    allocatedMemoryBytes: currentDisplayed.gpuAllocatedMemoryBytes
                ),
                network: NetworkMetrics(
                    downloadBytesPerSec: currentDisplayed.netDownBytesPerSec,
                    uploadBytesPerSec: currentDisplayed.netUpBytesPerSec
                ),
                disk: DiskMetrics(
                    usedBytes: target.disk.usedBytes,
                    totalBytes: target.disk.totalBytes,
                    readBytesPerSec: currentDisplayed.diskReadBytesPerSec,
                    writeBytesPerSec: currentDisplayed.diskWriteBytesPerSec,
                    readIOPS: currentDisplayed.diskReadIOPS,
                    writeIOPS: currentDisplayed.diskWriteIOPS
                ),
                battery: BatteryMetrics(
                    levelPercent: currentDisplayed.batteryLevelPercent,
                    isCharging: target.battery.isCharging,
                    isPresent: currentDisplayed.batteryPresent,
                    powerSource: target.battery.powerSource,
                    powerWatts: currentDisplayed.batteryPowerWatts
                ),
                system: SystemStatusMetrics(
                    loadAvg1m: currentDisplayed.loadAvg1m,
                    loadAvg5m: currentDisplayed.loadAvg5m,
                    loadAvg15m: currentDisplayed.loadAvg15m
                ),
                cpuHistory: prevCommitted.cpuHistory,
                gpuHistory: prevCommitted.gpuHistory,
                memoryHistory: prevCommitted.memoryHistory,
                memoryActivityHistory: prevCommitted.memoryActivityHistory,
                netDownHistory: prevCommitted.netDownHistory,
                netUpHistory: prevCommitted.netUpHistory,
                diskIOHistory: prevCommitted.diskIOHistory
            )
        )

        // 実時間クロック基準で次サンプル到着とちょうど重なるように一定FPS（12〜16fps）で途切れなく駆動
        let duration = max(0.25, interval)
        let targetFPS: Double = {
            if interval <= 0.6 { return 16.0 }
            if interval <= 1.2 { return 15.0 }
            if interval <= 2.5 { return 14.0 }
            return 12.0
        }()
        let frameInterval = 1.0 / targetFPS
        let startTime = ProcessInfo.processInfo.systemUptime

        transitionTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                if self.isSystemAsleep || !(self.shouldRenderHUDProvider?() ?? true) {
                    return
                }
                let elapsed = ProcessInfo.processInfo.systemUptime - startTime
                let linear = min(1.0, max(0.0, elapsed / duration))
                let sine = 0.5 - 0.5 * cos(linear * .pi)
                let gaugeProgress = linear * 0.75 + sine * 0.25

                self.smoothState = fromState.interpolated(
                    to: targetSmooth,
                    progress: gaugeProgress,
                    scrollProgress: linear
                )

                if linear >= 1.0 {
                    return
                }
                try? await Task.sleep(for: .seconds(frameInterval))
            }
        }
    }
}
