import AppKit

/// The menu-bar icon: an octagonal speech bubble with two cuneiform wedges
/// cut out of it, pointing in opposite directions (eme-bal, "tongue-turner").
/// Drawn in code from the 18×18 template SVG, so it needs no resource bundle,
/// and marked as a template so macOS tints it for light and dark menu bars.
enum MenuBarIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let path = NSBezierPath()
            path.windingRule = .evenOdd
            // Bubble, with its tail at the bottom right.
            addPolygon(to: path, [
                (4, 1), (14, 1), (17, 4), (17, 10), (14, 13),
                (14, 16.5), (10.5, 13), (4, 13), (1, 10), (1, 4),
            ])
            addPolygon(to: path, topWedge)
            addPolygon(to: path, bottomWedge)
            NSColor.black.setFill()
            path.fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Emebal"
        return image
    }()

    /// Just the two wedges, without the bubble: a lighter mark for places
    /// that already say "Emebal", like the Translate Clipboard row. Drawn from
    /// the 18 × 18 EmebalTemplate.svg, whose wedges are bolder than the ones
    /// cut out of the bubble, so they stay readable at a small size.
    static let wedges: NSImage = {
        let side: CGFloat = 16
        let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { _ in
            let transform = NSAffineTransform()
            transform.scale(by: side / 18)
            transform.concat()
            let path = NSBezierPath()
            // Head on the left.
            addPolygon(to: path, [(1, 1), (6.5, 3.5), (17, 4), (17, 5), (6.5, 5.5), (1, 8)])
            // Head on the right.
            addPolygon(to: path, [(17, 17), (11.5, 14.5), (1, 14), (1, 13), (11.5, 12.5), (17, 10)])
            NSColor.black.setFill()
            path.fill()
            return true
        }
        image.isTemplate = true
        return image
    }()

    /// For Compose: like the system's square and pencil, with a cuneiform
    /// wedge as the pencil, its flat head outside and its point on the page.
    static let compose: NSImage = {
        let side: CGFloat = 16
        let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { _ in
            let transform = NSAffineTransform()
            transform.scale(by: side / 18)
            transform.concat()
            // The page: a rounded square, open at the top right where the
            // wedge comes in.
            let page = NSBezierPath()
            let (left, top, right, bottom, radius): (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat) = (1.2, 3.2, 14.8, 16.8, 2.8)
            page.move(to: NSPoint(x: 8, y: top))
            page.line(to: NSPoint(x: left + radius, y: top))
            page.appendArc(withCenter: NSPoint(x: left + radius, y: top + radius), radius: radius, startAngle: 270, endAngle: 180, clockwise: true)
            page.line(to: NSPoint(x: left, y: bottom - radius))
            page.appendArc(withCenter: NSPoint(x: left + radius, y: bottom - radius), radius: radius, startAngle: 180, endAngle: 90, clockwise: true)
            page.line(to: NSPoint(x: right - radius, y: bottom))
            page.appendArc(withCenter: NSPoint(x: right - radius, y: bottom - radius), radius: radius, startAngle: 90, endAngle: 0, clockwise: true)
            page.line(to: NSPoint(x: right, y: 9))
            page.lineWidth = 1.3
            page.lineCapStyle = .round
            NSColor.black.setStroke()
            page.stroke()
            // The wedge: flat head at the top right, narrowing to its point.
            let wedge = NSBezierPath()
            addPolygon(to: wedge, [(17.4, 3.4), (13.9, 5.5), (6.3, 11.7), (12.5, 4.1), (14.6, 0.6)])
            NSColor.black.setFill()
            wedge.fill()
            return true
        }
        image.isTemplate = true
        return image
    }()

    /// Head on the left.
    private static let topWedge: [(CGFloat, CGFloat)] = [
        (5, 3), (7.75, 4.25), (13, 4.5), (13, 5), (7.75, 5.25), (5, 6.5),
    ]
    /// Head on the right.
    private static let bottomWedge: [(CGFloat, CGFloat)] = [
        (13, 11), (10.25, 9.75), (5, 9.5), (5, 9), (10.25, 8.75), (13, 7.5),
    ]

    private static func addPolygon(to path: NSBezierPath, _ points: [(CGFloat, CGFloat)]) {
        guard let first = points.first else { return }
        path.move(to: NSPoint(x: first.0, y: first.1))
        for point in points.dropFirst() {
            path.line(to: NSPoint(x: point.0, y: point.1))
        }
        path.close()
    }
}
