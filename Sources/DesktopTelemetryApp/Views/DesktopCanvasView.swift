import SwiftUI

struct DesktopCanvasView: View {
    let settings: AppSettings
    let store: TelemetryStore
    let safeInsets: EdgeInsets

    var body: some View {
        GeometryReader { geo in
            let innerWidth = max(320, geo.size.width - safeInsets.leading - safeInsets.trailing)
            let innerHeight = max(240, geo.size.height - safeInsets.top - safeInsets.bottom)
            let innerSize = CGSize(width: innerWidth, height: innerHeight)
            let metrics = HUDLayoutMetrics(
                canvasSize: innerSize,
                autoScale: settings.hudAutoScale,
                manualScale: settings.hudScale
            )

            ZStack {
                // 1. 背景色レイヤー（store非依存）
                settings.backgroundColor
                    .opacity(settings.backgroundOpacity)
                    .ignoresSafeArea()

                // 2. 静的グリッド＋スキャンライン＋レティクル（store非依存・GPUテクスチャキャッシュ）
                TacticalStaticBackdropView(
                    primaryColor: settings.accent.primaryColor,
                    gridStep: metrics.gridStep,
                    canvasSize: innerSize
                )
                .equatable()
                .frame(width: innerWidth, height: innerHeight)
                .padding(.top, safeInsets.top)
                .padding(.bottom, safeInsets.bottom)
                .padding(.leading, safeInsets.leading)
                .padding(.trailing, safeInsets.trailing)
                .opacity(settings.hudOpacity)

                // 3. 2層分離HUDレイヤー（各リーフサブビューが discreteSnapshot / smoothState を個別購読）
                SFHudThemeView(
                    store: store,
                    accent: settings.accent,
                    canvasSize: innerSize,
                    autoScale: settings.hudAutoScale,
                    manualScale: settings.hudScale,
                    enableScanSweep: settings.enableScanSweep,
                    refreshInterval: settings.refreshInterval
                )
                .frame(width: innerWidth, height: innerHeight)
                .padding(.top, safeInsets.top)
                .padding(.bottom, safeInsets.bottom)
                .padding(.leading, safeInsets.leading)
                .padding(.trailing, safeInsets.trailing)
                .opacity(settings.hudOpacity)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
    }
}
