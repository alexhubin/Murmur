import AppKit
import SwiftUI

/// The Murmur mascot: a minimal cat-head silhouette drawn in code so it can
/// be rendered at any size — menu bar template icon, popover badge — without
/// asset catalogs.
enum CatMood {
    /// Open eyes — ready.
    case idle
    /// Closed eyes — purring while it listens to you.
    case listening
    /// Open eyes and a small round mouth — busy telling the server about it.
    case speaking
}

/// Head + ears outline. Ears deliberately overlap the head — filled with the
/// default nonzero rule, the overlap is invisible.
struct CatOutline: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * w, y: rect.minY + y * h)
        }

        var path = Path()
        path.addEllipse(in: CGRect(
            x: rect.minX + 0.10 * w,
            y: rect.minY + 0.26 * h,
            width: 0.80 * w,
            height: 0.70 * h
        ))

        var leftEar = Path()
        leftEar.move(to: pt(0.13, 0.55))
        leftEar.addLine(to: pt(0.15, 0.06))
        leftEar.addLine(to: pt(0.48, 0.36))
        leftEar.closeSubpath()
        path.addPath(leftEar)

        // Same winding direction as the left ear — with the nonzero fill
        // rule, an opposite-wound subpath punches a hole where it overlaps
        // the head.
        var rightEar = Path()
        rightEar.move(to: pt(0.52, 0.36))
        rightEar.addLine(to: pt(0.85, 0.06))
        rightEar.addLine(to: pt(0.87, 0.55))
        rightEar.closeSubpath()
        path.addPath(rightEar)

        return path
    }
}

/// Eyes (and mouth) for a mood — cut out of the outline via destinationOut.
struct CatFace: Shape {
    var mood: CatMood

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        func box(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat) -> CGRect {
            CGRect(
                x: rect.minX + (cx - rx) * w,
                y: rect.minY + (cy - ry) * h,
                width: 2 * rx * w,
                height: 2 * ry * h
            )
        }

        var path = Path()
        switch mood {
        case .idle:
            path.addEllipse(in: box(cx: 0.36, cy: 0.58, rx: 0.06, ry: 0.06))
            path.addEllipse(in: box(cx: 0.64, cy: 0.58, rx: 0.06, ry: 0.06))
        case .listening:
            path.addRoundedRect(
                in: box(cx: 0.36, cy: 0.58, rx: 0.085, ry: 0.028),
                cornerSize: CGSize(width: 0.028 * w, height: 0.028 * h)
            )
            path.addRoundedRect(
                in: box(cx: 0.64, cy: 0.58, rx: 0.085, ry: 0.028),
                cornerSize: CGSize(width: 0.028 * w, height: 0.028 * h)
            )
        case .speaking:
            path.addEllipse(in: box(cx: 0.36, cy: 0.58, rx: 0.06, ry: 0.06))
            path.addEllipse(in: box(cx: 0.64, cy: 0.58, rx: 0.06, ry: 0.06))
            path.addEllipse(in: box(cx: 0.50, cy: 0.80, rx: 0.055, ry: 0.06))
        }
        return path
    }
}

/// Complete cat glyph in a single color, with transparent eye holes.
struct CatGlyph: View {
    var mood: CatMood = .idle
    var color: Color = .black

    var body: some View {
        ZStack {
            CatOutline().fill(color)
            CatFace(mood: mood).fill(.black).blendMode(.destinationOut)
        }
        .compositingGroup()
    }
}

/// Gradient circle with the white cat glyph — the popover header badge.
struct MascotBadge: View {
    var mood: CatMood = .idle
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(
                    colors: [Color(red: 0.33, green: 0.33, blue: 0.36), Color(red: 0.13, green: 0.13, blue: 0.15)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
            CatGlyph(mood: mood, color: .white)
                .frame(width: size * 0.60, height: size * 0.60)
                .offset(y: size * 0.03)
        }
        .frame(width: size, height: size)
        .animation(.easeInOut(duration: 0.2), value: mood == .listening)
    }
}

/// Pre-rendered template images for the menu bar (template = auto-adapts to
/// light/dark menu bars and accessibility tints).
enum MenuBarIcon {
    static let idle = render(mood: .idle)
    static let listening = render(mood: .listening)
    static let speaking = render(mood: .speaking)

    private static func render(mood: CatMood) -> NSImage {
        let side: CGFloat = 18
        let renderer = ImageRenderer(
            content: CatGlyph(mood: mood)
                .frame(width: side, height: side)
        )
        renderer.scale = 2
        let image = renderer.nsImage ?? NSImage(size: NSSize(width: side, height: side))
        image.size = NSSize(width: side, height: side)
        image.isTemplate = true
        return image
    }
}
