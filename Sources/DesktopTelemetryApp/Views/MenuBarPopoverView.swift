import SwiftUI
import TelemetryCore

struct MenuBarPopoverView: View {
    @Bindable var settings: AppSettings
    let store: TelemetryStore
    let launchAtLogin: LaunchAtLoginManager
    let updater: AppUpdater
    let showMenuBarRecoveryBanner: Bool
    let displaysProvider: () -> [DisplayInfo]
    let onDisplayConfigChanged: () -> Void
    let onBackdropChanged: () -> Void
    let onMenuBarDisplayChanged: () -> Void
    let onResetMenuBarIcon: () -> Void
    let onOpenMenuBarSystemSettings: () -> Void
    let onQuit: () -> Void

    private let refreshOptions: [Double] = [0.5, 1.0, 2.0, 5.0]
    private let colorPresets: [(name: String, hex: String)] = [
        ("黒", "#000000"),
        ("濃紺", "#050B14"),
        ("深緑", "#04110B"),
        ("炭灰", "#111318")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header

                if showMenuBarRecoveryBanner {
                    menuBarRecoveryBanner
                }

                Divider()

                // ライブ簡易サマリー
                HStack(spacing: 10) {
                    statPill(label: "CPU", value: String(format: "%.0f%%", store.snapshot.cpu.totalUsage))
                    statPill(label: "MEM", value: String(format: "%.0f%%", store.snapshot.memory.usagePercent))
                    statPill(label: "GPU", value: store.snapshot.gpu.available ? String(format: "%.0f%%", store.snapshot.gpu.usagePercent) : "N/A")
                }

                // 背景色 & 背景透過率
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("背景色")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        HStack(spacing: 5) {
                            ForEach(colorPresets, id: \.hex) { preset in
                                Button {
                                    settings.backgroundColorHex = preset.hex
                                    onBackdropChanged()
                                } label: {
                                    Circle()
                                        .fill(Color(hex: preset.hex) ?? .black)
                                        .frame(width: 16, height: 16)
                                        .overlay(
                                            Circle()
                                                .stroke(
                                                    settings.backgroundColorHex.uppercased() == preset.hex
                                                        ? Color.accentColor
                                                        : Color.primary.opacity(0.28),
                                                    lineWidth: settings.backgroundColorHex.uppercased() == preset.hex ? 2 : 1
                                                )
                                        )
                                }
                                .buttonStyle(.plain)
                                .help(preset.name)
                            }
                        }
                        ColorPicker("", selection: $settings.backgroundColor, supportsOpacity: false)
                            .labelsHidden()
                            .frame(width: 28)
                            .onChange(of: settings.backgroundColorHex) { _, _ in
                                onBackdropChanged()
                            }
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("背景の不透明度")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(settings.backgroundOpacity == 0 ? "完全透過 (0%)" : "\(Int(round(settings.backgroundOpacity * 100)))%")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $settings.backgroundOpacity, in: 0.0...1.0, step: 0.05)
                            .onChange(of: settings.backgroundOpacity) { _, _ in
                                onBackdropChanged()
                            }
                    }
                }

                // HUDアクセントカラー & HUD濃さ
                VStack(alignment: .leading, spacing: 6) {
                    Text("HUDカラー")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Picker("HUDカラー", selection: $settings.accent) {
                        ForEach(HUDAccent.allCases) { accent in
                            Text(accent.displayName).tag(accent)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("HUDの濃さ")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int(round(settings.hudOpacity * 100)))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.hudOpacity, in: 0.25...1.0, step: 0.05)
                }

                // HUDスケール（大画面対応）
                VStack(alignment: .leading, spacing: 5) {
                    Toggle("画面サイズに合わせてHUDを自動調整", isOn: $settings.hudAutoScale)
                        .font(.caption)

                    if !settings.hudAutoScale {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text("HUDサイズ倍率")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(String(format: "%.2fx", settings.hudScale))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $settings.hudScale, in: 0.75...1.5, step: 0.05)
                        }
                    }
                }

                // 更新間隔 & メニューバー表示 & ログイン時自動起動
                HStack {
                    Text("更新間隔")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("更新間隔", selection: $settings.refreshInterval) {
                        ForEach(refreshOptions, id: \.self) { sec in
                            Text(sec < 1 ? "\(Int(sec * 1000))ms" : "\(Int(sec))秒").tag(sec)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 90)
                }

                Toggle("滑らか補間（更新間隔を広げても自然）", isOn: $settings.enableSmoothTransition)
                    .font(.caption)

                Toggle("他アプリで隠れている間は省エネ停止", isOn: $settings.pauseWhenOccluded)
                    .font(.caption)
                    .onChange(of: settings.pauseWhenOccluded) { _, _ in
                        onDisplayConfigChanged()
                    }

                Toggle("スキャンビーム演出（GPU負荷増）", isOn: $settings.enableScanSweep)
                    .font(.caption)

                Toggle("メニューバーにCPU率を表示", isOn: $settings.showCPUInMenuBar)
                    .font(.caption)
                    .onChange(of: settings.showCPUInMenuBar) { _, _ in
                        onMenuBarDisplayChanged()
                    }

                VStack(alignment: .leading, spacing: 4) {
                    Toggle("ログイン時に自動起動", isOn: Binding(
                        get: { launchAtLogin.isEnabled },
                        set: { enabled in
                            launchAtLogin.setEnabled(enabled)
                        }
                    ))
                    .font(.caption)
                    .disabled(!launchAtLogin.isRunningFromAppBundle)

                    HStack(spacing: 6) {
                        Text(launchAtLogin.lastErrorMessage ?? launchAtLogin.statusDescription)
                            .font(.caption2)
                            .foregroundStyle(launchAtLogin.lastErrorMessage != nil ? .red : .secondary)
                            .lineLimit(2)

                        if launchAtLogin.requiresApproval {
                            Spacer()
                            Button("設定を開く") {
                                launchAtLogin.openLoginItemsSettings()
                            }
                            .font(.caption2)
                            .buttonStyle(.link)
                        }
                    }
                }

                Divider()

                // マルチディスプレイ制御
                VStack(alignment: .leading, spacing: 6) {
                    Text("表示ディスプレイ")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    let displays = displaysProvider()
                    ForEach(displays) { display in
                        Toggle(isOn: Binding(
                            get: { settings.isDisplayEnabled(display.id) },
                            set: { enabled in
                                settings.setDisplay(display.id, enabled: enabled)
                                onDisplayConfigChanged()
                            }
                        )) {
                            HStack {
                                Text(display.name)
                                    .font(.caption)
                                    .lineLimit(1)
                                if display.isMain {
                                    Text("Main")
                                        .font(.caption2)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.accentColor.opacity(0.18))
                                        .clipShape(Capsule())
                                }
                                Spacer()
                                Text(display.resolutionText)
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                }

                Divider()

                // アップデート設定 & 実行
                updateSection

                Divider()

                HStack {
                    Text("F11 / Cmd+F3 でデスクトップ確認")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("終了", action: onQuit)
                        .keyboardShortcut("q")
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 325, idealWidth: 340, maxWidth: .infinity, minHeight: 500, idealHeight: 675, maxHeight: .infinity)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("DesktopTelemetry")
                        .font(.headline)
                    Text("v\(updater.currentVersionString)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if let update = updater.availableUpdate {
                        Text("\(update.tagName) あり")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.20))
                            .foregroundStyle(Color.accentColor)
                            .clipShape(Capsule())
                    }
                }
                Text(store.isPowerSavingPaused ? "省エネ待機中（背面／スリープ）" : "SF・HUD フルスクリーン稼働中")
                    .font(.caption2)
                    .foregroundStyle(store.isPowerSavingPaused ? .orange : .secondary)
            }
            Spacer()
            Toggle("", isOn: $settings.isVisible)
                .labelsHidden()
                .toggleStyle(.switch)
                .onChange(of: settings.isVisible) { _, _ in
                    onDisplayConfigChanged()
                }
        }
    }

    private var menuBarRecoveryBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("メニューバーのアイコンが隠れている可能性があります")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)
            Text("ノッチ付きMacのスペース不足、または macOS の「システム設定 ＞ メニューバー」で非表示になっている場合があります。")
                .font(.caption2)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button("メニューバー設定を開く") {
                    onOpenMenuBarSystemSettings()
                }
                .controlSize(.small)

                Button("アイコンを再登録") {
                    onResetMenuBarIcon()
                }
                .controlSize(.small)
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.10))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.orange.opacity(0.32), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var updateSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("アップデート")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Releases") {
                    updater.openReleasesPage()
                }
                .font(.caption2)
                .buttonStyle(.link)
            }

            Picker("更新方式", selection: $settings.updateMode) {
                ForEach(UpdateMode.allCases) { mode in
                    Text(mode.shortLabel).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: settings.updateMode) { _, newValue in
                updater.handleModeChanged(newValue)
            }

            HStack(spacing: 6) {
                if updater.isBusy {
                    ProgressView()
                        .controlSize(.small)
                }
                Text(updater.statusMessage)
                    .font(.caption2)
                    .foregroundStyle(isUpdateError ? .red : .secondary)
                    .lineLimit(2)
            }

            HStack(spacing: 8) {
                if let update = updater.availableUpdate {
                    if updater.canSelfUpdate {
                        Button("\(update.tagName) に更新して再起動") {
                            Task {
                                await updater.installAvailableUpdate(isAutomatic: false)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(updater.isBusy)
                    } else {
                        Button("GitHub から取得") {
                            updater.openReleasesPage()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }

                Spacer()

                Button("今すぐ確認") {
                    Task {
                        await updater.checkForUpdates(userInitiated: true, mode: settings.updateMode)
                    }
                }
                .controlSize(.small)
                .disabled(updater.isBusy)
            }

            if settings.updateMode == .automatic && !updater.canSelfUpdate {
                Text("※自動更新には /Applications フォルダから起動する必要があります")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
    }

    private var isUpdateError: Bool {
        if case .error = updater.status {
            return true
        }
        return false
    }

    private func statPill(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
