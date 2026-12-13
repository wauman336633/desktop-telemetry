import SwiftUI
import TelemetryCore

/// SF・HUD テーマ共通パレットとヘルパー（2層レンダリング分離のサブビュー群で共有）
private struct HUDStyleContext {
    let accent: HUDAccent
    let metrics: HUDLayoutMetrics
    let canvasSize: CGSize
    let refreshInterval: Double

    var primary: Color { accent.primaryColor }
    var secondary: Color { accent.secondaryColor }
    let efficiency = Color(red: 0.20, green: 0.92, blue: 0.72)
    let amber = Color(red: 1.00, green: 0.72, blue: 0.16)
    let indigo = Color(red: 0.56, green: 0.58, blue: 1.00)
    let crimson = Color(red: 1.00, green: 0.30, blue: 0.42)

    var waveformTimeSpanLabel: String {
        let totalSec = Int(round(60.0 * max(0.5, refreshInterval)))
        if totalSec >= 60 && totalSec % 60 == 0 {
            return "-\(totalSec / 60)M ── NOW"
        }
        return "-\(totalSec)S ── NOW"
    }

    var syncRateBadge: String {
        refreshInterval < 1 ? "\(Int(refreshInterval * 1000))MS" : "\(Int(refreshInterval))S"
    }

    func alertColor(for level: TelemetryAlertLevel) -> Color {
        switch level {
        case .nominal: return secondary
        case .elevated: return amber
        case .critical: return crimson
        }
    }

    func phaseAngle(for timestamp: Date) -> Double {
        (timestamp.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 36.0)) * 10.0
    }
}

/// 親ビューは store.smoothState / store.discreteSnapshot を直接購読しない。
/// 各パネルのテキスト・統計・レイアウトは discreteSnapshot のみ（1サンプル1回）、
/// 純粋なベクターCanvasリーフのみが smoothState を購読（遷移中のみ ~22-24fps、完了後は 0fps 静止）する完全2層分離設計。
struct SFHudThemeView: View {
    let store: TelemetryStore
    let accent: HUDAccent
    let canvasSize: CGSize
    let autoScale: Bool
    let manualScale: Double
    let enableScanSweep: Bool
    let refreshInterval: Double

    private var style: HUDStyleContext {
        HUDStyleContext(
            accent: accent,
            metrics: HUDLayoutMetrics(canvasSize: canvasSize, autoScale: autoScale, manualScale: manualScale),
            canvasSize: canvasSize,
            refreshInterval: refreshInterval
        )
    }

    var body: some View {
        let s = style
        let m = s.metrics

        ZStack {
            if enableScanSweep {
                ScanSweepLayerView(store: store, style: s)
            }

            HStack(spacing: max(6, m.pt(8))) {
                SmoothSideRulerView(store: store, style: s, isLeft: true)

                VStack(spacing: m.outerSpacing) {
                    TopCommandBarView(store: store, style: s)

                    mainGrid(style: s)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    BottomTelemetryBarView(store: store, style: s)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                SmoothSideRulerView(store: store, style: s, isLeft: false)
            }
            .padding(.horizontal, max(10, m.pt(12)))
            .padding(.vertical, max(8, m.pt(10)))
        }
        .foregroundStyle(Color(red: 0.88, green: 0.96, blue: 1.0))
    }

    // MARK: - Responsive Main Grid

    @ViewBuilder
    private func mainGrid(style s: HUDStyleContext) -> some View {
        let m = s.metrics
        switch m.mode {
        case .ultrawide:
            HStack(alignment: .top, spacing: m.outerSpacing) {
                VStack(spacing: m.outerSpacing) {
                    CPUSubsystemPanelView(store: store, style: s).frame(maxHeight: .infinity)
                    NetworkSubsystemPanelView(store: store, style: s).frame(maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                VStack(spacing: m.outerSpacing) {
                    MemorySubsystemPanelView(store: store, style: s).frame(maxHeight: .infinity)
                    GPUPowerStoragePanelView(store: store, style: s).frame(maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                VStack(spacing: m.outerSpacing) {
                    RadarStandalonePanelView(store: store, style: s).frame(maxHeight: .infinity)
                    ConsoleStandalonePanelView(store: store, style: s).frame(maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                ProcessWatchdogPanelView(store: store, style: s, showSummaryHeader: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

        case .portrait:
            VStack(spacing: m.outerSpacing) {
                HStack(alignment: .top, spacing: m.outerSpacing) {
                    CPUSubsystemPanelView(store: store, style: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                    MemorySubsystemPanelView(store: store, style: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxHeight: .infinity)

                HStack(alignment: .top, spacing: m.outerSpacing) {
                    GPUPowerStoragePanelView(store: store, style: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                    NetworkSubsystemPanelView(store: store, style: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxHeight: .infinity)

                HStack(alignment: .top, spacing: m.outerSpacing) {
                    VStack(spacing: m.outerSpacing) {
                        RadarStandalonePanelView(store: store, style: s).frame(maxHeight: .infinity)
                        ConsoleStandalonePanelView(store: store, style: s).frame(maxHeight: .infinity)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    ProcessWatchdogPanelView(store: store, style: s, showSummaryHeader: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxHeight: .infinity)
            }

        case .large:
            // 2段×3列の完全整列グリッド（上段・下段の境界線を全3カラムで一直線に揃える）
            VStack(spacing: m.outerSpacing) {
                HStack(alignment: .top, spacing: m.outerSpacing) {
                    CPUSubsystemPanelView(store: store, style: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                    MemorySubsystemPanelView(store: store, style: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                    GPUPowerStoragePanelView(store: store, style: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack(alignment: .top, spacing: m.outerSpacing) {
                    NetworkSubsystemPanelView(store: store, style: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                    RadarConsoleSplitContainerView(store: store, style: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                    ProcessWatchdogPanelView(store: store, style: s, showSummaryHeader: false).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

        case .standard:
            // 2段×3列の完全整列グリッド（SEC-02と他パネルの面積・境界線を完全均一化）
            VStack(spacing: m.outerSpacing) {
                HStack(alignment: .top, spacing: m.outerSpacing) {
                    CPUSubsystemPanelView(store: store, style: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                    MemorySubsystemPanelView(store: store, style: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                    GPUPowerStoragePanelView(store: store, style: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack(alignment: .top, spacing: m.outerSpacing) {
                    NetworkSubsystemPanelView(store: store, style: s).frame(maxWidth: .infinity, maxHeight: .infinity)
                    RadarConsoleCombinedPanelView(store: store, style: s, compact: true).frame(maxWidth: .infinity, maxHeight: .infinity)
                    ProcessWatchdogPanelView(store: store, style: s, showSummaryHeader: false).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

// MARK: - Pure Canvas Smooth Leaf Views (smoothState のみ購読・Text/Layout再計算ゼロ)

private struct ScanSweepLayerView: View {
    let store: TelemetryStore
    let style: HUDStyleContext

    var body: some View {
        let ts = store.smoothState.timestamp
        let progress = ts.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 20.0) / 20.0
        let isCrit = store.discreteSnapshot.alertLevel == .critical
        TacticalScanSweepOverlay(
            color: isCrit ? style.crimson : style.primary,
            progress: progress
        )
    }
}

private struct SmoothSideRulerView: View {
    let store: TelemetryStore
    let style: HUDStyleContext
    let isLeft: Bool

    var body: some View {
        let smooth = store.smoothState
        if isLeft {
            VerticalTacticalRuler(
                valuePercent: smooth.cpuTotal,
                accentColor: smooth.cpuTotal >= 85 ? style.crimson : style.primary,
                isLeft: true,
                label: "CPU"
            )
        } else {
            VerticalTacticalRuler(
                valuePercent: smooth.memoryUsagePercent,
                accentColor: smooth.memoryUsagePercent >= 88 ? style.crimson : style.secondary,
                isLeft: false,
                label: "MEM"
            )
        }
    }
}

private enum SmoothRingMetric {
    case cpu
    case memory
    case gpu
    case battery
    case disk
}

private struct SmoothRingArcLeaf: View {
    let store: TelemetryStore
    let style: HUDStyleContext
    let metric: SmoothRingMetric
    let accentColor: Color
    let phaseMultiplier: Double
    let size: CGFloat

    var body: some View {
        let s = store.smoothState
        let percent: Double = {
            switch metric {
            case .cpu: return s.cpuTotal
            case .memory: return s.memoryUsagePercent
            case .gpu: return s.gpuAvailable ? s.gpuUsagePercent : 0
            case .battery: return s.batteryLevelPercent
            case .disk: return s.diskUsagePercent
            }
        }()
        TacticalRingArcCanvas(
            percent: percent,
            accentColor: accentColor,
            phaseAngle: style.phaseAngle(for: s.timestamp) * phaseMultiplier,
            size: size
        )
    }
}

private enum SmoothWaveMetric {
    case cpu
    case memory
    case gpuAndDiskIO
    case networkDual
}

private struct SmoothOscilloscopeCanvasLeaf: View {
    let store: TelemetryStore
    let metric: SmoothWaveMetric
    let primaryColor: Color
    let secondaryColor: Color
    let gridColor: Color

    var body: some View {
        let s = store.smoothState
        switch metric {
        case .cpu:
            OscilloscopeWaveformCanvas(primary: s.cpuHistory, secondary: nil, primaryColor: primaryColor, secondaryColor: secondaryColor, gridColor: gridColor, scrollProgress: s.waveScrollProgress, isSlidingWindow: s.isWaveSlidingWindow)
        case .memory:
            OscilloscopeWaveformCanvas(primary: s.memoryHistory, secondary: s.memoryActivityHistory, primaryColor: primaryColor, secondaryColor: secondaryColor, gridColor: gridColor, scrollProgress: s.waveScrollProgress, isSlidingWindow: s.isWaveSlidingWindow)
        case .gpuAndDiskIO:
            OscilloscopeWaveformCanvas(primary: s.gpuHistory, secondary: s.diskIOHistory, primaryColor: primaryColor, secondaryColor: secondaryColor, gridColor: gridColor, scrollProgress: s.waveScrollProgress, isSlidingWindow: s.isWaveSlidingWindow)
        case .networkDual:
            OscilloscopeWaveformCanvas(primary: s.netDownHistory, secondary: s.netUpHistory, primaryColor: primaryColor, secondaryColor: secondaryColor, gridColor: gridColor, scrollProgress: s.waveScrollProgress, isSlidingWindow: s.isWaveSlidingWindow)
        }
    }
}

private enum SmoothDetailMetric {
    case cpuUser
    case cpuSystem
    case cpuIdle
    case load1m(Double)
    case load5m(Double)
    case load15m(Double)
    case memActive
    case memWired
    case memCompressed
    case memFree
    case memSwap
    case gpuRenderer
    case gpuTiler
    case gpuVRAM
}

private struct SmoothDetailBarLeaf: View {
    let store: TelemetryStore
    let metric: SmoothDetailMetric
    let segments: Int
    let activeColor: Color
    let warnColor: Color
    let barHeight: CGFloat

    var body: some View {
        let s = store.smoothState
        let totalMem = max(0.1, s.memoryTotalGB)
        let percent: Double = {
            switch metric {
            case .cpuUser: return s.cpuUser
            case .cpuSystem: return s.cpuSystem
            case .cpuIdle: return s.cpuIdle
            case .load1m(let c): return (s.loadAvg1m / max(1, c)) * 100.0
            case .load5m(let c): return (s.loadAvg5m / max(1, c)) * 100.0
            case .load15m(let c): return (s.loadAvg15m / max(1, c)) * 100.0
            case .memActive: return (s.memoryActiveGB / totalMem) * 100.0
            case .memWired: return (s.memoryWiredGB / totalMem) * 100.0
            case .memCompressed: return (s.memoryCompressedGB / totalMem) * 100.0
            case .memFree: return (s.memoryFreeGB / totalMem) * 100.0
            case .memSwap:
                let swapCap = max(4.0, s.memorySwapTotalBytes > 0 ? Double(s.memorySwapTotalBytes) / 1_073_741_824.0 : 8.0)
                return (s.memorySwapUsedGB / swapCap) * 100.0
            case .gpuRenderer: return s.gpuRendererPercent ?? (s.gpuAvailable ? s.gpuUsagePercent : 0)
            case .gpuTiler: return s.gpuTilerPercent ?? 0
            case .gpuVRAM: return s.gpuVRAMUsagePercent
            }
        }()

        SegmentedHorizontalBar(
            percent: percent,
            segments: segments,
            activeColor: activeColor,
            warnColor: warnColor,
            barHeight: barHeight
        )
    }
}

private struct SmoothCPUSplitLeaf: View {
    let store: TelemetryStore
    let style: HUDStyleContext
    let height: CGFloat

    var body: some View {
        let s = store.smoothState
        CPUSplitGaugeBar(
            userPercent: s.cpuUser,
            systemPercent: s.cpuSystem,
            userColor: style.primary,
            systemColor: style.amber,
            idleColor: style.primary.opacity(0.14),
            height: height
        )
    }
}

private struct SmoothMemorySplitLeaf: View {
    let store: TelemetryStore
    let style: HUDStyleContext
    let height: CGFloat

    var body: some View {
        let s = store.smoothState
        let totalMem = max(0.1, s.memoryTotalGB)
        MemorySplitGaugeBar(
            activeRatio: s.memoryActiveGB / totalMem,
            wiredRatio: s.memoryWiredGB / totalMem,
            compressedRatio: s.memoryCompressedGB / totalMem,
            activeColor: style.secondary,
            wiredColor: style.amber,
            compressedColor: style.indigo,
            freeColor: style.secondary.opacity(0.14),
            height: height
        )
    }
}

private struct SmoothMemoryBlocksLeaf: View {
    let store: TelemetryStore
    let style: HUDStyleContext
    let cellHeight: CGFloat

    var body: some View {
        let s = store.smoothState
        let totalMem = max(0.1, s.memoryTotalGB)
        MemoryBlockMatrixView(
            activeRatio: s.memoryActiveGB / totalMem,
            wiredRatio: s.memoryWiredGB / totalMem,
            compressedRatio: s.memoryCompressedGB / totalMem,
            activeColor: style.secondary,
            wiredColor: style.amber,
            compressedColor: style.indigo,
            cellHeight: cellHeight
        )
    }
}

private struct SmoothCoreRowCanvasLeaf: View {
    let store: TelemetryStore
    let startIndex: Int
    let endIndex: Int
    let colsPerRow: Int
    let segments: Int
    let segH: CGFloat
    let segGap: CGFloat
    let colGap: CGFloat
    let hasPETopology: Bool
    let efficiencyCoreCount: Int
    let style: HUDStyleContext

    var body: some View {
        let cores = store.smoothState.coreUsages
        let safeCores = cores.isEmpty ? Array(repeating: 0.0, count: max(1, endIndex)) : cores
        let lo = min(startIndex, safeCores.count)
        let hi = min(endIndex, safeCores.count)
        let slice = lo < hi ? Array(safeCores[lo..<hi]) : []

        CoreMatrixLEDStripCanvas(
            sliceUsages: slice,
            startIndex: startIndex,
            colsPerRow: colsPerRow,
            segments: segments,
            segH: segH,
            segGap: segGap,
            colGap: colGap,
            hasPETopology: hasPETopology,
            efficiencyCoreCount: efficiencyCoreCount,
            accentColor: style.primary,
            efficiencyColor: style.efficiency,
            warnColor: style.amber,
            critColor: style.crimson
        )
    }
}

private struct SmoothMicroSpectrumLeaf: View {
    let store: TelemetryStore
    let style: HUDStyleContext
    let height: CGFloat

    var body: some View {
        let s = store.smoothState
        var bands: [Double] = []
        bands.reserveCapacity(18)

        let cores = s.coreUsages
        if cores.isEmpty {
            bands.append(contentsOf: Array(repeating: s.cpuTotal, count: 8))
        } else {
            for i in 0..<8 {
                let idx = Int(Double(i) / 8.0 * Double(cores.count))
                bands.append(cores[min(cores.count - 1, idx)])
            }
        }
        bands.append(s.cpuUser)
        bands.append(s.cpuSystem)
        bands.append(s.memoryUsagePercent)
        bands.append(s.gpuAvailable ? s.gpuUsagePercent : 0)
        bands.append(s.gpuRendererPercent ?? (s.gpuAvailable ? s.gpuUsagePercent : 0))
        bands.append(s.gpuTilerPercent ?? 0)
        bands.append(s.netDownHistory.last ?? 0)
        bands.append(s.netUpHistory.last ?? 0)
        bands.append(s.diskIOHistory.last ?? 0)
        bands.append(s.thermalNormalizedPercent)

        return MicroSpectrumBarView(
            values: bands,
            primaryColor: style.primary,
            secondaryColor: style.efficiency,
            warnColor: style.amber,
            height: height
        )
    }
}

private struct SmoothRadarCanvasLeaf: View {
    let store: TelemetryStore
    let style: HUDStyleContext
    let alertLevel: TelemetryAlertLevel
    let scaleMultiplier: CGFloat

    var body: some View {
        let s = store.smoothState
        let axes = [
            TacticalRadarAxis(id: "cpu", label: "CPU", value: s.cpuTotal, color: style.primary),
            TacticalRadarAxis(id: "mem", label: "MEM", value: s.memoryUsagePercent, color: style.secondary),
            TacticalRadarAxis(id: "gpu", label: "GPU", value: s.gpuAvailable ? s.gpuUsagePercent : 0, color: style.indigo),
            TacticalRadarAxis(id: "net", label: "NET", value: max(s.netDownHistory.last ?? 0, s.netUpHistory.last ?? 0), color: style.primary),
            TacticalRadarAxis(id: "io", label: "I/O", value: max(s.diskIOHistory.last ?? 0, s.diskUsagePercent * 0.35), color: style.amber),
            TacticalRadarAxis(id: "thm", label: "THM", value: s.thermalNormalizedPercent, color: alertLevel == .critical ? style.crimson : style.secondary)
        ]

        TacticalRadarCanvas(
            axes: axes,
            primaryColor: alertLevel == .critical ? style.crimson : style.primary,
            secondaryColor: style.secondary,
            phaseAngle: style.phaseAngle(for: s.timestamp) * 1.4,
            scale: style.metrics.scale * scaleMultiplier
        )
    }
}

// MARK: - Top Command Bar (discreteSnapshot のみ購読: 1サンプル1回)

private struct TopCommandBarView: View {
    let store: TelemetryStore
    let style: HUDStyleContext

    var body: some View {
        let snap = store.discreteSnapshot
        let m = style.metrics
        let alertColor = style.alertColor(for: snap.alertLevel)
        let barAccent = snap.alertLevel == .critical ? style.crimson : (snap.alertLevel == .elevated ? style.amber : style.primary)
        let chipText = "\(snap.system.chipName.uppercased()) [\(snap.cpu.coreTopologyLabel)]"

        HStack(spacing: m.pt(8)) {
            HStack(spacing: m.pt(6)) {
                Circle()
                    .fill(alertColor)
                    .frame(width: m.pt(7.5), height: m.pt(7.5))
                Text("TACTICAL.HUD")
                    .font(m.font(12.0, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(style.primary)
                    .lineLimit(1)
            }

            HUDTagPill(text: chipText, color: style.efficiency, metrics: m)
            HUDTagPill(text: "SYS:\(snap.alertLevel.rawValue)", color: alertColor, metrics: m)
            HUDTagPill(text: snap.system.osVersion.uppercased(), color: style.primary, metrics: m)
            HUDTagPill(text: "UP \(snap.system.formattedUptime)", color: style.secondary, metrics: m)

            if style.canvasSize.width >= 1220 {
                HUDTagPill(
                    text: "PRC:\(snap.system.totalProcessCount) THR:\(snap.system.totalThreadCount)",
                    color: style.indigo,
                    metrics: m
                )
            }

            if style.canvasSize.width >= 1460 {
                HUDTagPill(
                    text: String(format: "LOAD %.2f/%.2f/%.2f", snap.system.loadAvg1m, snap.system.loadAvg5m, snap.system.loadAvg15m),
                    color: style.primary,
                    metrics: m
                )
            }

            HUDTagPill(
                text: "THRM:\(snap.system.thermalState)",
                color: snap.system.isThermalElevated ? style.crimson : style.secondary,
                metrics: m
            )

            Spacer(minLength: 4)

            if m.isWideDetail {
                HUDTagPill(
                    text: String(format: "%@ · %.2fX", m.mode.rawValue, m.scale),
                    color: style.primary.opacity(0.82),
                    metrics: m
                )
            }

            LiveHUDClockView(
                primaryColor: style.primary,
                dateFont: m.font(10.0),
                clockFont: m.font(20, weight: .bold),
                spacing: m.pt(8),
                isPaused: store.isPowerSavingPaused
            )
        }
        .padding(.horizontal, m.pt(12))
        .padding(.vertical, m.pt(6))
        .background(
            ChamferedPanelChrome(
                fillColor: barAccent.opacity(snap.alertLevel == .nominal ? 0.06 : 0.11),
                borderColor: barAccent.opacity(0.36),
                bracketColor: barAccent,
                cut: m.pt(8),
                arm: m.pt(11),
                borderWidth: 1.0
            )
            .equatable()
        )
    }
}

// MARK: - SEC-01: CPU Subsystem (テキスト/構造=離散, リング/波形/コアLED=滑らかリーフ)

private struct CPUSubsystemPanelView: View {
    let store: TelemetryStore
    let style: HUDStyleContext

    var body: some View {
        let snap = store.discreteSnapshot
        let m = style.metrics
        let isWarn = snap.cpu.totalUsage >= 85
        let coreCount = Double(max(1, snap.cpu.coreUsages.count))
        let badge = "\(snap.system.chipName.uppercased()) // \(snap.cpu.coreTopologyLabel)"
        let perfCores = snap.cpu.performanceCoreCount
        let effCores = snap.cpu.efficiencyCoreCount

        HUDTacticalPanel(
            code: "SEC-01",
            title: "CPU.SUBSYSTEM",
            rightBadge: badge,
            style: style,
            isAlert: isWarn
        ) {
            HStack(spacing: m.pt(12)) {
                HUDRingGaugeContainer(
                    displayPercent: snap.cpu.totalUsage,
                    title: "CPU.LOAD",
                    subtitle: String(format: "U%.0f S%.0f", snap.cpu.userUsage, snap.cpu.systemUsage),
                    accentColor: isWarn ? style.crimson : style.primary,
                    size: m.ringSizePrimary
                ) {
                    SmoothRingArcLeaf(
                        store: store,
                        style: style,
                        metric: .cpu,
                        accentColor: isWarn ? style.crimson : style.primary,
                        phaseMultiplier: 1.0,
                        size: m.ringSizePrimary
                    )
                }

                VStack(alignment: .leading, spacing: m.pt(4.5)) {
                    HUDSmoothDetailGaugeRow(store: store, label: "USER", metric: .cpuUser, valueText: String(format: "%4.1f%%", snap.cpu.userUsage), color: style.primary, style: style)
                    HUDSmoothDetailGaugeRow(store: store, label: "SYS", metric: .cpuSystem, valueText: String(format: "%4.1f%%", snap.cpu.systemUsage), color: style.amber, style: style)
                    HUDSmoothDetailGaugeRow(store: store, label: "IDLE", metric: .cpuIdle, valueText: String(format: "%4.1f%%", snap.cpu.idleUsage), color: .white.opacity(0.66), warnColor: .white.opacity(0.66), style: style)

                    SmoothCPUSplitLeaf(store: store, style: style, height: max(5.5, m.pt(6)))
                        .padding(.vertical, 1)

                    HUDSmoothDetailGaugeRow(store: store, label: "L1M", metric: .load1m(coreCount), valueText: String(format: "%4.2f", snap.system.loadAvg1m), color: style.secondary, style: style)
                    HUDSmoothDetailGaugeRow(store: store, label: "L5M", metric: .load5m(coreCount), valueText: String(format: "%4.2f", snap.system.loadAvg5m), color: style.secondary.opacity(0.85), style: style)
                    HUDSmoothDetailGaugeRow(store: store, label: "L15M", metric: .load15m(coreCount), valueText: String(format: "%4.2f", snap.system.loadAvg15m), color: style.indigo, style: style)
                }
                .frame(maxWidth: .infinity)
            }

            HUDSectionSubLabel(text: "CPU WAVEFORM // 60-SAMPLE BUFFER", style: style)
            HUDOscilloscopeContainer(
                statsSource: snap.cpuHistory,
                primaryColor: isWarn ? style.crimson : style.primary,
                unitSuffix: "%",
                timeSpanLabel: style.waveformTimeSpanLabel,
                scale: m.scale
            ) {
                SmoothOscilloscopeCanvasLeaf(
                    store: store,
                    metric: .cpu,
                    primaryColor: isWarn ? style.crimson : style.primary,
                    secondaryColor: style.amber,
                    gridColor: style.primary.opacity(0.14)
                )
            }
            .frame(minHeight: m.pt(54), maxHeight: .infinity)

            HUDSectionSubLabel(
                text: perfCores > 0 && effCores > 0
                    ? "CORE LED MATRIX [E:\(effCores) TEAL · P:\(perfCores) PRI]"
                    : "CORE LED MATRIX [C00..C\(String(format: "%02d", max(0, snap.cpu.coreUsages.count - 1)))]",
                style: style
            )
            coreMatrixSection(snap: snap, style: style)
        }
    }

    @ViewBuilder
    private func coreMatrixSection(snap: TelemetrySnapshot, style: HUDStyleContext) -> some View {
        let m = style.metrics
        let cores = snap.cpu.coreUsages.isEmpty ? Array(repeating: 0.0, count: 8) : snap.cpu.coreUsages
        let isTwoRow = cores.count > 14
        let segments = isTwoRow ? 7 : 10
        let segH = isTwoRow ? max(2.6, 3.0 * m.scale) : max(3.2, 3.8 * m.scale)
        let segGap = max(1.1, 1.4 * m.scale)
        let colGap = max(2.2, 2.8 * m.scale)
        let effCores = snap.cpu.efficiencyCoreCount
        let perfCores = snap.cpu.performanceCoreCount
        let hasPE = perfCores > 0 && effCores > 0 && (perfCores + effCores == cores.count)
        let rowCount = isTwoRow ? 2 : 1
        let colsPerRow = isTwoRow ? Int(ceil(Double(cores.count) / 2.0)) : max(1, cores.count)

        VStack(spacing: isTwoRow ? max(4.0, 5.0 * m.scale) : 0) {
            ForEach(0..<rowCount, id: \.self) { row in
                let startIdx = row * colsPerRow
                let endIdx = min(cores.count, startIdx + colsPerRow)
                let sliceDiscrete = Array(cores[startIdx..<endIdx])

                VStack(spacing: 2) {
                    HStack(spacing: colGap) {
                        ForEach(0..<sliceDiscrete.count, id: \.self) { offset in
                            let idx = startIdx + offset
                            let val = min(100, max(0, sliceDiscrete[offset]))
                            let isEff = hasPE && idx < effCores
                            let col = isEff ? style.efficiency : style.primary
                            Text(String(format: "%02.0f", val))
                                .font(.system(size: max(6.5, (isTwoRow ? 6.8 : 7.6) * m.scale), weight: .medium, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(val >= 75 ? style.crimson : col.opacity(0.86))
                                .frame(maxWidth: .infinity)
                        }
                    }

                    SmoothCoreRowCanvasLeaf(
                        store: store,
                        startIndex: startIdx,
                        endIndex: endIdx,
                        colsPerRow: colsPerRow,
                        segments: segments,
                        segH: segH,
                        segGap: segGap,
                        colGap: colGap,
                        hasPETopology: hasPE,
                        efficiencyCoreCount: effCores,
                        style: style
                    )

                    HStack(spacing: colGap) {
                        ForEach(0..<sliceDiscrete.count, id: \.self) { offset in
                            let idx = startIdx + offset
                            let isEff = hasPE && idx < effCores
                            let col = isEff ? style.efficiency : style.primary
                            let label = hasPE
                                ? (isEff ? "E\(idx)" : "P\(idx - effCores)")
                                : String(format: "%02d", idx)
                            Text(label)
                                .font(.system(size: max(6.5, (isTwoRow ? 6.6 : 7.4) * m.scale), weight: .semibold, design: .monospaced))
                                .foregroundStyle(col.opacity(0.74))
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - SEC-02: Memory Matrix

private struct MemorySubsystemPanelView: View {
    let store: TelemetryStore
    let style: HUDStyleContext

    var body: some View {
        let snap = store.discreteSnapshot
        let m = style.metrics
        let isWarn = snap.memory.usagePercent >= 88
        let badge = String(format: "%.1f / %.0f GB", snap.memory.usedGB, snap.memory.totalGB)

        HUDTacticalPanel(
            code: "SEC-02",
            title: "MEM.ALLOC_MATRIX",
            rightBadge: badge,
            style: style,
            isAlert: isWarn
        ) {
            HStack(spacing: m.pt(12)) {
                HUDRingGaugeContainer(
                    displayPercent: snap.memory.usagePercent,
                    title: "MEM.USED",
                    subtitle: String(format: "%.1fG", snap.memory.usedGB),
                    accentColor: isWarn ? style.crimson : style.secondary,
                    size: m.ringSizePrimary
                ) {
                    SmoothRingArcLeaf(
                        store: store,
                        style: style,
                        metric: .memory,
                        accentColor: isWarn ? style.crimson : style.secondary,
                        phaseMultiplier: -0.8,
                        size: m.ringSizePrimary
                    )
                }

                VStack(alignment: .leading, spacing: m.pt(4.5)) {
                    HUDSmoothDetailGaugeRow(store: store, label: "ACT", metric: .memActive, valueText: String(format: "%4.1fG", snap.memory.activeGB), color: style.secondary, style: style)
                    HUDSmoothDetailGaugeRow(store: store, label: "WIR", metric: .memWired, valueText: String(format: "%4.1fG", snap.memory.wiredGB), color: style.amber, style: style)
                    HUDSmoothDetailGaugeRow(store: store, label: "CMP", metric: .memCompressed, valueText: String(format: "%4.1fG", snap.memory.compressedGB), color: style.indigo, style: style)
                    HUDSmoothDetailGaugeRow(store: store, label: "FREE", metric: .memFree, valueText: String(format: "%4.1fG", snap.memory.freeGB), color: .white.opacity(0.68), warnColor: .white.opacity(0.68), style: style)

                    SmoothMemorySplitLeaf(store: store, style: style, height: max(5.5, m.pt(6)))
                        .padding(.vertical, 1)

                    HUDSmoothDetailGaugeRow(
                        store: store,
                        label: "SWAP",
                        metric: .memSwap,
                        valueText: String(format: "%4.2fG", snap.memory.swapUsedGB),
                        color: snap.memory.swapUsedGB > 1 ? style.crimson : .white.opacity(0.68),
                        style: style
                    )
                }
                .frame(maxWidth: .infinity)
            }

            HUDSectionSubLabel(text: "64-BLOCK MAP [ACT / WIR / CMP / FREE]", style: style)
            SmoothMemoryBlocksLeaf(store: store, style: style, cellHeight: max(6.5, m.pt(7.5)))

            HStack(spacing: m.pt(8)) {
                Text("VM FLTS:\(MemoryMetrics.formatOpsRate(snap.memory.faultsPerSec))")
                    .foregroundStyle(style.indigo)
                Text("IN:\(MemoryMetrics.formatOpsRate(snap.memory.pageInsPerSec))")
                    .foregroundStyle(style.primary)
                Text("OUT:\(MemoryMetrics.formatOpsRate(snap.memory.pageOutsPerSec))")
                    .foregroundStyle(snap.memory.pageOutsPerSec > 0 ? style.crimson : style.secondary.opacity(0.72))
                Spacer()
            }
            .font(m.font(8.2, weight: .semibold))
            .monospacedDigit()
            .lineLimit(1)

            HUDSectionSubLabel(text: "MEM(SEC) // VM FAULTS ACTIVITY(IND)", style: style)
            HUDOscilloscopeContainer(
                statsSource: snap.memoryHistory,
                primaryColor: isWarn ? style.crimson : style.secondary,
                unitSuffix: "%",
                timeSpanLabel: style.waveformTimeSpanLabel,
                scale: m.scale
            ) {
                SmoothOscilloscopeCanvasLeaf(
                    store: store,
                    metric: .memory,
                    primaryColor: isWarn ? style.crimson : style.secondary,
                    secondaryColor: style.indigo,
                    gridColor: style.secondary.opacity(0.14)
                )
            }
            .frame(minHeight: m.pt(48), maxHeight: .infinity)
        }
    }
}

// MARK: - SEC-03: GPU / Power / Storage & Disk I/O (多機種フォールバック完備)

private struct GPUPowerStoragePanelView: View {
    let store: TelemetryStore
    let style: HUDStyleContext

    var body: some View {
        let snap = store.discreteSnapshot
        let m = style.metrics
        let diskWarn = snap.disk.usagePercent >= 90
        let rightBadge: String = {
            if snap.battery.isPresent {
                return "\(snap.battery.powerSource.uppercased()) // \(snap.battery.formattedPowerWatts)"
            }
            return "AC CHASSIS // NVME"
        }()

        HUDTacticalPanel(
            code: "SEC-03",
            title: "GPU.PWR.NVME_IO",
            rightBadge: rightBadge,
            style: style,
            isAlert: diskWarn
        ) {
            HStack(spacing: m.pt(10)) {
                HUDRingGaugeContainer(
                    displayPercent: snap.gpu.available ? snap.gpu.usagePercent : 0,
                    title: "GPU.CORE",
                    subtitle: snap.gpu.available ? GPUMetrics.formatMemory(snap.gpu.inUseMemoryBytes) : "N/A",
                    accentColor: style.indigo,
                    size: m.ringSizeSecondary
                ) {
                    SmoothRingArcLeaf(
                        store: store,
                        style: style,
                        metric: .gpu,
                        accentColor: style.indigo,
                        phaseMultiplier: 1.2,
                        size: m.ringSizeSecondary
                    )
                }

                // GPU 3軸サブメトリクス（RND / TIL / VRM + バッテリーorデスクトップ詳細）
                VStack(alignment: .leading, spacing: m.pt(3.5)) {
                    HUDSmoothDetailGaugeRow(
                        store: store,
                        label: "RND",
                        metric: .gpuRenderer,
                        valueText: snap.gpu.available ? String(format: "%3.0f%%", snap.gpu.rendererPercent ?? snap.gpu.usagePercent) : "N/A",
                        color: style.indigo,
                        style: style
                    )
                    HUDSmoothDetailGaugeRow(
                        store: store,
                        label: "TIL",
                        metric: .gpuTiler,
                        valueText: snap.gpu.tilerPercent != nil ? String(format: "%3.0f%%", snap.gpu.tilerPercent ?? 0) : "N/A",
                        color: style.primary,
                        style: style
                    )
                    HUDSmoothDetailGaugeRow(
                        store: store,
                        label: "VRM",
                        metric: .gpuVRAM,
                        valueText: snap.gpu.allocatedMemoryBytes > 0 ? GPUMetrics.formatMemory(snap.gpu.inUseMemoryBytes) : "N/A",
                        color: style.efficiency,
                        style: style
                    )

                    if snap.battery.isPresent {
                        let voltStr = snap.battery.voltageVolts.map { String(format: "%.1fV", $0) } ?? "--V"
                        let cycStr = snap.battery.cycleCount.map { "C\($0)" } ?? "C--"
                        let hlthStr = snap.battery.healthPercent.map { String(format: "H%.0f%%", $0) } ?? "H--"
                        Text("BAT \(voltStr) · \(cycStr) · \(hlthStr)")
                            .font(m.font(8.0, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(style.secondary.opacity(0.9))
                            .lineLimit(1)
                    } else {
                        Text("NVME R:\(NetworkMetrics.formatTotalBytes(snap.disk.totalReadBytes)) W:\(NetworkMetrics.formatTotalBytes(snap.disk.totalWriteBytes))")
                            .font(m.font(8.0, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(style.amber.opacity(0.9))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity)

                if snap.battery.isPresent {
                    let batColor = snap.battery.levelPercent < 20 ? style.crimson : style.secondary
                    HUDRingGaugeContainer(
                        displayPercent: snap.battery.levelPercent,
                        title: snap.battery.isCharging ? "BAT.CHG⚡" : "BAT.CELL",
                        subtitle: snap.battery.formattedPowerWatts,
                        accentColor: batColor,
                        size: m.ringSizeSecondary
                    ) {
                        SmoothRingArcLeaf(
                            store: store,
                            style: style,
                            metric: .battery,
                            accentColor: batColor,
                            phaseMultiplier: -0.5,
                            size: m.ringSizeSecondary
                        )
                    }
                } else {
                    let ssdColor = diskWarn ? style.crimson : style.amber
                    HUDRingGaugeContainer(
                        displayPercent: snap.disk.usagePercent,
                        title: "SSD.VOL",
                        subtitle: String(format: "%.0fG FREE", snap.disk.freeGB),
                        accentColor: ssdColor,
                        size: m.ringSizeSecondary
                    ) {
                        SmoothRingArcLeaf(
                            store: store,
                            style: style,
                            metric: .disk,
                            accentColor: ssdColor,
                            phaseMultiplier: -0.5,
                            size: m.ringSizeSecondary
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity)

            HUDSectionSubLabel(text: "GPU(IND) // NVME DISK I/O(AMB) SIGNAL", style: style)
            HUDOscilloscopeContainer(
                statsSource: snap.gpuHistory,
                primaryColor: style.indigo,
                unitSuffix: "%",
                timeSpanLabel: style.waveformTimeSpanLabel,
                scale: m.scale
            ) {
                SmoothOscilloscopeCanvasLeaf(
                    store: store,
                    metric: .gpuAndDiskIO,
                    primaryColor: style.indigo,
                    secondaryColor: style.amber,
                    gridColor: style.indigo.opacity(0.16)
                )
            }
            .frame(minHeight: m.pt(48), maxHeight: .infinity)

            VStack(alignment: .leading, spacing: m.pt(4)) {
                HStack(spacing: m.pt(8)) {
                    Text("I/O R:\(DiskMetrics.formatRate(snap.disk.readBytesPerSec))")
                        .foregroundStyle(style.primary)
                    Text("W:\(DiskMetrics.formatRate(snap.disk.writeBytesPerSec))")
                        .foregroundStyle(style.amber)
                    Spacer()
                    Text(String(format: "%.0f IOPS", snap.disk.totalIOPS))
                        .foregroundStyle(style.efficiency)
                }
                .font(m.font(8.6, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)

                HStack {
                    Text("SSD /")
                        .font(m.font(8.5, weight: .semibold))
                        .foregroundStyle(style.amber.opacity(0.9))
                    Spacer()
                    Text(String(format: "%.0f / %.0f GB (%.0fG FREE)", snap.disk.usedGB, snap.disk.totalGB, snap.disk.freeGB))
                        .font(m.font(8.5))
                        .monospacedDigit()
                }
                SegmentedHorizontalBar(
                    percent: snap.disk.usagePercent,
                    segments: m.isWideDetail ? 28 : 22,
                    activeColor: style.amber,
                    warnColor: style.crimson,
                    barHeight: max(6.0, m.pt(7.0))
                )
            }
        }
    }
}

// MARK: - SEC-04: Network Oscilloscope + Micro-Spectrum

private struct NetworkSubsystemPanelView: View {
    let store: TelemetryStore
    let style: HUDStyleContext

    var body: some View {
        let snap = store.discreteSnapshot
        let m = style.metrics
        let net = snap.network

        HUDTacticalPanel(
            code: "SEC-04",
            title: "NET.OSCILLOSCOPE",
            rightBadge: "\(net.activeInterface.uppercased()) // \(net.localIPAddress)",
            style: style
        ) {
            HStack(spacing: m.pt(14)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("RX.DOWNLINK")
                        .font(m.font(8.5, weight: .semibold))
                        .foregroundStyle(style.primary.opacity(0.78))
                    Text("↓ \(NetworkMetrics.formatRate(net.downloadBytesPerSec))")
                        .font(m.font(15.0, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(style.primary)
                    Text("TOTAL \(NetworkMetrics.formatTotalBytes(net.totalReceivedBytes))")
                        .font(m.font(8.2))
                        .opacity(0.65)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("TX.UPLINK")
                        .font(m.font(8.5, weight: .semibold))
                        .foregroundStyle(style.amber.opacity(0.88))
                    Text("↑ \(NetworkMetrics.formatRate(net.uploadBytesPerSec))")
                        .font(m.font(15.0, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(style.amber)
                    Text("TOTAL \(NetworkMetrics.formatTotalBytes(net.totalSentBytes))")
                        .font(m.font(8.2))
                        .opacity(0.65)
                }
                Spacer()
            }

            HUDSectionSubLabel(text: "DUAL-CH RX(PRI) / TX(AMB) SIGNAL", style: style)
            HUDOscilloscopeContainer(
                statsSource: snap.netDownHistory,
                primaryColor: style.primary,
                unitSuffix: "",
                timeSpanLabel: style.waveformTimeSpanLabel,
                scale: m.scale
            ) {
                SmoothOscilloscopeCanvasLeaf(
                    store: store,
                    metric: .networkDual,
                    primaryColor: style.primary,
                    secondaryColor: style.amber,
                    gridColor: style.primary.opacity(0.14)
                )
            }
            .frame(minHeight: m.pt(52), maxHeight: .infinity)

            HUDSectionSubLabel(text: "LIVE TELEMETRY MICRO-SPECTRUM // 18-BAND", style: style)
            SmoothMicroSpectrumLeaf(store: store, style: style, height: max(18, m.pt(21)))
        }
    }
}

// MARK: - SEC-05 & SEC-06: Tactical Radar & Console Stream

private struct RadarCompositeView: View {
    let store: TelemetryStore
    let style: HUDStyleContext
    let discrete: TelemetrySnapshot
    let scaleMultiplier: CGFloat

    var body: some View {
        let labelAxes = [
            TacticalRadarAxis(id: "cpu", label: "CPU", value: discrete.cpu.totalUsage, color: style.primary),
            TacticalRadarAxis(id: "mem", label: "MEM", value: discrete.memory.usagePercent, color: style.secondary),
            TacticalRadarAxis(id: "gpu", label: "GPU", value: discrete.gpu.available ? discrete.gpu.usagePercent : 0, color: style.indigo),
            TacticalRadarAxis(id: "net", label: "NET", value: max(discrete.netDownHistory.last ?? 0, discrete.netUpHistory.last ?? 0), color: style.primary),
            TacticalRadarAxis(id: "io", label: "I/O", value: max(discrete.diskIOHistory.last ?? 0, discrete.disk.usagePercent * 0.35), color: style.amber),
            TacticalRadarAxis(id: "thm", label: "THM", value: discrete.thermalNormalizedPercent, color: discrete.alertLevel == .critical ? style.crimson : style.secondary)
        ]

        ZStack {
            SmoothRadarCanvasLeaf(
                store: store,
                style: style,
                alertLevel: discrete.alertLevel,
                scaleMultiplier: scaleMultiplier
            )
            TacticalRadarLabelsOverlay(
                axes: labelAxes,
                scale: style.metrics.scale * scaleMultiplier
            )
        }
    }
}

private struct RadarStandalonePanelView: View {
    let store: TelemetryStore
    let style: HUDStyleContext

    var body: some View {
        let discrete = store.discreteSnapshot
        let m = style.metrics
        let composite = (discrete.cpu.totalUsage + discrete.memory.usagePercent + (discrete.gpu.available ? discrete.gpu.usagePercent : 0) + discrete.thermalNormalizedPercent) / 4.0

        HUDTacticalPanel(
            code: "SEC-05",
            title: "TACTICAL.RADAR",
            rightBadge: String(format: "INDEX %02.0f%% // %@", composite, discrete.alertLevel.rawValue),
            style: style,
            isAlert: discrete.alertLevel != .nominal
        ) {
            RadarCompositeView(store: store, style: style, discrete: discrete, scaleMultiplier: 1.0)
                .frame(minHeight: m.radarSize, maxHeight: .infinity)
        }
    }
}

private struct ConsoleStandalonePanelView: View {
    let store: TelemetryStore
    let style: HUDStyleContext

    var body: some View {
        let discrete = store.discreteSnapshot
        let m = style.metrics

        HUDTacticalPanel(
            code: "SEC-06",
            title: "SYS.CONSOLE_STREAM",
            rightBadge: "LIVE // \(min(discrete.logEntries.count, m.maxLogLines)) LINES",
            style: style
        ) {
            ConsoleLogBodyView(store: store, style: style, maxLines: m.maxLogLines)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private struct RadarConsoleSplitContainerView: View {
    let store: TelemetryStore
    let style: HUDStyleContext

    var body: some View {
        if style.canvasSize.width >= 2050 {
            HStack(spacing: style.metrics.outerSpacing) {
                RadarStandalonePanelView(store: store, style: style).frame(maxWidth: .infinity, maxHeight: .infinity)
                ConsoleStandalonePanelView(store: store, style: style).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            RadarConsoleCombinedPanelView(store: store, style: style, compact: false)
        }
    }
}

private struct RadarConsoleCombinedPanelView: View {
    let store: TelemetryStore
    let style: HUDStyleContext
    let compact: Bool

    var body: some View {
        let discrete = store.discreteSnapshot
        let m = style.metrics

        HUDTacticalPanel(
            code: "SEC-05/06",
            title: compact ? "RADAR // CONSOLE_STREAM" : "RADAR & CONSOLE_STREAM",
            rightBadge: "STATUS:\(discrete.alertLevel.rawValue)",
            style: style,
            isAlert: discrete.alertLevel != .nominal
        ) {
            HStack(spacing: m.pt(compact ? 8 : 10)) {
                RadarCompositeView(
                    store: store,
                    style: style,
                    discrete: discrete,
                    scaleMultiplier: compact ? 0.85 : 0.92
                )
                .frame(width: m.radarSize, height: m.radarSize)

                ConsoleLogBodyView(store: store, style: style, maxLines: m.maxLogLines)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(maxHeight: .infinity)
        }
    }
}

private struct ConsoleLogBodyView: View {
    let store: TelemetryStore
    let style: HUDStyleContext
    let maxLines: Int

    var body: some View {
        let snap = store.discreteSnapshot
        let m = style.metrics
        let entries = Array(snap.logEntries.suffix(maxLines))

        VStack(alignment: .leading, spacing: max(3.5, m.pt(4.5))) {
            if entries.isEmpty {
                Text("> INITIALIZING TELEMETRY BUS...")
                    .font(m.font(9.5))
                    .foregroundStyle(style.primary.opacity(0.7))
            } else {
                ForEach(Array(entries.enumerated()), id: \.element.id) { idx, entry in
                    let isLatest = idx == entries.count - 1
                    let entryColor: Color = {
                        switch entry.severity {
                        case .warning: return style.crimson
                        case .event: return style.amber
                        case .info: return isLatest ? style.primary : style.primary.opacity(0.58)
                        }
                    }()
                    let prefix: String = {
                        switch entry.severity {
                        case .warning: return "[WRN] "
                        case .event: return "[EVT] "
                        case .info: return isLatest ? "> " : "  "
                        }
                    }()

                    Text("\(prefix)\(entry.message)\(isLatest ? " ▋" : "")")
                        .font(m.font(9.0, weight: (isLatest || entry.severity != .info) ? .semibold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(entryColor)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            if !snap.customMetrics.isEmpty {
                Spacer(minLength: 2)
                Divider().background(style.primary.opacity(0.25))
                HStack(spacing: 6) {
                    ForEach(snap.customMetrics) { item in
                        HUDTagPill(text: "\(item.title.uppercased()): \(item.value)", color: style.amber, metrics: m)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(m.pt(8))
        .background(Color.black.opacity(0.35))
        .overlay(Rectangle().stroke(style.primary.opacity(0.20), lineWidth: 0.8))
    }
}

// MARK: - SEC-07: Process Watchdog (discreteSnapshot のみ購読)

private struct ProcessWatchdogPanelView: View {
    let store: TelemetryStore
    let style: HUDStyleContext
    let showSummaryHeader: Bool

    var body: some View {
        let snap = store.discreteSnapshot
        let m = style.metrics
        let items = Array(snap.topProcesses.prefix(m.maxProcesses))
        let topCPU = items.first?.cpuPercent ?? 0
        let badge = "LIBPROC // \(snap.system.totalProcessCount)P·\(snap.system.totalThreadCount)T"

        HUDTacticalPanel(
            code: "SEC-07",
            title: "PROC.WATCHDOG",
            rightBadge: badge,
            style: style,
            isAlert: topCPU >= 120
        ) {
            if showSummaryHeader {
                HStack(spacing: m.pt(10)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("HOTTEST PROCESS")
                            .font(m.font(8, weight: .semibold))
                            .foregroundStyle(style.primary.opacity(0.68))
                        Text(items.first?.name ?? "IDLE")
                            .font(m.font(12, weight: .bold))
                            .foregroundStyle(topCPU >= 80 ? style.crimson : style.primary)
                            .lineLimit(1)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("PEAK THREAD CPU")
                            .font(m.font(8, weight: .semibold))
                            .foregroundStyle(style.primary.opacity(0.68))
                        Text(String(format: "%.1f%%", topCPU))
                            .font(m.font(12, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(topCPU >= 80 ? style.crimson : style.amber)
                    }
                }
                .padding(.horizontal, m.pt(8))
                .padding(.vertical, m.pt(5))
                .background(style.primary.opacity(0.06))
                .overlay(Rectangle().stroke(style.primary.opacity(0.2), lineWidth: 0.7))
            }

            if items.isEmpty {
                Text("SCANNING LIBPROC TABLE...")
                    .font(m.font(9.5))
                    .opacity(0.6)
                Spacer(minLength: 0)
            } else {
                VStack(spacing: max(4, m.pt(5.5))) {
                    HStack(spacing: 6) {
                        Text("PID").frame(width: m.pt(42), alignment: .trailing)
                        Text("PROCESS").frame(maxWidth: .infinity, alignment: .leading)
                        Text("LOAD").frame(width: m.pt(68), alignment: .center)
                        Text("CPU").frame(width: m.pt(50), alignment: .trailing)
                        Text("RSS").frame(width: m.pt(54), alignment: .trailing)
                    }
                    .font(m.font(8.2, weight: .semibold))
                    .foregroundStyle(style.primary.opacity(0.65))

                    ForEach(items) { proc in
                        let isHot = proc.cpuPercent >= 50
                        let barVal = min(100, proc.cpuPercent)
                        HStack(spacing: 6) {
                            Text("\(proc.pid)")
                                .frame(width: m.pt(42), alignment: .trailing)
                                .foregroundStyle(style.primary.opacity(0.6))
                            Text(proc.name)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            SegmentedHorizontalBar(
                                percent: barVal,
                                segments: m.isWideDetail ? 10 : 8,
                                activeColor: isHot ? style.crimson : style.primary,
                                warnColor: style.crimson,
                                barHeight: max(5.5, m.pt(6.2))
                            )
                            .frame(width: m.pt(68))
                            Text(String(format: "%4.1f%%", proc.cpuPercent))
                                .frame(width: m.pt(50), alignment: .trailing)
                                .foregroundStyle(isHot ? style.crimson : style.primary)
                            Text(String(format: "%4.0fM", proc.memoryMB))
                                .frame(width: m.pt(54), alignment: .trailing)
                                .opacity(0.78)
                        }
                        .font(m.font(9.6))
                        .monospacedDigit()
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

// MARK: - Bottom Telemetry Bar (12-LED Bank + Live 16B HEX/CRC Strip)

private struct BottomTelemetryBarView: View {
    let store: TelemetryStore
    let style: HUDStyleContext

    var body: some View {
        let snap = store.discreteSnapshot
        let m = style.metrics
        let epoch = Int(snap.timestamp.timeIntervalSince1970)
        let resText = "\(Int(style.canvasSize.width))x\(Int(style.canvasSize.height))"

        VStack(spacing: m.pt(4.5)) {
            SubsystemLEDBankView(
                indicators: snap.subsystemIndicators,
                primaryColor: style.primary,
                secondaryColor: style.secondary,
                amberColor: style.amber,
                crimsonColor: style.crimson,
                scale: m.scale
            )

            HStack(spacing: m.pt(10)) {
                Text(String(format: "FRM:#%05llu", snap.frameSequence))
                    .foregroundStyle(style.secondary)
                Text("CRC16:\(snap.crc16Hex)")
                    .foregroundStyle(style.amber)
                if !snap.hexTelemetryLine.isEmpty && style.canvasSize.width >= 1100 {
                    Text("PKT[\(snap.hexTelemetryLine)]")
                        .foregroundStyle(style.primary.opacity(0.76))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 4)
                if style.canvasSize.width >= 1320 {
                    Text("EPOCH:\(epoch)")
                        .foregroundStyle(style.primary.opacity(0.65))
                }
                Text("\(snap.system.architecture.uppercased()) // \(resText) // \(m.mode.rawValue) // SYNC:\(style.syncRateBadge)")
                    .foregroundStyle(style.secondary.opacity(0.86))
                    .lineLimit(1)
            }
            .font(m.font(8.8, weight: .medium))
            .monospacedDigit()
        }
        .padding(.horizontal, m.pt(12))
        .padding(.vertical, m.pt(5.5))
        .background(
            ChamferedPanelChrome(
                fillColor: style.primary.opacity(0.05),
                borderColor: style.primary.opacity(0.28),
                bracketColor: style.primary.opacity(0.65),
                cut: m.pt(6),
                arm: m.pt(9),
                borderWidth: 0.8
            )
            .equatable()
        )
    }
}

// MARK: - Reusable Containers (テキスト=離散, 内部Canvas=滑らかリーフ)

private struct HUDRingGaugeContainer<ArcContent: View>: View {
    let displayPercent: Double
    let title: String
    let subtitle: String?
    let accentColor: Color
    let size: CGFloat
    @ViewBuilder let arcContent: () -> ArcContent

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                arcContent()

                VStack(spacing: 1) {
                    Text(String(format: "%02.0f%%", min(100, max(0, displayPercent))))
                        .font(.system(size: size * 0.20, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: max(8, size * 0.092), weight: .medium, design: .monospaced))
                            .foregroundStyle(accentColor.opacity(0.86))
                            .lineLimit(1)
                    }
                }
            }
            .frame(width: size, height: size)

            Text(title)
                .font(.system(size: max(9, size * 0.098), weight: .semibold, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(accentColor.opacity(0.9))
        }
    }
}

private struct HUDOscilloscopeContainer<WaveContent: View>: View {
    let statsSource: [Double]
    let primaryColor: Color
    let unitSuffix: String
    let timeSpanLabel: String
    let scale: CGFloat
    @ViewBuilder let waveContent: () -> WaveContent

    private var currentValue: Double { statsSource.last ?? 0 }
    private var peakValue: Double { statsSource.max() ?? 0 }
    private var avgValue: Double {
        let active = statsSource.drop(while: { $0 <= 0.001 })
        guard !active.isEmpty else { return 0 }
        return active.reduce(0, +) / Double(active.count)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(String(format: "NOW %04.1f%@", currentValue, unitSuffix))
                    .foregroundStyle(primaryColor)
                Text(String(format: "PK %04.1f%@", peakValue, unitSuffix))
                    .foregroundStyle(Color.white.opacity(0.75))
                Text(String(format: "AVG %04.1f%@", avgValue, unitSuffix))
                    .foregroundStyle(Color.white.opacity(0.58))
                Spacer()
                Text(timeSpanLabel)
                    .foregroundStyle(primaryColor.opacity(0.5))
            }
            .font(.system(size: max(7.5, 8.2 * scale), weight: .semibold, design: .monospaced))
            .monospacedDigit()
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(primaryColor.opacity(0.07))
            .overlay(alignment: .bottom) {
                Rectangle().fill(primaryColor.opacity(0.18)).frame(height: 0.6)
            }

            waveContent()
                .overlay(alignment: .trailing) {
                    VStack {
                        Text("100")
                        Spacer(minLength: 0)
                        Text("50")
                        Spacer(minLength: 0)
                        Text("0")
                    }
                    .font(.system(size: max(6.5, 7 * scale), design: .monospaced))
                    .foregroundStyle(primaryColor.opacity(0.40))
                    .padding(.trailing, 3)
                    .padding(.vertical, 2)
                    .allowsHitTesting(false)
                }
        }
        .background(Color.black.opacity(0.30))
        .overlay(Rectangle().stroke(primaryColor.opacity(0.24), lineWidth: 0.8))
    }
}

private struct HUDTacticalPanel<Content: View>: View {
    let code: String
    let title: String
    let rightBadge: String
    let style: HUDStyleContext
    var isAlert: Bool = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        let m = style.metrics
        let borderColor = isAlert ? style.crimson : style.primary
        let cut = m.pt(9)

        VStack(alignment: .leading, spacing: m.panelSpacing) {
            HStack(spacing: 6) {
                Text("[\(code)]")
                    .font(m.font(9.5, weight: .bold))
                    .foregroundStyle(isAlert ? style.crimson : style.secondary)
                Text(title)
                    .font(m.font(10.5, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(isAlert ? style.crimson : style.primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(rightBadge)
                    .font(m.font(8.8))
                    .monospacedDigit()
                    .foregroundStyle(borderColor.opacity(0.78))
                    .lineLimit(1)
            }
            .padding(.bottom, m.pt(4))
            .overlay(alignment: .bottom) {
                Rectangle().fill(borderColor.opacity(0.28)).frame(height: 1)
            }

            content()
        }
        .padding(m.panelPadding)
        .background(
            ChamferedPanelChrome(
                fillColor: Color.black.opacity(isAlert ? 0.34 : 0.27),
                borderColor: borderColor.opacity(isAlert ? 0.55 : 0.26),
                bracketColor: borderColor.opacity(0.92),
                cut: cut,
                arm: m.pt(10),
                borderWidth: isAlert ? 1.2 : 0.9
            )
            .equatable()
        )
    }
}

private struct HUDSectionSubLabel: View {
    let text: String
    let style: HUDStyleContext

    var body: some View {
        Text("▸ \(text)")
            .font(style.metrics.font(8.5, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(style.primary.opacity(0.75))
            .lineLimit(1)
    }
}

private struct HUDSmoothDetailGaugeRow: View {
    let store: TelemetryStore
    let label: String
    let metric: SmoothDetailMetric
    let valueText: String
    let color: Color
    var warnColor: Color? = nil
    let style: HUDStyleContext

    var body: some View {
        let m = style.metrics
        HStack(spacing: 6) {
            Text(label)
                .font(m.font(8.0, weight: .semibold))
                .foregroundStyle(color.opacity(0.88))
                .frame(width: m.pt(30), alignment: .leading)

            SmoothDetailBarLeaf(
                store: store,
                metric: metric,
                segments: m.isWideDetail ? 16 : 14,
                activeColor: color,
                warnColor: warnColor ?? style.crimson,
                barHeight: max(4.8, m.pt(5.5))
            )

            Text(valueText)
                .font(m.font(8.8, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(color)
                .frame(width: m.pt(40), alignment: .trailing)
        }
    }
}

private struct HUDTagPill: View {
    let text: String
    let color: Color
    let metrics: HUDLayoutMetrics

    var body: some View {
        Text(text)
            .font(metrics.font(9.0, weight: .semibold))
            .monospacedDigit()
            .padding(.horizontal, metrics.pt(6.5))
            .padding(.vertical, metrics.pt(2))
            .background(color.opacity(0.14))
            .foregroundStyle(color)
            .overlay(Rectangle().stroke(color.opacity(0.40), lineWidth: 0.8))
            .lineLimit(1)
    }
}
