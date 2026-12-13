import SwiftUI
import TelemetryCore

/// 45度面取り（Chamfered Cut Corner）戦術パネル用シェイプ（fill/stroke専用・clipShape不使用）
struct ChamferedRectangle: Shape {
    let cut: CGFloat

    init(cut: CGFloat = 10) {
        self.cut = cut
    }

    func path(in rect: CGRect) -> Path {
        let c = min(cut, min(rect.width, rect.height) * 0.25)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + c, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - c, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + c))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - c))
        p.addLine(to: CGPoint(x: rect.maxX - c, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + c, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - c))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + c))
        p.closeSubpath()
        return p
    }
}

/// 静的背景（方眼グリッド＋スキャンライン＋中央レティクル）を1枚のGPUテクスチャへキャッシュ
struct TacticalStaticBackdropView: View, Equatable {
    let primaryColor: Color
    let gridStep: CGFloat
    let canvasSize: CGSize

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.primaryColor == rhs.primaryColor &&
        lhs.gridStep == rhs.gridStep &&
        lhs.canvasSize == rhs.canvasSize
    }

    var body: some View {
        Canvas(opaque: false, colorMode: .linear, rendersAsynchronously: true) { context, size in
            let step = max(24, gridStep)
            var gridPath = Path()
            var x: CGFloat = 0
            while x <= size.width {
                gridPath.move(to: CGPoint(x: x, y: 0))
                gridPath.addLine(to: CGPoint(x: x, y: size.height))
                x += step
            }
            var y: CGFloat = 0
            while y <= size.height {
                gridPath.move(to: CGPoint(x: 0, y: y))
                gridPath.addLine(to: CGPoint(x: size.width, y: y))
                y += step
            }
            context.stroke(gridPath, with: .color(primaryColor.opacity(0.055)), lineWidth: 0.7)

            // スキャンライン（6pxおき極薄・初回のみ描画キャッシュ）
            var scanPath = Path()
            var sy: CGFloat = 0
            while sy <= size.height {
                scanPath.move(to: CGPoint(x: 0, y: sy))
                scanPath.addLine(to: CGPoint(x: size.width, y: sy))
                sy += 6
            }
            context.stroke(scanPath, with: .color(Color.black.opacity(0.14)), lineWidth: 1)

            // 中央の極薄レティクル円＋十字クロスヘア
            let cx = size.width / 2
            let cy = size.height / 2
            let r = min(size.width, size.height) * 0.27
            let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
            context.stroke(Path(ellipseIn: rect), with: .color(primaryColor.opacity(0.055)), style: StrokeStyle(lineWidth: 1, dash: [6, 8]))

            var cross = Path()
            cross.move(to: CGPoint(x: cx - r * 1.15, y: cy))
            cross.addLine(to: CGPoint(x: cx + r * 1.15, y: cy))
            cross.move(to: CGPoint(x: cx, y: cy - r * 1.15))
            cross.addLine(to: CGPoint(x: cx, y: cy + r * 1.15))
            context.stroke(cross, with: .color(primaryColor.opacity(0.038)), style: StrokeStyle(lineWidth: 0.8, dash: [4, 10]))
        }
        .drawingGroup()
        .allowsHitTesting(false)
    }
}

/// 面取りパネルの外枠＋四隅アクセントを1つのCanvasで描画（オフスクリーンマスク不使用）
struct ChamferedPanelChrome: View, Equatable {
    let fillColor: Color
    let borderColor: Color
    let bracketColor: Color
    let cut: CGFloat
    let arm: CGFloat
    let borderWidth: CGFloat

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.fillColor == rhs.fillColor &&
        lhs.borderColor == rhs.borderColor &&
        lhs.bracketColor == rhs.bracketColor &&
        lhs.cut == rhs.cut &&
        lhs.arm == rhs.arm &&
        lhs.borderWidth == rhs.borderWidth
    }

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let c = min(cut, min(size.width, size.height) * 0.25)
            let a = min(arm, min(size.width, size.height) * 0.25)

            let framePath = ChamferedRectangle(cut: c).path(in: rect.insetBy(dx: 0.5, dy: 0.5))
            context.fill(framePath, with: .color(fillColor))
            context.stroke(framePath, with: .color(borderColor), lineWidth: borderWidth)

            var brackets = Path()
            let w = size.width
            let h = size.height

            // Top-Left
            brackets.move(to: CGPoint(x: 0.5, y: c + a))
            brackets.addLine(to: CGPoint(x: 0.5, y: c))
            brackets.addLine(to: CGPoint(x: c, y: 0.5))
            brackets.addLine(to: CGPoint(x: c + a, y: 0.5))

            // Top-Right
            brackets.move(to: CGPoint(x: w - c - a, y: 0.5))
            brackets.addLine(to: CGPoint(x: w - c, y: 0.5))
            brackets.addLine(to: CGPoint(x: w - 0.5, y: c))
            brackets.addLine(to: CGPoint(x: w - 0.5, y: c + a))

            // Bottom-Right
            brackets.move(to: CGPoint(x: w - 0.5, y: h - c - a))
            brackets.addLine(to: CGPoint(x: w - 0.5, y: h - c))
            brackets.addLine(to: CGPoint(x: w - c, y: h - 0.5))
            brackets.addLine(to: CGPoint(x: w - c - a, y: h - 0.5))

            // Bottom-Left
            brackets.move(to: CGPoint(x: c + a, y: h - 0.5))
            brackets.addLine(to: CGPoint(x: c, y: h - 0.5))
            brackets.addLine(to: CGPoint(x: 0.5, y: h - c))
            brackets.addLine(to: CGPoint(x: 0.5, y: h - c - a))

            context.stroke(brackets, with: .color(bracketColor), lineWidth: 1.5)
        }
        .allowsHitTesting(false)
    }
}

/// 6軸システムバランス・戦術レーダーチャート（全要素を単一Canvasに統合・ゼロシャドウ）
struct TacticalRadarAxis: Identifiable {
    let id: String
    let label: String
    let value: Double // 0...100
    let color: Color
}

/// レーダーの純粋ベクター描画Canvas（ラベルは親の離散レイヤーに分離して毎フレームのText再評価をゼロ化）
struct TacticalRadarCanvas: View {
    let axes: [TacticalRadarAxis]
    let primaryColor: Color
    let secondaryColor: Color
    let phaseAngle: Double
    let scale: CGFloat

    var body: some View {
        Canvas { context, size in
            drawRadar(in: context, size: size)
        }
    }

    private func drawRadar(in context: GraphicsContext, size: CGSize) {
        let count = max(3, axes.count)
        let cw = size.width
        let ch = size.height
        let c = CGPoint(x: cw / 2, y: ch / 2)
        let rBase: CGFloat = max(24, min(cw, ch) * 0.34)
        let levels: [CGFloat] = [0.33, 0.66, 1.0]

        for level in levels {
            var poly = Path()
            for i in 0..<count {
                let angle = (Double(i) / Double(count)) * 2.0 * .pi - .pi / 2
                let r = rBase * level
                let pt = CGPoint(x: c.x + CGFloat(cos(angle)) * r, y: c.y + CGFloat(sin(angle)) * r)
                if i == 0 { poly.move(to: pt) } else { poly.addLine(to: pt) }
            }
            poly.closeSubpath()
            let opacity: Double = level == 1.0 ? 0.36 : 0.16
            let lineWidth: CGFloat = level == 1.0 ? 1.0 : 0.7
            let dash: [CGFloat] = level == 1.0 ? [] : [3, 3]
            context.stroke(
                poly,
                with: .color(primaryColor.opacity(opacity)),
                style: StrokeStyle(lineWidth: lineWidth, dash: dash)
            )
        }

        var spokes = Path()
        for i in 0..<count {
            let angle = (Double(i) / Double(count)) * 2.0 * .pi - .pi / 2
            let pt = CGPoint(x: c.x + CGFloat(cos(angle)) * rBase, y: c.y + CGFloat(sin(angle)) * rBase)
            spokes.move(to: c)
            spokes.addLine(to: pt)
        }
        context.stroke(spokes, with: .color(primaryColor.opacity(0.18)), lineWidth: 0.7)

        let outerR = rBase + 6 * scale
        let outerRect = CGRect(x: c.x - outerR, y: c.y - outerR, width: outerR * 2, height: outerR * 2)
        context.stroke(
            Path(ellipseIn: outerRect),
            with: .color(primaryColor.opacity(0.18)),
            style: StrokeStyle(lineWidth: 0.8, dash: [4, 5])
        )

        let sweepRad = (phaseAngle * .pi / 180.0) - .pi / 2
        var sweep = Path()
        sweep.move(to: c)
        sweep.addArc(
            center: c,
            radius: rBase,
            startAngle: .radians(sweepRad - 0.52),
            endAngle: .radians(sweepRad),
            clockwise: false
        )
        sweep.closeSubpath()
        context.fill(sweep, with: .color(secondaryColor.opacity(0.13)))

        var beam = Path()
        beam.move(to: c)
        beam.addLine(to: CGPoint(x: c.x + CGFloat(cos(sweepRad)) * rBase, y: c.y + CGFloat(sin(sweepRad)) * rBase))
        context.stroke(beam, with: .color(secondaryColor.opacity(0.62)), lineWidth: 1.1)

        var dataPoly = Path()
        var vertices: [(CGPoint, Color)] = []
        for (i, axis) in axes.enumerated() {
            let angle = (Double(i) / Double(count)) * 2.0 * .pi - .pi / 2
            let norm = CGFloat(min(1.0, max(0.08, axis.value / 100.0)))
            let r = rBase * norm
            let pt = CGPoint(x: c.x + CGFloat(cos(angle)) * r, y: c.y + CGFloat(sin(angle)) * r)
            vertices.append((pt, axis.color))
            if i == 0 { dataPoly.move(to: pt) } else { dataPoly.addLine(to: pt) }
        }
        dataPoly.closeSubpath()

        context.fill(dataPoly, with: .color(primaryColor.opacity(0.20)))
        context.stroke(dataPoly, with: .color(primaryColor.opacity(0.26)), lineWidth: 4.0)
        context.stroke(dataPoly, with: .color(primaryColor.opacity(0.95)), lineWidth: 1.6)

        for (pt, col) in vertices {
            let dotRect = CGRect(x: pt.x - 2.5, y: pt.y - 2.5, width: 5, height: 5)
            context.fill(Path(ellipseIn: dotRect), with: .color(col))
        }
    }
}

/// レーダー外周ラベル専用（離散レイヤー側で1サンプル1回だけ更新）
struct TacticalRadarLabelsOverlay: View {
    let axes: [TacticalRadarAxis]
    let scale: CGFloat

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let center = CGPoint(x: w / 2, y: h / 2)
            let radius = max(24, min(w, h) * 0.34)
            let count = max(3, axes.count)
            let labelR = radius + max(18, 22 * scale)

            ZStack {
                ForEach(Array(axes.enumerated()), id: \.element.id) { i, axis in
                    let angle = (Double(i) / Double(count)) * 2.0 * .pi - .pi / 2
                    let lx = center.x + cos(angle) * labelR
                    let ly = center.y + sin(angle) * labelR

                    VStack(spacing: 0) {
                        Text(axis.label)
                            .font(.system(size: max(7.5, 8.2 * scale), weight: .bold, design: .monospaced))
                            .foregroundStyle(axis.color.opacity(0.92))
                        Text(String(format: "%02.0f%%", min(100, max(0, axis.value))))
                            .font(.system(size: max(7.0, 7.6 * scale), weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(Color.white.opacity(0.76))
                    }
                    .position(x: lx, y: ly)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// 画面全体をゆっくり掃引する任意スキャンビーム（デフォルトOFF）
struct TacticalScanSweepOverlay: View {
    let color: Color
    let progress: Double // 0...1

    var body: some View {
        GeometryReader { geo in
            let y = geo.size.height * CGFloat(progress)
            LinearGradient(
                colors: [
                    color.opacity(0.0),
                    color.opacity(0.045),
                    color.opacity(0.11),
                    color.opacity(0.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 54)
            .offset(y: y - 27)
        }
        .clipped()
        .allowsHitTesting(false)
    }
}

/// リングゲージの純粋Canvas部分のみ（テキスト類を親の離散レイヤーへ完全分離）
struct TacticalRingArcCanvas: View {
    let percent: Double
    let accentColor: Color
    let phaseAngle: Double
    let size: CGFloat

    var body: some View {
        Canvas { context, canvasSize in
            drawRing(in: context, canvasSize: canvasSize)
        }
        .frame(width: size, height: size)
    }

    private func drawRing(in context: GraphicsContext, canvasSize: CGSize) {
        let clamped = min(100.0, max(0.0, percent))
        let strokeW: CGFloat = max(4.5, size * 0.055)
        let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
        let outerR = min(canvasSize.width, canvasSize.height) / 2 - 1

        var activeMajor = Path()
        var activeMinor = Path()
        var idleMajor = Path()
        var idleMinor = Path()

        let majorLen: CGFloat = max(5.0, size * 0.055)
        let minorLen: CGFloat = max(2.5, size * 0.028)

        for i in 0..<60 {
            let angle = (Double(i) / 60.0) * 2.0 * .pi - .pi / 2
            let cosA = CGFloat(cos(angle))
            let sinA = CGFloat(sin(angle))
            let isMajor = i % 5 == 0
            let len: CGFloat = isMajor ? majorLen : minorLen
            let innerTickR = outerR - len
            let p1 = CGPoint(x: center.x + cosA * innerTickR, y: center.y + sinA * innerTickR)
            let p2 = CGPoint(x: center.x + cosA * outerR, y: center.y + sinA * outerR)
            let isActive = (Double(i) / 60.0 * 100.0) <= clamped

            if isActive {
                if isMajor { activeMajor.move(to: p1); activeMajor.addLine(to: p2) }
                else { activeMinor.move(to: p1); activeMinor.addLine(to: p2) }
            } else {
                if isMajor { idleMajor.move(to: p1); idleMajor.addLine(to: p2) }
                else { idleMinor.move(to: p1); idleMinor.addLine(to: p2) }
            }
        }

        context.stroke(idleMinor, with: .color(accentColor.opacity(0.12)), lineWidth: 0.8)
        context.stroke(idleMajor, with: .color(accentColor.opacity(0.25)), lineWidth: 1.2)
        context.stroke(activeMinor, with: .color(accentColor.opacity(0.58)), lineWidth: 0.8)
        context.stroke(activeMajor, with: .color(accentColor.opacity(0.92)), lineWidth: 1.25)

        let dashR = size * 0.425
        var dashRing = Path()
        dashRing.addArc(
            center: center,
            radius: dashR,
            startAngle: .degrees(phaseAngle),
            endAngle: .degrees(phaseAngle + 360),
            clockwise: false
        )
        context.stroke(dashRing, with: .color(accentColor.opacity(0.26)), style: StrokeStyle(lineWidth: 0.9, dash: [4, 5]))

        let trackR = size * 0.375
        let trackRect = CGRect(x: center.x - trackR, y: center.y - trackR, width: trackR * 2, height: trackR * 2)
        context.stroke(Path(ellipseIn: trackRect), with: .color(accentColor.opacity(0.14)), lineWidth: strokeW)

        if clamped > 0.2 {
            var arc = Path()
            arc.addArc(
                center: center,
                radius: trackR,
                startAngle: .degrees(-90),
                endAngle: .degrees(-90 + 360.0 * (clamped / 100.0)),
                clockwise: false
            )
            context.stroke(arc, with: .color(accentColor.opacity(0.22)), style: StrokeStyle(lineWidth: strokeW + 3.5, lineCap: .butt))
            context.stroke(arc, with: .color(accentColor), style: StrokeStyle(lineWidth: strokeW, lineCap: .butt))
        }

        let innerR = size * 0.305
        var innerRing = Path()
        innerRing.addArc(
            center: center,
            radius: innerR,
            startAngle: .degrees(-phaseAngle * 0.6),
            endAngle: .degrees(-phaseAngle * 0.6 + 360),
            clockwise: false
        )
        context.stroke(innerRing, with: .color(accentColor.opacity(0.22)), style: StrokeStyle(lineWidth: 0.8, dash: [2, 3]))
    }
}

/// オシロスコープの純粋波形Canvasのみ（61点スライドウィンドウによる段差ゼロ水平スクロール対応）
struct OscilloscopeWaveformCanvas: View {
    let primary: [Double]
    let secondary: [Double]?
    let primaryColor: Color
    let secondaryColor: Color
    let gridColor: Color
    let scrollProgress: Double
    let isSlidingWindow: Bool

    init(
        primary: [Double],
        secondary: [Double]? = nil,
        primaryColor: Color,
        secondaryColor: Color,
        gridColor: Color,
        scrollProgress: Double = 0.0,
        isSlidingWindow: Bool = false
    ) {
        self.primary = primary
        self.secondary = secondary
        self.primaryColor = primaryColor
        self.secondaryColor = secondaryColor
        self.gridColor = gridColor
        self.scrollProgress = scrollProgress
        self.isSlidingWindow = isSlidingWindow
    }

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 4, h > 4 else { return }

            context.clip(to: Path(CGRect(origin: .zero, size: size)))

            var gridPath = Path()
            for row in 1..<4 {
                let y = h * CGFloat(row) / 4.0
                gridPath.move(to: CGPoint(x: 0, y: y))
                gridPath.addLine(to: CGPoint(x: w, y: y))
            }
            let cols = 8
            for col in 1..<cols {
                let x = w * CGFloat(col) / CGFloat(cols)
                gridPath.move(to: CGPoint(x: x, y: 0))
                gridPath.addLine(to: CGPoint(x: x, y: h))
            }
            context.stroke(gridPath, with: .color(gridColor), style: StrokeStyle(lineWidth: 0.6, dash: [2, 3]))

            var midPath = Path()
            midPath.move(to: CGPoint(x: 0, y: h * 0.5))
            midPath.addLine(to: CGPoint(x: w, y: h * 0.5))
            context.stroke(midPath, with: .color(primaryColor.opacity(0.18)), style: StrokeStyle(lineWidth: 0.7, dash: [5, 4]))

            if let secondary, secondary.count >= 2 {
                let isSliding2 = isSlidingWindow && secondary.count >= 5
                let pts2 = points(for: secondary, width: w, height: h, sliding: isSliding2)
                let area2 = areaPath(pts2, height: h)
                context.fill(
                    area2,
                    with: .linearGradient(
                        Gradient(colors: [secondaryColor.opacity(0.14), secondaryColor.opacity(0.01)]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: 0, y: h)
                    )
                )
                context.stroke(
                    linePath(pts2),
                    with: .color(secondaryColor.opacity(0.9)),
                    style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)
                )
                if let tip2 = rightEdgeTip(for: secondary, width: w, height: h, sliding: isSliding2) {
                    context.fill(
                        Path(ellipseIn: CGRect(x: tip2.x - 2.2, y: tip2.y - 2.2, width: 4.4, height: 4.4)),
                        with: .color(secondaryColor)
                    )
                }
            }

            if primary.count >= 2 {
                let isSliding1 = isSlidingWindow && primary.count >= 5
                let pts1 = points(for: primary, width: w, height: h, sliding: isSliding1)
                let area1 = areaPath(pts1, height: h)
                context.fill(
                    area1,
                    with: .linearGradient(
                        Gradient(colors: [primaryColor.opacity(0.28), primaryColor.opacity(0.02)]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: 0, y: h)
                    )
                )
                let line1 = linePath(pts1)
                context.stroke(
                    line1,
                    with: .color(primaryColor.opacity(0.22)),
                    style: StrokeStyle(lineWidth: 4.2, lineCap: .round, lineJoin: .round)
                )
                context.stroke(
                    line1,
                    with: .color(primaryColor),
                    style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)
                )

                if let tip = rightEdgeTip(for: primary, width: w, height: h, sliding: isSliding1) {
                    var guide = Path()
                    guide.move(to: CGPoint(x: 0, y: tip.y))
                    guide.addLine(to: CGPoint(x: w, y: tip.y))
                    context.stroke(guide, with: .color(primaryColor.opacity(0.18)), style: StrokeStyle(lineWidth: 0.7, dash: [2, 4]))

                    context.fill(
                        Path(ellipseIn: CGRect(x: tip.x - 4.5, y: tip.y - 4.5, width: 9, height: 9)),
                        with: .color(primaryColor.opacity(0.28))
                    )
                    context.fill(
                        Path(ellipseIn: CGRect(x: tip.x - 2.5, y: tip.y - 2.5, width: 5, height: 5)),
                        with: .color(primaryColor)
                    )
                }
            }
        }
    }

    private func yForValue(_ val: Double, height: CGFloat) -> CGFloat {
        let clamped = min(100, max(0, val))
        return height - (CGFloat(clamped) / 100.0) * max(4, height - 6) - 3
    }

    private func points(for values: [Double], width: CGFloat, height: CGFloat, sliding: Bool) -> [CGPoint] {
        guard values.count >= 2, width > 0, height > 0 else { return [] }
        if sliding {
            // values は N+1 点（前回N点 + 新値1点）。画面幅は N-1 区間と完全一致し、-scrollProgress * step だけ左へ連続平行移動
            let visibleIntervals = CGFloat(max(1, values.count - 2))
            let step = width / visibleIntervals
            let shift = CGFloat(scrollProgress) * step
            return values.enumerated().map { idx, val in
                let x = CGFloat(idx) * step - shift
                return CGPoint(x: x, y: yForValue(val, height: height))
            }
        } else {
            let step = width / CGFloat(values.count - 1)
            return values.enumerated().map { idx, val in
                CGPoint(x: CGFloat(idx) * step, y: yForValue(val, height: height))
            }
        }
    }

    private func rightEdgeTip(for values: [Double], width: CGFloat, height: CGFloat, sliding: Bool) -> CGPoint? {
        guard values.count >= 2 else { return nil }
        if sliding {
            let a = values[values.count - 2]
            let b = values[values.count - 1]
            let val = a + (b - a) * scrollProgress
            return CGPoint(x: width - 2, y: yForValue(val, height: height))
        } else if let last = values.last {
            return CGPoint(x: width - 2, y: yForValue(last, height: height))
        }
        return nil
    }

    private func linePath(_ pts: [CGPoint]) -> Path {
        Path { path in
            guard let first = pts.first else { return }
            path.move(to: first)
            guard pts.count > 2 else {
                for pt in pts.dropFirst() { path.addLine(to: pt) }
                return
            }
            for i in 1..<(pts.count - 1) {
                let mid = CGPoint(
                    x: (pts[i].x + pts[i + 1].x) * 0.5,
                    y: (pts[i].y + pts[i + 1].y) * 0.5
                )
                path.addQuadCurve(to: mid, control: pts[i])
            }
            if let last = pts.last {
                path.addLine(to: last)
            }
        }
    }

    private func areaPath(_ pts: [CGPoint], height: CGFloat) -> Path {
        Path { path in
            guard let first = pts.first, let last = pts.last else { return }
            path.move(to: CGPoint(x: first.x, y: height))
            path.addLine(to: first)
            if pts.count > 2 {
                for i in 1..<(pts.count - 1) {
                    let mid = CGPoint(
                        x: (pts[i].x + pts[i + 1].x) * 0.5,
                        y: (pts[i].y + pts[i + 1].y) * 0.5
                    )
                    path.addQuadCurve(to: mid, control: pts[i])
                }
            }
            path.addLine(to: last)
            path.addLine(to: CGPoint(x: last.x, y: height))
            path.closeSubpath()
        }
    }
}

/// コアLEDマトリクスの純粋矩形Canvas部分のみ（数値とE/Pラベルは親の離散レイヤーに分離）
struct CoreMatrixLEDStripCanvas: View {
    let sliceUsages: [Double]
    let startIndex: Int
    let colsPerRow: Int
    let segments: Int
    let segH: CGFloat
    let segGap: CGFloat
    let colGap: CGFloat
    let hasPETopology: Bool
    let efficiencyCoreCount: Int
    let accentColor: Color
    let efficiencyColor: Color
    let warnColor: Color
    let critColor: Color

    var body: some View {
        let barHeight = CGFloat(segments) * segH + CGFloat(segments - 1) * segGap
        Canvas { context, size in
            let colCount = max(1, colsPerRow)
            let colW = max(4, (size.width - colGap * CGFloat(colCount - 1)) / CGFloat(colCount))

            var idlePPath = Path()
            var idleEPath = Path()
            var normPPath = Path()
            var normEPath = Path()
            var warnPath = Path()
            var critPath = Path()
            var partialRects: [(CGRect, Color, Double)] = []

            let warnThreshold = max(1, Int(Double(segments) * 0.62))
            let critThreshold = max(2, Int(Double(segments) * 0.82))

            for (offset, rawUsage) in sliceUsages.enumerated() {
                let idx = startIndex + offset
                let clamped = min(100, max(0, rawUsage))
                let exactLit = (clamped / 100.0) * Double(segments)
                let fullLit = Int(floor(exactLit))
                let frac = exactLit - Double(fullLit)
                let x = CGFloat(offset) * (colW + colGap)
                let isEfficiencyCore = hasPETopology && idx < efficiencyCoreCount

                for seg in 0..<segments {
                    let rowFromTop = (segments - 1) - seg
                    let y = CGFloat(rowFromTop) * (segH + segGap)
                    let rect = CGRect(x: x, y: y, width: colW, height: segH)
                    if seg > fullLit || (seg == fullLit && frac <= 0.04) {
                        if isEfficiencyCore { idleEPath.addRect(rect) } else { idlePPath.addRect(rect) }
                    } else if seg == fullLit {
                        // 先端1マスだけ小数部の明るさでソフト点灯（パキッと跳ねる離散感を解消）
                        if isEfficiencyCore { idleEPath.addRect(rect) } else { idlePPath.addRect(rect) }
                        let segCol: Color = seg >= critThreshold ? critColor : (seg >= warnThreshold ? warnColor : (isEfficiencyCore ? efficiencyColor : accentColor))
                        partialRects.append((rect, segCol, frac))
                    } else if seg >= critThreshold {
                        critPath.addRect(rect)
                    } else if seg >= warnThreshold {
                        warnPath.addRect(rect)
                    } else {
                        if isEfficiencyCore { normEPath.addRect(rect) } else { normPPath.addRect(rect) }
                    }
                }
            }

            context.fill(idlePPath, with: .color(accentColor.opacity(0.09)))
            context.fill(idleEPath, with: .color(efficiencyColor.opacity(0.09)))
            context.fill(normPPath, with: .color(accentColor))
            context.fill(normEPath, with: .color(efficiencyColor))
            context.fill(warnPath, with: .color(warnColor))
            context.fill(critPath, with: .color(critColor))
            for (rect, col, alpha) in partialRects {
                context.fill(Path(rect), with: .color(col.opacity(alpha)))
            }
        }
        .frame(height: barHeight)
    }
}

/// CPU User / System / Idle 比率を単一Canvasで可視化する3層スプリット帯ゲージ
struct CPUSplitGaugeBar: View {
    let userPercent: Double
    let systemPercent: Double
    let userColor: Color
    let systemColor: Color
    let idleColor: Color
    let height: CGFloat

    init(
        userPercent: Double,
        systemPercent: Double,
        userColor: Color,
        systemColor: Color,
        idleColor: Color,
        height: CGFloat = 6
    ) {
        self.userPercent = userPercent
        self.systemPercent = systemPercent
        self.userColor = userColor
        self.systemColor = systemColor
        self.idleColor = idleColor
        self.height = height
    }

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let userRatio = min(1, max(0, userPercent / 100.0))
            let sysRatio = min(1 - userRatio, max(0, systemPercent / 100.0))
            let uw = w * userRatio
            let sw = w * sysRatio

            context.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)), with: .color(idleColor))
            if uw > 0.5 {
                context.fill(Path(CGRect(x: 0, y: 0, width: uw, height: h)), with: .color(userColor))
            }
            if sw > 0.5 {
                context.fill(Path(CGRect(x: uw + 1, y: 0, width: max(0, sw - 1), height: h)), with: .color(systemColor))
            }
            context.stroke(Path(CGRect(origin: .zero, size: size).insetBy(dx: 0.35, dy: 0.35)), with: .color(userColor.opacity(0.28)), lineWidth: 0.7)
        }
        .frame(height: height)
    }
}

/// Memory Active / Wired / Compressed / Free を単一Canvasで可視化する4層スプリット帯ゲージ
struct MemorySplitGaugeBar: View {
    let activeRatio: Double
    let wiredRatio: Double
    let compressedRatio: Double
    let activeColor: Color
    let wiredColor: Color
    let compressedColor: Color
    let freeColor: Color
    let height: CGFloat

    init(
        activeRatio: Double,
        wiredRatio: Double,
        compressedRatio: Double,
        activeColor: Color,
        wiredColor: Color,
        compressedColor: Color,
        freeColor: Color,
        height: CGFloat = 6
    ) {
        self.activeRatio = activeRatio
        self.wiredRatio = wiredRatio
        self.compressedRatio = compressedRatio
        self.activeColor = activeColor
        self.wiredColor = wiredColor
        self.compressedColor = compressedColor
        self.freeColor = freeColor
        self.height = height
    }

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let a = min(1, max(0, activeRatio))
            let wi = min(1 - a, max(0, wiredRatio))
            let c = min(1 - a - wi, max(0, compressedRatio))

            let aw = w * a
            let wiw = w * wi
            let cw = w * c

            context.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)), with: .color(freeColor))
            if aw > 0.5 {
                context.fill(Path(CGRect(x: 0, y: 0, width: aw, height: h)), with: .color(activeColor))
            }
            if wiw > 0.5 {
                context.fill(Path(CGRect(x: aw + 1, y: 0, width: max(0, wiw - 1), height: h)), with: .color(wiredColor))
            }
            if cw > 0.5 {
                context.fill(Path(CGRect(x: aw + wiw + 1, y: 0, width: max(0, cw - 1), height: h)), with: .color(compressedColor))
            }
            context.stroke(Path(CGRect(origin: .zero, size: size).insetBy(dx: 0.35, dy: 0.35)), with: .color(activeColor.opacity(0.28)), lineWidth: 0.7)
        }
        .frame(height: height)
    }
}

/// 64セル（16×4）メモリブロック配列マトリクス（単一Canvas一括描画）
struct MemoryBlockMatrixView: View {
    let activeRatio: Double
    let wiredRatio: Double
    let compressedRatio: Double
    let activeColor: Color
    let wiredColor: Color
    let compressedColor: Color
    let cellHeight: CGFloat

    private let totalCells = 64
    private let columns = 16
    private let rows = 4

    init(
        activeRatio: Double,
        wiredRatio: Double,
        compressedRatio: Double,
        activeColor: Color,
        wiredColor: Color,
        compressedColor: Color,
        cellHeight: CGFloat = 9
    ) {
        self.activeRatio = activeRatio
        self.wiredRatio = wiredRatio
        self.compressedRatio = compressedRatio
        self.activeColor = activeColor
        self.wiredColor = wiredColor
        self.compressedColor = compressedColor
        self.cellHeight = cellHeight
    }

    var body: some View {
        let gap: CGFloat = 3
        let totalH = CGFloat(rows) * cellHeight + CGFloat(rows - 1) * gap

        Canvas { context, size in
            let activeCells = Int(round(min(1, max(0, activeRatio)) * Double(totalCells)))
            let wiredCells = Int(round(min(1, max(0, wiredRatio)) * Double(totalCells)))
            let compCells = Int(round(min(1, max(0, compressedRatio)) * Double(totalCells)))

            let cellW = max(2, (size.width - gap * CGFloat(columns - 1)) / CGFloat(columns))

            var actPath = Path()
            var wirPath = Path()
            var cmpPath = Path()
            var freePath = Path()

            for idx in 0..<totalCells {
                let row = idx / columns
                let col = idx % columns
                let rect = CGRect(
                    x: CGFloat(col) * (cellW + gap),
                    y: CGFloat(row) * (cellHeight + gap),
                    width: cellW,
                    height: cellHeight
                )
                let rounded = Path(roundedRect: rect, cornerRadius: 1.5)
                if idx < activeCells {
                    actPath.addPath(rounded)
                } else if idx < activeCells + wiredCells {
                    wirPath.addPath(rounded)
                } else if idx < activeCells + wiredCells + compCells {
                    cmpPath.addPath(rounded)
                } else {
                    freePath.addPath(rounded)
                }
            }

            context.fill(freePath, with: .color(activeColor.opacity(0.10)))
            context.fill(actPath, with: .color(activeColor))
            context.fill(wirPath, with: .color(wiredColor))
            context.fill(cmpPath, with: .color(compressedColor))
        }
        .frame(height: totalH)
    }
}

/// LED セグメントバー（単一Canvas一括描画）
struct SegmentedHorizontalBar: View {
    let percent: Double
    let segments: Int
    let activeColor: Color
    let warnColor: Color
    let barHeight: CGFloat

    init(
        percent: Double,
        segments: Int = 20,
        activeColor: Color,
        warnColor: Color = Color(red: 1.0, green: 0.30, blue: 0.42),
        barHeight: CGFloat = 8
    ) {
        self.percent = min(100, max(0, percent))
        self.segments = max(1, segments)
        self.activeColor = activeColor
        self.warnColor = warnColor
        self.barHeight = barHeight
    }

    var body: some View {
        Canvas { context, size in
            let gap: CGFloat = 1.5
            let segW = max(1.5, (size.width - gap * CGFloat(segments - 1)) / CGFloat(segments))
            let exactLit = (percent / 100.0) * Double(segments)
            let fullLit = Int(floor(exactLit))
            let frac = exactLit - Double(fullLit)

            var idlePath = Path()
            var actPath = Path()
            var warnPath = Path()
            var partialRect: (CGRect, Color, Double)?

            for idx in 0..<segments {
                let rect = CGRect(x: CGFloat(idx) * (segW + gap), y: 0, width: segW, height: size.height)
                let isWarn = Double(idx) / Double(segments) > 0.8
                if idx > fullLit || (idx == fullLit && frac <= 0.04) {
                    idlePath.addRect(rect)
                } else if idx == fullLit {
                    idlePath.addRect(rect)
                    partialRect = (rect, isWarn ? warnColor : activeColor, frac)
                } else if isWarn {
                    warnPath.addRect(rect)
                } else {
                    actPath.addRect(rect)
                }
            }

            context.fill(idlePath, with: .color(activeColor.opacity(0.12)))
            context.fill(actPath, with: .color(activeColor))
            context.fill(warnPath, with: .color(warnColor))
            if let (rect, col, alpha) = partialRect {
                context.fill(Path(rect), with: .color(col.opacity(alpha)))
            }
        }
        .frame(height: barHeight)
    }
}

/// 画面左右端の戦術スケールルーラー（単一Canvas一括描画・ゼロシャドウ・ゼロアニメ）
struct VerticalTacticalRuler: View {
    let valuePercent: Double
    let accentColor: Color
    let isLeft: Bool
    let label: String

    init(valuePercent: Double, accentColor: Color, isLeft: Bool, label: String = "") {
        self.valuePercent = valuePercent
        self.accentColor = accentColor
        self.isLeft = isLeft
        self.label = label
    }

    var body: some View {
        Canvas { context, size in
            let tickCount = 40
            var path = Path()
            for i in 0...tickCount {
                let y = size.height * CGFloat(i) / CGFloat(tickCount)
                let isMajor = i % 5 == 0
                let len: CGFloat = isMajor ? 10 : 5
                if isLeft {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: len, y: y))
                } else {
                    path.move(to: CGPoint(x: size.width, y: y))
                    path.addLine(to: CGPoint(x: size.width - len, y: y))
                }
            }
            context.stroke(path, with: .color(accentColor.opacity(0.32)), lineWidth: 0.8)

            // ライブポインタ
            let clamped = min(100, max(0, valuePercent))
            let py = max(6, min(size.height - 6, size.height * (1.0 - CGFloat(clamped) / 100.0)))
            let px: CGFloat = isLeft ? 0 : size.width - 15
            context.fill(Path(CGRect(x: px, y: py - 2.2, width: 15, height: 4.4)), with: .color(accentColor.opacity(0.28)))
            context.fill(Path(CGRect(x: px, y: py - 1.1, width: 15, height: 2.2)), with: .color(accentColor))
        }
        .frame(width: 16)
    }
}

/// 12系統のサブシステムLEDステータスインジケーターバンク（単一Canvas一括描画）
struct SubsystemLEDBankView: View {
    let indicators: [SubsystemIndicator]
    let primaryColor: Color
    let secondaryColor: Color
    let amberColor: Color
    let crimsonColor: Color
    let scale: CGFloat

    var body: some View {
        let count = max(1, indicators.count)
        let h = max(15, 17 * scale)
        Canvas { context, size in
            let gap = max(3.0, 4.0 * scale)
            let cellW = max(24, (size.width - gap * CGFloat(count - 1)) / CGFloat(count))
            let font = Font.system(size: max(6.8, 7.6 * scale), weight: .bold, design: .monospaced)

            for (idx, item) in indicators.enumerated() {
                let x = CGFloat(idx) * (cellW + gap)
                let rect = CGRect(x: x, y: 0.5, width: cellW, height: size.height - 1)

                let ledColor: Color
                let fillOpacity: Double
                switch item.state {
                case .nominal:
                    ledColor = secondaryColor
                    fillOpacity = 0.09
                case .active:
                    ledColor = primaryColor
                    fillOpacity = 0.16
                case .elevated:
                    ledColor = amberColor
                    fillOpacity = 0.20
                case .critical:
                    ledColor = crimsonColor
                    fillOpacity = 0.26
                case .standby:
                    ledColor = Color.white.opacity(0.32)
                    fillOpacity = 0.04
                }

                let box = Path(rect)
                context.fill(box, with: .color(ledColor.opacity(fillOpacity)))
                context.stroke(box, with: .color(ledColor.opacity(0.45)), lineWidth: 0.7)

                let dotR = max(2.0, 2.3 * scale)
                let dotCenter = CGPoint(x: x + max(5.0, 6.0 * scale), y: size.height * 0.5)
                if item.state != .standby {
                    context.fill(
                        Path(ellipseIn: CGRect(x: dotCenter.x - dotR * 1.6, y: dotCenter.y - dotR * 1.6, width: dotR * 3.2, height: dotR * 3.2)),
                        with: .color(ledColor.opacity(0.24))
                    )
                }
                context.fill(
                    Path(ellipseIn: CGRect(x: dotCenter.x - dotR, y: dotCenter.y - dotR, width: dotR * 2, height: dotR * 2)),
                    with: .color(ledColor)
                )

                context.draw(
                    Text(item.code).font(font).foregroundStyle(ledColor.opacity(0.95)),
                    at: CGPoint(x: x + cellW * 0.62, y: size.height * 0.5),
                    anchor: .center
                )
            }
        }
        .frame(height: h)
    }
}

/// 実測値（CPUコア・GPU・MEM・NET・I/O・THM）から合成するリアルタイム20バンド・マイクロスペクトラム（単一Canvas）
struct MicroSpectrumBarView: View {
    let values: [Double] // 0...100
    let primaryColor: Color
    let secondaryColor: Color
    let warnColor: Color
    let height: CGFloat

    init(
        values: [Double],
        primaryColor: Color,
        secondaryColor: Color,
        warnColor: Color,
        height: CGFloat = 22
    ) {
        self.values = values
        self.primaryColor = primaryColor
        self.secondaryColor = secondaryColor
        self.warnColor = warnColor
        self.height = height
    }

    var body: some View {
        Canvas { context, size in
            let count = max(1, values.count)
            let gap: CGFloat = 2.0
            let barW = max(2.0, (size.width - gap * CGFloat(count - 1)) / CGFloat(count))
            let segs = 6
            let segGap: CGFloat = 1.2
            let segH = max(1.5, (size.height - segGap * CGFloat(segs - 1)) / CGFloat(segs))

            var idlePath = Path()
            var lowPath = Path()
            var midPath = Path()
            var highPath = Path()
            var partialRects: [(CGRect, Color, Double)] = []

            for (idx, raw) in values.enumerated() {
                let pct = min(100, max(0, raw))
                let exactLit = max(pct > 1.0 ? 0.35 : 0.0, (pct / 100.0) * Double(segs))
                let fullLit = Int(floor(exactLit))
                let frac = exactLit - Double(fullLit)
                let x = CGFloat(idx) * (barW + gap)

                for s in 0..<segs {
                    let rowFromTop = (segs - 1) - s
                    let y = CGFloat(rowFromTop) * (segH + segGap)
                    let rect = CGRect(x: x, y: y, width: barW, height: segH)
                    if s > fullLit || (s == fullLit && frac <= 0.04) {
                        idlePath.addRect(rect)
                    } else if s == fullLit {
                        idlePath.addRect(rect)
                        let col = s >= 5 ? warnColor : (s >= 3 ? secondaryColor.opacity(0.92) : primaryColor.opacity(0.88))
                        partialRects.append((rect, col, frac))
                    } else if s >= 5 {
                        highPath.addRect(rect)
                    } else if s >= 3 {
                        midPath.addRect(rect)
                    } else {
                        lowPath.addRect(rect)
                    }
                }
            }

            context.fill(idlePath, with: .color(primaryColor.opacity(0.08)))
            context.fill(lowPath, with: .color(primaryColor.opacity(0.88)))
            context.fill(midPath, with: .color(secondaryColor.opacity(0.92)))
            context.fill(highPath, with: .color(warnColor))
            for (rect, col, alpha) in partialRects {
                context.fill(Path(rect), with: .color(col.opacity(alpha)))
            }
        }
        .frame(height: height)
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .background(Color.black.opacity(0.28))
        .overlay(Rectangle().stroke(primaryColor.opacity(0.20), lineWidth: 0.7))
    }
}

/// 更新間隔を2秒・5秒に広げても時計だけは違和感なく1秒ごとに刻む独立極小ビュー
struct LiveHUDClockView: View {
    let primaryColor: Color
    let dateFont: Font
    let clockFont: Font
    let spacing: CGFloat
    let isPaused: Bool

    var body: some View {
        if isPaused {
            clockRow(for: Date())
                .opacity(0.85)
        } else {
            TimelineView(.periodic(from: .now, by: 1.0)) { context in
                clockRow(for: context.date)
            }
        }
    }

    private func clockRow(for now: Date) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: spacing) {
            Text(TelemetryTimeFormatter.date.string(from: now).uppercased())
                .font(dateFont)
                .foregroundStyle(primaryColor.opacity(0.76))
            Text(TelemetryTimeFormatter.clock.string(from: now))
                .font(clockFont)
                .monospacedDigit()
                .foregroundStyle(primaryColor)
        }
    }
}

enum TelemetryTimeFormatter {
    static let clock: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df
    }()

    static let date: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy.MM.dd EEE"
        return df
    }()
}
