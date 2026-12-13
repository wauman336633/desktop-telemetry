import SwiftUI

enum HUDLayoutMode: String {
    case portrait = "PORTRAIT-2C"
    case standard = "STD-3C"
    case large = "LARGE-3C"
    case ultrawide = "ULTRAWIDE-4C"
}

/// 画面サイズ・アスペクト比・ユーザー設定からHUDのスケールと密度を自動算出するメトリクス
struct HUDLayoutMetrics {
    let canvasSize: CGSize
    let mode: HUDLayoutMode
    let scale: CGFloat

    init(canvasSize: CGSize, autoScale: Bool, manualScale: Double) {
        self.canvasSize = canvasSize
        let w = max(320, canvasSize.width)
        let h = max(240, canvasSize.height)
        let aspect = w / h

        if h > w * 1.05 {
            self.mode = .portrait
        } else if w >= 2450 || (aspect >= 2.1 && w >= 1850) {
            self.mode = .ultrawide
        } else if w >= 1700 || h >= 1050 {
            self.mode = .large
        } else {
            self.mode = .standard
        }

        if autoScale {
            // 基準（1440x900）を 1.0 として、大画面で自然に文字とゲージを大きく保つ
            let baseWidthFactor: CGFloat
            switch self.mode {
            case .ultrawide:
                baseWidthFactor = w / 2250.0
            case .portrait:
                baseWidthFactor = w / 1080.0
            case .large, .standard:
                baseWidthFactor = w / 1480.0
            }
            let heightFactor = h / 900.0
            let raw = min(baseWidthFactor, heightFactor)
            self.scale = min(1.42, max(0.86, raw))
        } else {
            self.scale = CGFloat(min(1.5, max(0.75, manualScale)))
        }
    }

    func font(_ base: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: max(7.5, base * scale), weight: weight, design: .monospaced)
    }

    func pt(_ base: CGFloat) -> CGFloat {
        base * scale
    }

    var outerSpacing: CGFloat { max(8, 10 * scale) }
    var panelPadding: CGFloat { max(9, 11 * scale) }
    var panelSpacing: CGFloat { max(6, 8 * scale) }
    var ringSizePrimary: CGFloat { min(152, max(86, 102 * scale)) }
    var ringSizeSecondary: CGFloat { min(138, max(82, 94 * scale)) }
    var radarSize: CGFloat {
        switch mode {
        case .ultrawide: return min(230, max(145, 168 * scale))
        case .large: return min(200, max(136, 154 * scale))
        case .portrait: return min(180, max(126, 138 * scale))
        case .standard: return min(158, max(124, 136 * scale))
        }
    }

    var gridStep: CGFloat { max(28, round(32 * scale)) }

    var maxProcesses: Int {
        switch mode {
        case .ultrawide: return canvasSize.height >= 1200 ? 14 : 11
        case .large: return canvasSize.height >= 1200 ? 13 : 10
        case .portrait: return 12
        case .standard: return 8
        }
    }

    var maxLogLines: Int {
        switch mode {
        case .ultrawide: return canvasSize.height >= 1200 ? 16 : 12
        case .large: return canvasSize.height >= 1200 ? 15 : 12
        case .portrait: return 11
        case .standard: return 10
        }
    }

    var isWideDetail: Bool {
        mode == .large || mode == .ultrawide
    }
}
