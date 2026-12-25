import SwiftUI

/// One set of thin line icons, drawn on a 20-point grid.
enum Icon {
    case speaker, stop, copy, check, paste, history, settings, back, close, fold, pin, thread

    func path() -> Path {
        var path = Path()
        func line(_ points: (CGFloat, CGFloat)...) {
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        }
        func arc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ degrees: Double) {
            let start = Angle.degrees(-degrees)
            path.move(to: CGPoint(x: x + radius * cos(start.radians), y: y + radius * sin(start.radians)))
            path.addArc(
                center: CGPoint(x: x, y: y), radius: radius,
                startAngle: start, endAngle: .degrees(degrees), clockwise: false)
        }
        func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) {
            path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
        }
        func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) {
            path.addRoundedRect(
                in: CGRect(x: x, y: y, width: width, height: height),
                cornerSize: CGSize(width: radius, height: radius))
        }

        switch self {
        case .speaker:
            line((3.5, 8), (3.5, 12), (6.3, 12), (10, 15), (10, 5), (6.3, 8))
            path.closeSubpath()
            arc(10.48, 10, 3.2, 43)
            arc(10.63, 10, 6.2, 45)
        case .stop:
            box(5.5, 5.5, 9, 9, 1.8)
        case .copy:
            box(7, 7, 9, 9, 1.8)
            path.move(to: CGPoint(x: 13, y: 7))
            path.addLine(to: CGPoint(x: 13, y: 5.8))
            path.addQuadCurve(to: CGPoint(x: 11.2, y: 4), control: CGPoint(x: 13, y: 4))
            path.addLine(to: CGPoint(x: 5.8, y: 4))
            path.addQuadCurve(to: CGPoint(x: 4, y: 5.8), control: CGPoint(x: 4, y: 4))
            path.addLine(to: CGPoint(x: 4, y: 11.2))
            path.addQuadCurve(to: CGPoint(x: 5.8, y: 13), control: CGPoint(x: 4, y: 13))
            path.addLine(to: CGPoint(x: 7, y: 13))
        case .check:
            line((4.5, 10.5), (8.2, 14.2), (15.5, 6.3))
        case .paste:
            path.move(to: CGPoint(x: 7.5, y: 4.5))
            path.addLine(to: CGPoint(x: 6, y: 4.5))
            path.addQuadCurve(to: CGPoint(x: 4.5, y: 6), control: CGPoint(x: 4.5, y: 4.5))
            path.addLine(to: CGPoint(x: 4.5, y: 15))
            path.addQuadCurve(to: CGPoint(x: 6, y: 16.5), control: CGPoint(x: 4.5, y: 16.5))
            path.addLine(to: CGPoint(x: 14, y: 16.5))
            path.addQuadCurve(to: CGPoint(x: 15.5, y: 15), control: CGPoint(x: 15.5, y: 16.5))
            path.addLine(to: CGPoint(x: 15.5, y: 6))
            path.addQuadCurve(to: CGPoint(x: 14, y: 4.5), control: CGPoint(x: 15.5, y: 4.5))
            path.addLine(to: CGPoint(x: 12.5, y: 4.5))
            box(7.5, 3, 5, 3, 1)
            line((10, 8.5), (10, 13.5))
            line((7.8, 11.3), (10, 13.5), (12.2, 11.3))
        case .history:
            circle(10, 10, 6.5)
            line((10, 6.3), (10, 10), (12.5, 11.6))
        case .settings:
            line((3.5, 7), (10.5, 7))
            line((14.5, 7), (16.5, 7))
            circle(12.5, 7, 2)
            line((3.5, 13), (5.5, 13))
            line((9.5, 13), (16.5, 13))
            circle(7.5, 13, 2)
        case .back:
            line((11.8, 5), (6.8, 10), (11.8, 15))
        case .fold:
            line((8, 5.5), (12.5, 10), (8, 14.5))
        case .pin:
            line((7.2, 3.5), (12.8, 3.5))
            line((8.3, 3.5), (8.3, 8.2), (5.8, 11.5), (14.2, 11.5), (11.7, 8.2), (11.7, 3.5))
            line((10, 11.5), (10, 17))
        case .close:
            line((6, 6), (14, 14))
            line((14, 6), (6, 14))
        case .thread:
            circle(3.8, 10, 2.3)
            line((6.1, 10), (18, 10))
            line((13.8, 5.8), (18, 10), (13.8, 14.2))
        }
        return path
    }

    /// The menu bar icon. macOS recolors it for light and dark menu bars.
    static func menuBarImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.scaleBy(x: 0.9, y: 0.9)
            context.addPath(Icon.thread.path().cgPath)
            context.setStrokeColor(NSColor.black.cgColor)
            context.setLineWidth(1.6)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.strokePath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Translator"
        return image
    }
}

struct IconView: View {
    let icon: Icon
    var size: CGFloat = 18

    var body: some View {
        icon.path()
            .applying(CGAffineTransform(scaleX: size / 20, y: size / 20))
            .stroke(style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
