import AppKit
import SwiftUI

/// Murmura's own icons, drawn on a 16-point grid with one 1.5-point round stroke (filled shapes where noted).
/// Never SF Symbols in Murmura's windows.
nonisolated enum GlyphName: String, CaseIterable {
    case play, pause, timer, sleep, focus, drift, plus, more, speaker, close, check
    case chevronDown, restore, trash, pencil, duplicate, window, gear, mic, keyboard, horizon, off

    /// Filled glyphs are solid shapes; the rest are strokes.
    var isFilled: Bool { self == .play || self == .pause }
}

nonisolated struct GlyphShape: Shape {
    let name: GlyphName

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 16
        let o = CGPoint(x: rect.midX - 8 * s, y: rect.midY - 8 * s)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x * s, y: o.y + y * s) }
        func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> CGRect {
            CGRect(x: o.x + (cx - r) * s, y: o.y + (cy - r) * s, width: 2 * r * s, height: 2 * r * s)
        }
        var path = Path()
        switch name {
        case .play:
            path.move(to: p(4.5, 2.8)); path.addLine(to: p(13.2, 8)); path.addLine(to: p(4.5, 13.2)); path.closeSubpath()
        case .pause:
            path.addRoundedRect(in: CGRect(origin: p(4, 3), size: CGSize(width: 2.8 * s, height: 10 * s)), cornerSize: CGSize(width: 0.8 * s, height: 0.8 * s))
            path.addRoundedRect(in: CGRect(origin: p(9.2, 3), size: CGSize(width: 2.8 * s, height: 10 * s)), cornerSize: CGSize(width: 0.8 * s, height: 0.8 * s))
        case .timer:
            path.addEllipse(in: circle(8, 9, 5.5))
            path.move(to: p(8, 9)); path.addLine(to: p(8, 6))
            path.move(to: p(6.5, 1.8)); path.addLine(to: p(9.5, 1.8))
        case .sleep:
            // A crescent: the evening's last light.
            path.move(to: p(10.5, 2.5))
            path.addCurve(to: p(10.5, 13.5), control1: p(4.5, 3.5), control2: p(4.5, 12.5))
            path.addCurve(to: p(10.5, 2.5), control1: p(16, 11.5), control2: p(16, 4.5))
        case .focus:
            path.addEllipse(in: circle(8, 8, 6))
            path.addEllipse(in: circle(8, 8, 2.2))
        case .drift:
            path.move(to: p(1.5, 9))
            path.addCurve(to: p(8, 7), control1: p(3.5, 5), control2: p(6, 5))
            path.addCurve(to: p(14.5, 7), control1: p(10, 9), control2: p(12.5, 11))
        case .plus:
            path.move(to: p(8, 3)); path.addLine(to: p(8, 13))
            path.move(to: p(3, 8)); path.addLine(to: p(13, 8))
        case .more:
            for x in [3.5, 8, 12.5] as [CGFloat] { path.addEllipse(in: circle(x, 8, 0.9)) }
        case .speaker:
            path.move(to: p(2.5, 6)); path.addLine(to: p(5, 6)); path.addLine(to: p(8.5, 3)); path.addLine(to: p(8.5, 13))
            path.addLine(to: p(5, 10)); path.addLine(to: p(2.5, 10)); path.closeSubpath()
            path.move(to: p(11, 5.5)); path.addQuadCurve(to: p(11, 10.5), control: p(13, 8))
            path.move(to: p(12.8, 3.5)); path.addQuadCurve(to: p(12.8, 12.5), control: p(16, 8))
        case .close:
            path.move(to: p(4, 4)); path.addLine(to: p(12, 12))
            path.move(to: p(12, 4)); path.addLine(to: p(4, 12))
        case .check:
            path.move(to: p(3, 8.5)); path.addLine(to: p(6.5, 12)); path.addLine(to: p(13, 4.5))
        case .chevronDown:
            path.move(to: p(4, 6.5)); path.addLine(to: p(8, 10.5)); path.addLine(to: p(12, 6.5))
        case .restore:
            path.addArc(center: p(8, 8.5), radius: 5 * s, startAngle: .degrees(200), endAngle: .degrees(150), clockwise: false)
            path.move(to: p(2.2, 3.8)); path.addLine(to: p(3.4, 6.9)); path.addLine(to: p(6.5, 5.9))
        case .trash:
            path.move(to: p(2.5, 4.5)); path.addLine(to: p(13.5, 4.5))
            path.move(to: p(6, 4.5)); path.addLine(to: p(6, 2.5)); path.addLine(to: p(10, 2.5)); path.addLine(to: p(10, 4.5))
            path.move(to: p(4, 4.5)); path.addLine(to: p(4.8, 13.5)); path.addLine(to: p(11.2, 13.5)); path.addLine(to: p(12, 4.5))
        case .pencil:
            path.move(to: p(3, 13)); path.addLine(to: p(3.6, 10.2)); path.addLine(to: p(10.8, 3)); path.addLine(to: p(13, 5.2))
            path.addLine(to: p(5.8, 12.4)); path.closeSubpath()
        case .duplicate:
            path.addRoundedRect(in: CGRect(origin: p(5.5, 5.5), size: CGSize(width: 8 * s, height: 8 * s)), cornerSize: CGSize(width: 1.5 * s, height: 1.5 * s))
            path.move(to: p(2.5, 10.5)); path.addLine(to: p(2.5, 3.5)); path.addQuadCurve(to: p(3.5, 2.5), control: p(2.5, 2.5)); path.addLine(to: p(10.5, 2.5))
        case .window:
            path.addRoundedRect(in: CGRect(origin: p(2, 3), size: CGSize(width: 12 * s, height: 10 * s)), cornerSize: CGSize(width: 2 * s, height: 2 * s))
            path.move(to: p(2, 6)); path.addLine(to: p(14, 6))
        case .gear:
            path.addEllipse(in: circle(8, 8, 2.3))
            for i in 0..<8 {
                let a = Double(i) * .pi / 4
                path.move(to: p(8 + 4.2 * CGFloat(cos(a)), 8 + 4.2 * CGFloat(sin(a))))
                path.addLine(to: p(8 + 6.2 * CGFloat(cos(a)), 8 + 6.2 * CGFloat(sin(a))))
            }
            path.addEllipse(in: circle(8, 8, 4.2))
        case .mic:
            path.addRoundedRect(in: CGRect(origin: p(6, 2), size: CGSize(width: 4 * s, height: 7.5 * s)), cornerSize: CGSize(width: 2 * s, height: 2 * s))
            path.move(to: p(3.8, 7.5)); path.addQuadCurve(to: p(12.2, 7.5), control: p(8, 15.5))
            path.move(to: p(8, 11.6)); path.addLine(to: p(8, 14))
        case .keyboard:
            path.addRoundedRect(in: CGRect(origin: p(1.5, 4), size: CGSize(width: 13 * s, height: 8.5 * s)), cornerSize: CGSize(width: 1.8 * s, height: 1.8 * s))
            path.move(to: p(4.5, 10)); path.addLine(to: p(11.5, 10))
            for x in [4.5, 7, 9.5, 12] as [CGFloat] { path.move(to: p(x, 7)); path.addLine(to: p(x + 0.01, 7)) }
        case .horizon:
            // Three bands of a horizon, the app's mark.
            path.move(to: p(2, 4.5)); path.addLine(to: p(14, 4.5))
            path.move(to: p(2, 8)); path.addLine(to: p(10.5, 8))
            path.move(to: p(2, 11.5)); path.addLine(to: p(12.5, 11.5))
        case .off:
            path.addEllipse(in: circle(8, 8, 5.5))
            path.move(to: p(4.2, 11.8)); path.addLine(to: p(11.8, 4.2))
        }
        return path
    }
}

struct Glyph: View {
    let name: GlyphName
    var size: CGFloat = 16

    init(_ name: GlyphName, size: CGFloat = 16) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Group {
            if name.isFilled {
                GlyphShape(name: name).fill(style: FillStyle(eoFill: false))
            } else {
                GlyphShape(name: name).stroke(style: StrokeStyle(lineWidth: 1.5 * size / 16, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The menu bar icon: a template image of the horizon mark, solid while playing and lighter while paused.
enum MenuBarIcon {
    @MainActor static func image(playing: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 16)
        let image = NSImage(size: size, flipped: true) { rect in
            let s = rect.height / 16
            let lengths: [CGFloat] = [13, 8.5, 11]
            let ys: [CGFloat] = [4, 8, 12]
            NSColor.black.setStroke()
            for (i, y) in ys.enumerated() {
                let path = NSBezierPath()
                path.lineWidth = 2 * s
                path.lineCapStyle = .round
                path.move(to: NSPoint(x: 2.5 * s, y: y * s))
                path.line(to: NSPoint(x: (2.5 + lengths[i]) * s, y: y * s))
                if !playing { NSColor.black.withAlphaComponent(i == 0 ? 0.9 : 0.45).setStroke() }
                path.stroke()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = playing ? "Murmura, playing" : "Murmura, paused"
        return image
    }
}
