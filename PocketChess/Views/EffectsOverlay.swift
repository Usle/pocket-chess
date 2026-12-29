import SwiftUI

/// Small deterministic random source so every particle burst looks the same each run.
private struct EffectRandom {
    private var state: UInt64

    init(seed: Int) {
        state = UInt64(truncatingIfNeeded: seed) &* 0x9E3779B97F4A7C15 &+ 0x2545F4914F6CDD1D
    }

    mutating func next() -> CGFloat {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        let value = (state >> 33) & 0xFFFFFF
        return CGFloat(value) / CGFloat(0xFFFFFF)
    }

    mutating func range(_ low: CGFloat, _ high: CGFloat) -> CGFloat {
        low + (high - low) * next()
    }
}

/// Horizontal damped shake for the board when a heavy effect plays.
struct ShakeEffect: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let dx = sin(animatableData * .pi * 7) * amount * (1 - animatableData * 0.35)
        return ProjectionTransform(CGAffineTransform(translationX: dx, y: 0))
    }
}

/// Draws the current board effect above the pieces: expanding rings, sparks, beams,
/// shield hexes, check flashes, confetti and a floating notation label.
struct BoardEffectOverlay: View {
    let effect: BoardEffect
    let size: CGFloat
    let orientation: ChessColor
    /// Frames per second for the canvas. High uses 60, Balanced uses 30.
    var updatesPerSecond: Double = 60

    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / max(1, updatesPerSecond), paused: false)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(start)
            let progress = CGFloat(min(1, max(0, elapsed / effect.kind.duration)))
            ZStack {
                Canvas { context, canvasSize in
                    draw(context: &context, canvasSize: canvasSize, progress: progress)
                }
                .frame(width: size, height: size)
                if let title = effect.title, !title.isEmpty, showsTitle {
                    floatingTitle(title, progress: progress)
                }
            }
            .frame(width: size, height: size)
        }
        .onAppear { start = Date() }
        .allowsHitTesting(false)
    }

    private var showsTitle: Bool {
        switch effect.kind {
        case .hint, .victory, .defeat, .draw:
            return false
        default:
            return true
        }
    }

    private func floatingTitle(_ title: String, progress: CGFloat) -> some View {
        let appear: CGFloat = min(1, progress * 7)
        let fade: CGFloat = 1 - max(0, (progress - 0.55) / 0.45)
        let fontSize: CGFloat = max(11, size * 0.040)
        let hPad: CGFloat = size * 0.030
        let vPad: CGFloat = size * 0.012
        let labelScale: CGFloat = 0.78 + 0.26 * appear
        let labelOpacity: Double = Double(appear * fade)
        let yOffset: CGFloat = -size * 0.03 - size * 0.11 * progress
        let labelWidth: CGFloat = size * 0.92
        let accent: Color = effect.kind.accent
        let text = Text(title)
            .font(.system(size: fontSize, weight: .black, design: .rounded))
            .foregroundStyle(Theme.cream)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, hPad)
            .padding(.vertical, vPad)
        let fill = Capsule().fill(Theme.ink.opacity(0.84))
        let outline = Capsule().stroke(accent.opacity(0.85), lineWidth: 1)
        let shadowColor = accent.opacity(0.65)
        let titleView = text
            .background(fill)
            .overlay(outline)
            .shadow(color: shadowColor, radius: 6)
        return titleView
            .scaleEffect(labelScale)
            .opacity(labelOpacity)
            .offset(y: yOffset)
            .frame(width: labelWidth)
            .position(x: size / 2, y: size * 0.30)
    }

    // MARK: - Geometry

    private func point(for square: Square) -> CGPoint {
        let cell = size / 8
        let file = orientation == .white ? square.file : 7 - square.file
        let rank = orientation == .white ? square.rank : 7 - square.rank
        return CGPoint(x: (CGFloat(file) + 0.5) * cell, y: (CGFloat(7 - rank) + 0.5) * cell)
    }

    private func easeOut(_ value: CGFloat) -> CGFloat {
        1 - (1 - value) * (1 - value)
    }

    // MARK: - Drawing

    private func draw(context: inout GraphicsContext, canvasSize: CGSize, progress: CGFloat) {
        let dim = min(canvasSize.width, canvasSize.height)
        let kind = effect.kind
        let squares = Array(effect.squares.prefix(8))
        let full = CGRect(x: 0, y: 0, width: dim, height: dim)

        if kind == .victory || kind == .defeat || kind == .draw {
            drawEndEffect(&context, kind: kind, progress: progress, dim: dim)
            return
        }
        if kind == .hint, squares.count >= 2 {
            drawHint(&context, from: point(for: squares[0]), to: point(for: squares[squares.count - 1]),
                     cell: dim / 8, progress: progress)
            return
        }
        if kind == .blast || kind == .capture || kind == .check {
            let strength: CGFloat = kind == .blast ? 0.22 : 0.11
            context.fill(Path(full), with: .color(kind.accent.opacity(Double((1 - progress) * strength))))
        }
        for (index, square) in squares.enumerated() {
            let center = point(for: square)
            let delay = CGFloat(index) * 0.07
            let local = max(0, min(1, (progress - delay) / max(0.01, 1 - delay)))
            guard local > 0 else { continue }
            drawRing(&context, center: center, cell: dim / 8, kind: kind, progress: local)
            if kind == .shield || kind == .wall {
                drawHexShield(&context, center: center, cell: dim / 8, progress: local)
            }
            drawParticles(&context, center: center, cell: dim / 8, kind: kind, progress: local,
                          seed: effect.id * 31 + index * 17 + 5)
        }
    }

    private func drawRing(_ context: inout GraphicsContext, center: CGPoint, cell: CGFloat,
                          kind: BoardEffectKind, progress: CGFloat) {
        guard progress > 0, progress < 1 else { return }
        let maxRadius = cell * (kind == .blast ? 1.12 : 0.90)
        let radius = cell * 0.16 + (maxRadius - cell * 0.16) * easeOut(progress)
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let alpha = (1 - progress) * 0.92
        let width = max(1.0, cell * (kind == .blast ? 0.15 : 0.09) * (1 - progress) + 1.0)
        context.stroke(Path(ellipseIn: rect), with: .color(kind.accent.opacity(alpha)), lineWidth: width)
        if kind == .shield || kind == .wall || kind == .promotion || kind == .castle {
            let inner = rect.insetBy(dx: radius * 0.17, dy: radius * 0.17)
            context.stroke(Path(ellipseIn: inner), with: .color(Theme.cream.opacity(alpha * 0.75)),
                           lineWidth: max(1, width * 0.5))
        }
    }

    private func drawHexShield(_ context: inout GraphicsContext, center: CGPoint, cell: CGFloat, progress: CGFloat) {
        let radius = cell * (0.32 + 0.44 * easeOut(progress))
        var path = Path()
        for i in 0..<6 {
            let angle = CGFloat(i) * .pi / 3 - .pi / 6
            let pt = CGPoint(x: center.x + CGFloat(cos(Double(angle))) * radius,
                             y: center.y + CGFloat(sin(Double(angle))) * radius)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        context.stroke(path, with: .color(effect.kind.accent.opacity(Double((1 - progress) * 0.85))),
                       lineWidth: max(1.5, cell * 0.06))
    }

    private func drawParticles(_ context: inout GraphicsContext, center: CGPoint, cell: CGFloat,
                               kind: BoardEffectKind, progress: CGFloat, seed: Int) {
        let count = kind.particleCount
        guard count > 0, progress > 0, progress < 1 else { return }
        var rng = EffectRandom(seed: seed)
        let spread = easeOut(progress)
        let heavy = kind == .blast || kind == .capture || kind == .victory
        for i in 0..<count {
            let angle = rng.range(0, CGFloat.pi * 2)
            let speed = rng.range(0.35, heavy ? 1.55 : 1.0) * cell
            let baseSize = rng.range(0.045, kind == .blast ? 0.135 : 0.095) * cell
            let gravity = heavy ? rng.range(0.25, 0.75) * cell : rng.range(-0.2, 0.2) * cell
            let dist = speed * spread
            let x = center.x + cos(angle) * dist
            let y = center.y + sin(angle) * dist + gravity * spread * spread
            let alpha = (1 - progress) * (0.95 - CGFloat(i % 3) * 0.12)
            let s = baseSize * (1 - spread * 0.55)
            let tint: Color = i % 3 == 0 ? Theme.cream : (i % 3 == 1 ? kind.accent : Theme.gold)
            if kind == .teleport {
                let streak = CGRect(x: x - s * 0.20, y: y - s * 1.7, width: s * 0.40, height: s * 3.4)
                context.fill(Path(roundedRect: streak, cornerRadius: s * 0.20), with: .color(tint.opacity(Double(alpha))))
            } else if i % 2 == 0 {
                let rect = CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s)
                context.fill(Path(ellipseIn: rect), with: .color(tint.opacity(Double(alpha))))
            } else {
                var diamond = Path()
                diamond.move(to: CGPoint(x: x, y: y - s * 0.7))
                diamond.addLine(to: CGPoint(x: x + s * 0.7, y: y))
                diamond.addLine(to: CGPoint(x: x, y: y + s * 0.7))
                diamond.addLine(to: CGPoint(x: x - s * 0.7, y: y))
                diamond.closeSubpath()
                context.fill(diamond, with: .color(tint.opacity(Double(alpha))))
            }
        }
    }

    private func drawHint(_ context: inout GraphicsContext, from: CGPoint, to: CGPoint, cell: CGFloat, progress: CGFloat) {
        let tint = BoardEffectKind.hint.accent
        let pulse = 0.62 + 0.38 * sin(progress * .pi * 5)
        for pt in [from, to] {
            let rect = CGRect(x: pt.x - cell * 0.46, y: pt.y - cell * 0.46, width: cell * 0.92, height: cell * 0.92)
            context.stroke(Path(roundedRect: rect, cornerRadius: cell * 0.14),
                           with: .color(tint.opacity(Double(0.85 * pulse))), lineWidth: max(2, cell * 0.07))
        }
        let dx = to.x - from.x
        let dy = to.y - from.y
        let len = max(1, sqrt(dx * dx + dy * dy))
        let ux = dx / len
        let uy = dy / len
        let start = CGPoint(x: from.x + ux * cell * 0.30, y: from.y + uy * cell * 0.30)
        let end = CGPoint(x: to.x - ux * cell * 0.36, y: to.y - uy * cell * 0.36)
        var shaft = Path()
        shaft.move(to: start)
        shaft.addLine(to: end)
        context.stroke(shaft, with: .color(tint.opacity(0.92)),
                       style: StrokeStyle(lineWidth: max(2.5, cell * 0.10), lineCap: .round,
                                          dash: [cell * 0.20, cell * 0.14]))
        var head = Path()
        let headLen = cell * 0.30
        let left = CGPoint(x: end.x - ux * headLen - uy * headLen * 0.62, y: end.y - uy * headLen + ux * headLen * 0.62)
        let right = CGPoint(x: end.x - ux * headLen + uy * headLen * 0.62, y: end.y - uy * headLen - ux * headLen * 0.62)
        head.move(to: end)
        head.addLine(to: left)
        head.addLine(to: right)
        head.closeSubpath()
        context.fill(head, with: .color(tint.opacity(0.95)))
    }

    private func drawEndEffect(_ context: inout GraphicsContext, kind: BoardEffectKind, progress: CGFloat, dim: CGFloat) {
        let full = CGRect(x: 0, y: 0, width: dim, height: dim)
        let p = easeOut(progress)
        if kind == .victory {
            context.fill(Path(full), with: .color(Theme.gold.opacity(Double((1 - progress) * 0.26))))
            let center = CGPoint(x: dim / 2, y: dim / 2)
            for i in 0..<14 {
                let angle = CGFloat(i) / 14 * .pi * 2 + 0.2
                let r0 = dim * 0.10 + dim * 0.36 * p
                let r1 = r0 + dim * 0.13 * (1 - progress)
                var ray = Path()
                ray.move(to: CGPoint(x: center.x + cos(angle) * r0, y: center.y + sin(angle) * r0))
                ray.addLine(to: CGPoint(x: center.x + cos(angle) * r1, y: center.y + sin(angle) * r1))
                context.stroke(ray, with: .color(Theme.gold.opacity(Double((1 - progress) * 0.85))),
                               lineWidth: max(2, dim * 0.016))
            }
            var rng = EffectRandom(seed: 99)
            let colors = [Theme.gold, Theme.cream, Theme.success, Theme.target, Theme.danger]
            for i in 0..<46 {
                let x = rng.range(0.05, 0.95) * dim
                let speed = rng.range(0.35, 0.85) * dim
                let y = -dim * 0.05 + speed * progress + rng.range(0, 0.15) * dim
                let w = rng.range(0.020, 0.046) * dim
                let h = w * rng.range(1.0, 2.2)
                let rot = rng.range(0, .pi) + progress * rng.range(2, 7)
                let alpha = (1 - progress) * 0.95
                var piece = Path()
                piece.addRect(CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
                let transform = CGAffineTransform(translationX: x, y: y).rotated(by: rot)
                context.fill(piece.applying(transform), with: .color(colors[i % colors.count].opacity(Double(alpha))))
            }
        } else if kind == .defeat {
            let alpha = sin(progress * .pi) * 0.38
            context.fill(Path(full), with: .color(Theme.danger.opacity(Double(alpha))))
        } else {
            let center = CGPoint(x: dim / 2, y: dim / 2)
            let radius = dim * (0.08 + 0.44 * p)
            let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            context.stroke(Path(ellipseIn: rect), with: .color(Theme.muted.opacity(Double((1 - progress) * 0.8))),
                           lineWidth: max(2, dim * 0.014))
        }
    }
}

/// Gentle falling confetti shown behind the game over card.
struct GameOverConfetti: View {
    let active: Bool

    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(start)
            let cycle = CGFloat((elapsed.truncatingRemainder(dividingBy: 3.2)) / 3.2)
            Canvas { context, canvasSize in
                guard active else { return }
                var rng = EffectRandom(seed: 1234)
                let colors = [Theme.gold, Theme.cream, Theme.success, Theme.target, Theme.danger]
                for i in 0..<42 {
                    let x = rng.range(0.05, 0.95) * canvasSize.width
                    let speed = rng.range(0.5, 1.0)
                    let offset = rng.range(0, 1)
                    let fall = (cycle * speed + offset).truncatingRemainder(dividingBy: 1.0)
                    let y = fall * (canvasSize.height + 40) - 20
                    let w = rng.range(5, 11)
                    let h = w * rng.range(1.0, 2.0)
                    let rot = fall * rng.range(4, 10) + CGFloat(i)
                    var piece = Path()
                    piece.addRect(CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
                    let transform = CGAffineTransform(translationX: x, y: y).rotated(by: rot)
                    context.fill(piece.applying(transform),
                                 with: .color(colors[i % colors.count].opacity(0.9 * Double(1 - fall * 0.55))))
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear { start = Date() }
    }
}
