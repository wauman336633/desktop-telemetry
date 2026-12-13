import AppKit
import Foundation
import Observation
import TelemetryCore

@MainActor
@Observable
public final class AppUpdater {
    public enum Status: Equatable {
        case idle
        case checking
        case upToDate(Date)
        case available(AvailableUpdate)
        case downloading(String)
        case verifying(String)
        case installing(String)
        case error(String)
    }

    public static let repositorySlug = "wauman336633/desktop-telemetry"
    public static let latestReleaseAPIURL = URL(string: "https://api.github.com/repos/\(repositorySlug)/releases/latest")!
    public static let releasesPageURL = URL(string: "https://github.com/\(repositorySlug)/releases")!

    public private(set) var status: Status = .idle
    public private(set) var availableUpdate: AvailableUpdate?
    public private(set) var lastCheckedAt: Date?

    public let currentVersionString: String
    public let currentVersion: SemanticVersion

    private var periodicTask: Task<Void, Never>?
    private var modeProvider: (@MainActor () -> UpdateMode)?
    private var lastFailedAutoUpdateTag: String?

    private static let initialDelaySeconds: UInt64 = 12
    private static let checkIntervalSeconds: UInt64 = 6 * 3600

    public init() {
        let infoVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let resolved = (infoVersion?.isEmpty == false ? infoVersion : nil) ?? "0.2.2"
        self.currentVersionString = resolved
        self.currentVersion = SemanticVersion(parsing: resolved) ?? SemanticVersion(major: 0, minor: 2, patch: 2)
    }

    public var isRunningFromAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension.lowercased() == "app"
    }

    /// 自己書き換え・自動再起動を安全に実行できる配置か（.app かつ書き込み可能かつ DMG 直起動でない）
    public var canSelfUpdate: Bool {
        guard isRunningFromAppBundle else { return false }
        let bundleURL = Bundle.main.bundleURL.standardizedFileURL
        if bundleURL.path.hasPrefix("/Volumes/") {
            return false
        }
        let parentDir = bundleURL.deletingLastPathComponent()
        return FileManager.default.isWritableFile(atPath: parentDir.path)
    }

    public var isBusy: Bool {
        switch status {
        case .checking, .downloading, .verifying, .installing:
            return true
        default:
            return false
        }
    }

    public var statusMessage: String {
        switch status {
        case .idle:
            return "現在 v\(currentVersionString)"
        case .checking:
            return "最新バージョンを確認中..."
        case .upToDate(let date):
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm"
            return "最新です（v\(currentVersionString) / \(formatter.string(from: date)) 確認）"
        case .available(let update):
            return "新バージョン \(update.tagName) が利用可能です"
        case .downloading(let tag):
            return "\(tag) をダウンロード中..."
        case .verifying(let tag):
            return "\(tag) のSHA-256と署名を検証中..."
        case .installing(let tag):
            return "\(tag) を適用して再起動中..."
        case .error(let message):
            return message
        }
    }

    public func startPeriodicChecks(modeProvider: @escaping @MainActor () -> UpdateMode) {
        self.modeProvider = modeProvider
        stop()

        periodicTask = Task { [weak self] in
            // 起動直後の負荷を避けるため少し待ってから初回チェック
            try? await Task.sleep(nanoseconds: Self.initialDelaySeconds * 1_000_000_000)

            while !Task.isCancelled {
                guard let self else { break }
                let mode = self.modeProvider?() ?? .notifyOnly
                if mode != .manual {
                    await self.checkForUpdates(userInitiated: false, mode: mode)
                }
                try? await Task.sleep(nanoseconds: Self.checkIntervalSeconds * 1_000_000_000)
            }
        }
    }

    public func stop() {
        periodicTask?.cancel()
        periodicTask = nil
    }

    public func handleModeChanged(_ newMode: UpdateMode) {
        guard !isBusy else { return }
        switch newMode {
        case .automatic:
            if let update = availableUpdate,
               canSelfUpdate,
               lastFailedAutoUpdateTag != update.tagName {
                Task { await installAvailableUpdate(isAutomatic: true) }
            } else {
                Task { await checkForUpdates(userInitiated: false, mode: .automatic) }
            }
        case .notifyOnly:
            if lastCheckedAt == nil {
                Task { await checkForUpdates(userInitiated: false, mode: .notifyOnly) }
            }
        case .manual:
            break
        }
    }

    public func checkForUpdates(userInitiated: Bool, mode: UpdateMode) async {
        guard !isBusy else { return }
        status = .checking

        do {
            var request = URLRequest(url: Self.latestReleaseAPIURL)
            request.timeoutInterval = 20
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("DesktopTelemetry/\(currentVersionString)", forHTTPHeaderField: "User-Agent")

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw UpdaterError.networkError("サーバー応答が不正です")
            }

            if http.statusCode == 404 {
                let now = Date()
                lastCheckedAt = now
                availableUpdate = nil
                status = userInitiated ? .error("公開リリースがまだありません") : .upToDate(now)
                return
            }

            if http.statusCode == 403 || http.statusCode == 429 {
                throw UpdaterError.networkError("GitHub API の回数制限中です。少し時間をおいて再確認してください")
            }

            guard (200...299).contains(http.statusCode) else {
                throw UpdaterError.networkError("確認に失敗しました (HTTP \(http.statusCode))")
            }

            let update = try ReleaseMetadataParser.evaluateUpdate(from: data, currentVersion: currentVersion)
            let now = Date()
            lastCheckedAt = now

            if let update {
                availableUpdate = update
                status = .available(update)

                if mode == .automatic && !userInitiated && canSelfUpdate && lastFailedAutoUpdateTag != update.tagName {
                    await installAvailableUpdate(isAutomatic: true)
                }
            } else {
                availableUpdate = nil
                status = .upToDate(now)
            }
        } catch {
            if userInitiated {
                status = .error("確認エラー: \(error.localizedDescription)")
            } else {
                // バックグラウンドチェック失敗時は静かに既存状態または待機へ戻す
                if let existing = availableUpdate {
                    status = .available(existing)
                } else {
                    status = .idle
                }
            }
        }
    }

    public func installAvailableUpdate(isAutomatic: Bool = false) async {
        guard let update = availableUpdate else { return }
        guard !isBusy else { return }

        guard canSelfUpdate else {
            status = .error("Applications フォルダに配置された .app から起動するとアプリ内更新できます")
            return
        }

        guard update.zipDownloadURL.scheme == "https" else {
            status = .error("安全な HTTPS ダウンロードURLではありません")
            return
        }

        status = .downloading(update.tagName)
        let targetAppURL = Bundle.main.bundleURL.standardizedFileURL
        let workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DesktopTelemetryUpdate-\(UUID().uuidString)", isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)

            // 1. .zip をダウンロード
            let zipLocalURL = workDir.appendingPathComponent(update.zipAssetName)
            let (downloadedTempURL, zipResponse) = try await URLSession.shared.download(from: update.zipDownloadURL)
            guard let zipHTTP = zipResponse as? HTTPURLResponse, (200...299).contains(zipHTTP.statusCode) else {
                throw UpdaterError.networkError("更新ファイルのダウンロードに失敗しました")
            }
            if FileManager.default.fileExists(atPath: zipLocalURL.path) {
                try FileManager.default.removeItem(at: zipLocalURL)
            }
            try FileManager.default.moveItem(at: downloadedTempURL, to: zipLocalURL)

            // 2. SHA-256 検証（SHA256SUMS.txt が添付されている場合は必須検証）
            status = .verifying(update.tagName)
            if let checksumsURL = update.checksumsURL, checksumsURL.scheme == "https" {
                let (checksumData, checksumResp) = try await URLSession.shared.data(from: checksumsURL)
                guard let csHTTP = checksumResp as? HTTPURLResponse, (200...299).contains(csHTTP.statusCode),
                      let checksumText = String(data: checksumData, encoding: .utf8),
                      let expectedHash = ReleaseMetadataParser.parseChecksum(
                          from: checksumText,
                          forAssetNamed: update.zipAssetName
                      ) else {
                    throw UpdaterError.verificationFailed("SHA256SUMS.txt の取得または解析に失敗しました")
                }

                let actualHash = try await Task.detached(priority: .userInitiated) {
                    try ReleaseMetadataParser.sha256Hex(forFileAt: zipLocalURL)
                }.value

                guard actualHash == expectedHash else {
                    throw UpdaterError.verificationFailed("SHA-256 チェックサムが一致しないため更新を中止しました")
                }
            }

            // 3. 展開＆署名検証（バックグラウンド実行）
            let extractedAppURL = try await Task.detached(priority: .userInitiated) {
                try Self.extractAndVerifyApp(zipURL: zipLocalURL, workDir: workDir)
            }.value

            // 4. 自己差し替えヘルパーを起動してアプリ終了→再起動
            status = .installing(update.tagName)
            try Self.launchReplacementHelper(
                targetAppURL: targetAppURL,
                newAppURL: extractedAppURL,
                workDir: workDir
            )

            // ヘルパー起動完了後、自分自身を終了して差し替えを引き渡す
            try? await Task.sleep(nanoseconds: 250_000_000)
            NSApp.terminate(nil)
        } catch {
            try? FileManager.default.removeItem(at: workDir)
            if isAutomatic {
                lastFailedAutoUpdateTag = update.tagName
            }
            status = .error("更新失敗: \(error.localizedDescription)")
        }
    }

    public func openReleasesPage() {
        let target = availableUpdate?.releasePageURL ?? Self.releasesPageURL
        NSWorkspace.shared.open(target)
    }

    // MARK: - Helpers (nonisolated)

    private nonisolated static func extractAndVerifyApp(zipURL: URL, workDir: URL) throws -> URL {
        let extractDir = workDir.appendingPathComponent("extracted", isDirectory: true)
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

        try runProcess(
            executable: "/usr/bin/ditto",
            arguments: ["-x", "-k", zipURL.path, extractDir.path],
            failureMessage: "更新アーカイブの展開に失敗しました"
        )

        let directApp = extractDir.appendingPathComponent("DesktopTelemetry.app")
        let appURL: URL
        if FileManager.default.fileExists(atPath: directApp.path) {
            appURL = directApp
        } else if let found = try FileManager.default
            .contentsOfDirectory(at: extractDir, includingPropertiesForKeys: nil)
            .first(where: { $0.pathExtension.lowercased() == "app" }) {
            appURL = found
        } else {
            throw UpdaterError.verificationFailed("展開ファイル内に .app バンドルが見つかりません")
        }

        try runProcess(
            executable: "/usr/bin/codesign",
            arguments: ["--verify", "--deep", "--strict", appURL.path],
            failureMessage: "新しいアプリの署名検証に失敗しました"
        )

        return appURL
    }

    private nonisolated static func launchReplacementHelper(
        targetAppURL: URL,
        newAppURL: URL,
        workDir: URL
    ) throws {
        let helperURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("dt-update-helper-\(UUID().uuidString).sh")

        let script = """
        #!/bin/sh
        set -eu
        OLD_PID="$1"
        TARGET_APP="$2"
        NEW_APP="$3"
        WORK_DIR="$4"
        SELF_SCRIPT="$5"
        BACKUP_APP="${TARGET_APP}.backup-$$"

        # 旧プロセスの終了を最大15秒待機
        COUNT=0
        while kill -0 "$OLD_PID" 2>/dev/null; do
          COUNT=$((COUNT + 1))
          if [ "$COUNT" -ge 75 ]; then
            break
          fi
          sleep 0.2
        done

        # バックアップ退避つきで安全に差し替え（失敗時はロールバック）
        if [ -d "$TARGET_APP" ]; then
          mv "$TARGET_APP" "$BACKUP_APP"
        fi

        if ! mv "$NEW_APP" "$TARGET_APP"; then
          if [ -d "$BACKUP_APP" ]; then
            mv "$BACKUP_APP" "$TARGET_APP" || true
          fi
          rm -rf "$WORK_DIR" "$SELF_SCRIPT"
          exit 1
        fi

        # 隔離属性を除去してから新バージョンを起動
        xattr -cr "$TARGET_APP" 2>/dev/null || true
        rm -rf "$BACKUP_APP" "$WORK_DIR"
        open -n "$TARGET_APP"
        rm -f "$SELF_SCRIPT"
        """

        try script.write(to: helperURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helperURL.path)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            helperURL.path,
            String(ProcessInfo.processInfo.processIdentifier),
            targetAppURL.path,
            newAppURL.path,
            workDir.path,
            helperURL.path
        ]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    private nonisolated static func runProcess(
        executable: String,
        arguments: [String],
        failureMessage: String
    ) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let stderrPipe = Pipe()
        process.standardError = stderrPipe
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            let errText = String(data: errData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if errText.isEmpty {
                throw UpdaterError.verificationFailed(failureMessage)
            }
            throw UpdaterError.verificationFailed("\(failureMessage): \(errText)")
        }
    }
}

public enum UpdaterError: Error, LocalizedError {
    case networkError(String)
    case verificationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .networkError(let msg): return msg
        case .verificationFailed(let msg): return msg
        }
    }
}
