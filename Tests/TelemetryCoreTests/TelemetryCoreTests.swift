import Foundation
import Testing
@testable import TelemetryCore

private struct StubCustomProvider: CustomMetricProvider {
    let identifier: String
    let metrics: [CustomMetric]

    func sampleCustomMetrics() async -> [CustomMetric] {
        metrics
    }
}

@Suite("TelemetryCore Tests")
struct TelemetryCoreTests {
    @Test("Memory and Disk metrics calculate usage percentages safely")
    func testPercentages() {
        let mem = MemoryMetrics(usedBytes: 8_589_934_592, totalBytes: 17_179_869_184)
        #expect(abs(mem.usagePercent - 50.0) < 0.01)

        let zeroMem = MemoryMetrics(usedBytes: 100, totalBytes: 0)
        #expect(zeroMem.usagePercent == 0)

        let disk = DiskMetrics(
            usedBytes: 250_000_000_000,
            totalBytes: 1_000_000_000_000,
            readBytesPerSec: 12_582_912,
            writeBytesPerSec: 4_194_304,
            readIOPS: 120,
            writeIOPS: 45
        )
        #expect(abs(disk.usagePercent - 25.0) < 0.01)
        #expect(abs(disk.freeGB - 750.0) < 0.01)
        #expect(abs(disk.totalIOPS - 165.0) < 0.01)
        #expect(DiskMetrics.formatRate(12_582_912) == "12.0 MB/s")
    }

    @Test("Network rate and total byte formatters format correctly")
    func testNetworkFormatter() {
        #expect(NetworkMetrics.formatRate(512) == "512 B/s")
        #expect(NetworkMetrics.formatRate(20_480) == "20 KB/s")
        #expect(NetworkMetrics.formatRate(2_621_440) == "2.5 MB/s")
        #expect(NetworkMetrics.formatTotalBytes(1_073_741_824) == "1.00 GB")
    }

    @Test("TopProcessProvider parses pid, cpu, rss, and command while filtering self")
    func testPSParsing() {
        let sampleOutput = """
         1234  24.5 524288 /Applications/Xcode.app/Contents/MacOS/Xcode
         2345  12.1 102400 /usr/local/bin/DesktopTelemetry
         3456   8.4 262144 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome
         4567   3.2   4096 /bin/ps
         5678   1.9 131072 /usr/sbin/WindowServer
        """
        let parsed = TopProcessProvider.parsePSOutput(sampleOutput, limit: 3)
        #expect(parsed.count == 3)
        #expect(parsed[0].pid == 1234)
        #expect(parsed[0].name == "Xcode")
        #expect(parsed[0].cpuPercent == 24.5)
        #expect(abs(parsed[0].memoryMB - 512.0) < 0.1)
        #expect(parsed[1].pid == 3456)
        #expect(parsed[1].name == "Google Chrome")
        #expect(parsed[2].name == "WindowServer")
    }

    @Test("TelemetrySnapshot evaluates alert levels, thermal normalization, 12-LED bank, and HEX/CRC packet")
    func testAlertLevelIndicatorsAndHexPacket() {
        let nominal = TelemetrySnapshot(
            frameSequence: 42,
            cpu: CPUMetrics(totalUsage: 35, coreUsages: [20, 50], performanceCoreCount: 4, efficiencyCoreCount: 4),
            memory: MemoryMetrics(usedBytes: 8_000_000_000, totalBytes: 16_000_000_000),
            system: SystemStatusMetrics(thermalState: "NOMINAL", isThermalElevated: false, totalProcessCount: 320, totalThreadCount: 1800)
        )
        #expect(nominal.alertLevel == .nominal)
        #expect(nominal.thermalNormalizedPercent < 30)
        #expect(nominal.cpu.coreTopologyLabel == "4P+4E")
        #expect(nominal.subsystemIndicators.count == 12)

        let packet = TelemetrySnapshot.encodeTelemetryPacket(
            frameSequence: 42,
            cpu: nominal.cpu,
            memory: nominal.memory,
            gpu: nominal.gpu,
            network: nominal.network,
            disk: nominal.disk,
            battery: nominal.battery,
            system: nominal.system
        )
        #expect(packet.hexLine.split(separator: " ").count == 16)
        #expect(packet.crc16Hex.count == 4)

        let elevated = TelemetrySnapshot(
            cpu: CPUMetrics(totalUsage: 82, coreUsages: []),
            memory: MemoryMetrics(usedBytes: 8_000_000_000, totalBytes: 16_000_000_000),
            system: SystemStatusMetrics(thermalState: "FAIR", isThermalElevated: false)
        )
        #expect(elevated.alertLevel == .elevated)

        let critical = TelemetrySnapshot(
            cpu: CPUMetrics(totalUsage: 95, coreUsages: []),
            memory: MemoryMetrics(usedBytes: 15_500_000_000, totalBytes: 16_000_000_000),
            system: SystemStatusMetrics(thermalState: "CRITICAL", isThermalElevated: true)
        )
        #expect(critical.alertLevel == .critical)
        #expect(critical.thermalNormalizedPercent == 100)
    }

    @Test("TelemetrySnapshot and SmoothTelemetryState interpolate continuous metrics smoothly")
    func testSnapshotAndSmoothStateInterpolation() {
        let t0 = Date(timeIntervalSinceReferenceDate: 1000)
        let t1 = Date(timeIntervalSinceReferenceDate: 1004)
        let a = TelemetrySnapshot(
            timestamp: t0,
            cpu: CPUMetrics(totalUsage: 20, userUsage: 15, systemUsage: 5, idleUsage: 80, coreUsages: [10, 30]),
            memory: MemoryMetrics(usedBytes: 4_000_000_000, totalBytes: 16_000_000_000),
            gpu: GPUMetrics(usagePercent: 10, available: true, rendererPercent: 12, tilerPercent: 4),
            disk: DiskMetrics(usedBytes: 100, totalBytes: 1000, readBytesPerSec: 1_000_000, writeBytesPerSec: 2_000_000),
            cpuHistory: [10, 20],
            diskIOHistory: [10, 20]
        )
        let b = TelemetrySnapshot(
            timestamp: t1,
            cpu: CPUMetrics(totalUsage: 60, userUsage: 45, systemUsage: 15, idleUsage: 40, coreUsages: [50, 70]),
            memory: MemoryMetrics(usedBytes: 12_000_000_000, totalBytes: 16_000_000_000),
            gpu: GPUMetrics(usagePercent: 50, available: true, rendererPercent: 52, tilerPercent: 24),
            disk: DiskMetrics(usedBytes: 100, totalBytes: 1000, readBytesPerSec: 5_000_000, writeBytesPerSec: 6_000_000),
            cpuHistory: [20, 60],
            diskIOHistory: [20, 80]
        )

        let mid = a.interpolated(to: b, progress: 0.5)
        #expect(abs(mid.cpu.totalUsage - 40.0) < 0.01)
        #expect(abs(mid.cpu.coreUsages[0] - 30.0) < 0.01)
        #expect(abs(mid.cpu.coreUsages[1] - 50.0) < 0.01)
        #expect(mid.memory.usedBytes == 8_000_000_000)
        #expect(abs(mid.gpu.usagePercent - 30.0) < 0.01)
        #expect(abs((mid.gpu.rendererPercent ?? 0) - 32.0) < 0.01)
        #expect(abs((mid.gpu.tilerPercent ?? 0) - 14.0) < 0.01)
        #expect(abs(mid.disk.readBytesPerSec - 3_000_000.0) < 0.1)
        #expect(abs((mid.cpuHistory.last ?? 0) - 40.0) < 0.01)
        #expect(abs((mid.diskIOHistory.last ?? 0) - 50.0) < 0.01)
        #expect(abs(mid.timestamp.timeIntervalSinceReferenceDate - 1002.0) < 0.01)

        let smoothMid = SmoothTelemetryState(snapshot: a).interpolated(to: SmoothTelemetryState(snapshot: b), progress: 0.5)
        #expect(abs(smoothMid.cpuTotal - 40.0) < 0.01)
        #expect(abs(smoothMid.diskWriteBytesPerSec - 4_000_000.0) < 0.1)
    }

    @Test("TelemetryEngine collects native libproc, hardware topology, HEX packet, and custom plugins")
    func testEngineAndCustomProvider() async {
        let engine = TelemetryEngine(historyCapacity: 5, logCapacity: 6)
        let custom = StubCustomProvider(
            identifier: "plugin.demo",
            metrics: [CustomMetric(id: "demo-1", title: "Ping", value: "12 ms")]
        )
        await engine.registerCustomProvider(custom)

        var lastSnapshot = TelemetrySnapshot.empty
        for _ in 0..<7 {
            lastSnapshot = await engine.collectSnapshot()
        }

        #expect(lastSnapshot.frameSequence == 7)
        #expect(lastSnapshot.memory.totalBytes > 0)
        #expect(lastSnapshot.disk.totalBytes > 0)
        #expect(!lastSnapshot.system.hostName.isEmpty)
        #expect(!lastSnapshot.system.chipName.isEmpty)
        #expect(lastSnapshot.system.totalProcessCount > 0)
        #expect(lastSnapshot.system.totalThreadCount > 0)
        #expect(!lastSnapshot.topProcesses.isEmpty)
        #expect(lastSnapshot.cpuHistory.count == 5)
        #expect(lastSnapshot.memoryHistory.count == 5)
        #expect(lastSnapshot.netDownHistory.count == 5)
        #expect(lastSnapshot.diskIOHistory.count == 5)
        #expect(lastSnapshot.telemetryLog.count == 6)
        #expect(lastSnapshot.logEntries.count == 6)
        #expect(lastSnapshot.hexTelemetryLine.split(separator: " ").count == 16)
        #expect(lastSnapshot.crc16Hex.count == 4)
        #expect(lastSnapshot.customMetrics.count == 1)

        await engine.unregisterCustomProvider(identifier: "plugin.demo")
        let afterUnregister = await engine.collectSnapshot()
        #expect(afterUnregister.customMetrics.isEmpty)
    }

    @Test("SemanticVersion parses and compares release tags accurately")
    func testSemanticVersionComparison() {
        let v020 = SemanticVersion(parsing: "v0.2.0")
        let v021 = SemanticVersion(parsing: "0.2.1")
        let v030Beta = SemanticVersion(parsing: "v0.3.0-beta.1")
        let v030 = SemanticVersion(parsing: "v0.3.0")
        let v100 = SemanticVersion(parsing: "1.0")

        #expect(v020 != nil && v021 != nil && v030Beta != nil && v030 != nil && v100 != nil)
        #expect(v020! < v021!)
        #expect(v021! < v030Beta!)
        #expect(v030Beta! < v030!)
        #expect(v030! < v100!)
        #expect(SemanticVersion(parsing: "invalid") == nil)
    }

    @Test("ReleaseMetadataParser evaluates GitHub release payload and parses SHA256SUMS")
    func testReleaseMetadataParserAndChecksum() throws {
        let json = """
        {
          "tag_name": "v0.3.0",
          "name": "v0.3.0",
          "body": "Bug fixes and improvements",
          "html_url": "https://github.com/wauman336633/desktop-telemetry/releases/tag/v0.3.0",
          "draft": false,
          "prerelease": false,
          "assets": [
            {
              "name": "DesktopTelemetry-0.3.0-arm64.dmg",
              "browser_download_url": "https://github.com/wauman336633/desktop-telemetry/releases/download/v0.3.0/DesktopTelemetry-0.3.0-arm64.dmg",
              "size": 900000
            },
            {
              "name": "DesktopTelemetry-0.3.0-arm64.zip",
              "browser_download_url": "https://github.com/wauman336633/desktop-telemetry/releases/download/v0.3.0/DesktopTelemetry-0.3.0-arm64.zip",
              "size": 520000
            },
            {
              "name": "SHA256SUMS.txt",
              "browser_download_url": "https://github.com/wauman336633/desktop-telemetry/releases/download/v0.3.0/SHA256SUMS.txt",
              "size": 256
            }
          ]
        }
        """.data(using: .utf8)!

        let current = SemanticVersion(major: 0, minor: 2, patch: 0)
        let update = try ReleaseMetadataParser.evaluateUpdate(from: json, currentVersion: current)
        #expect(update != nil)
        #expect(update?.version == SemanticVersion(major: 0, minor: 3, patch: 0))
        #expect(update?.zipAssetName == "DesktopTelemetry-0.3.0-arm64.zip")
        #expect(update?.checksumsURL?.lastPathComponent == "SHA256SUMS.txt")

        // 同バージョン以下なら nil
        let same = try ReleaseMetadataParser.evaluateUpdate(
            from: json,
            currentVersion: SemanticVersion(major: 0, minor: 3, patch: 0)
        )
        #expect(same == nil)

        // SHA256SUMS.txt パース検証
        let fakeHash = String(repeating: "a", count: 64)
        let fakeHash2 = String(repeating: "b", count: 64)
        let checksums = """
        \(fakeHash)  DesktopTelemetry-0.3.0-arm64.dmg
        \(fakeHash2)  ./DesktopTelemetry-0.3.0-arm64.zip
        """
        let extracted = ReleaseMetadataParser.parseChecksum(
            from: checksums,
            forAssetNamed: "DesktopTelemetry-0.3.0-arm64.zip"
        )
        #expect(extracted == fakeHash2)

        // 実ファイル SHA-256 計算検証
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("dt-sha-test-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: tmp) }
        try Data("hello".utf8).write(to: tmp)
        let digest = try ReleaseMetadataParser.sha256Hex(forFileAt: tmp)
        #expect(digest == "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824")
    }
}
