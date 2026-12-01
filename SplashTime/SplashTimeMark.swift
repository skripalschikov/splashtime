import AppKit

enum SplashTimeMark {
    static func makeImage(template: Bool) -> NSImage {
        let size: CGFloat = template ? 22 : 46
        let clockCenter = NSPoint(x: 7.6, y: 7.6)
        // The compact menu bar version uses an optical offset for the clock and spark.
        let drawingCenter = template ? NSPoint(x: 9, y: 8.2) : clockCenter
        let drawingSize: CGFloat = template ? 17.6 : 20
        let clockColor = template ? .black : NSColor(srgbRed: 0.94, green: 0.96, blue: 0.99, alpha: 1)
        let sparkColor = template ? .black : NSColor(srgbRed: 0.73, green: 0.84, blue: 1, alpha: 1)

        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }

            let transform = NSAffineTransform()
            transform.translateX(by: rect.midX, yBy: rect.midY)
            transform.scale(by: min(rect.width, rect.height) / drawingSize)
            transform.translateX(by: -drawingCenter.x, yBy: -drawingCenter.y)
            transform.concat()

            let clock = NSBezierPath()
            clock.appendArc(withCenter: clockCenter, radius: 5.7, startAngle: 87, endAngle: 8)
            clock.move(to: NSPoint(x: clockCenter.x, y: 10.7))
            clock.line(to: clockCenter)
            clock.line(to: NSPoint(x: 10, y: 6.4))
            clock.lineWidth = 1.6
            clock.lineCapStyle = .round
            clock.lineJoinStyle = .round
            clockColor.setStroke()
            clock.stroke()

            let spark = NSBezierPath()
            spark.move(to: NSPoint(x: 13.1, y: 16.8))
            spark.curve(
                to: NSPoint(x: 16.9, y: 13),
                controlPoint1: NSPoint(x: 13.7, y: 14.2),
                controlPoint2: NSPoint(x: 14.3, y: 13.6)
            )
            spark.curve(
                to: NSPoint(x: 13.1, y: 9.2),
                controlPoint1: NSPoint(x: 14.3, y: 12.4),
                controlPoint2: NSPoint(x: 13.7, y: 11.8)
            )
            spark.curve(
                to: NSPoint(x: 9.3, y: 13),
                controlPoint1: NSPoint(x: 12.5, y: 11.8),
                controlPoint2: NSPoint(x: 11.9, y: 12.4)
            )
            spark.curve(
                to: NSPoint(x: 13.1, y: 16.8),
                controlPoint1: NSPoint(x: 11.9, y: 13.6),
                controlPoint2: NSPoint(x: 12.5, y: 14.2)
            )
            spark.close()
            sparkColor.setFill()
            spark.fill()
            return true
        }
        image.isTemplate = template
        image.accessibilityDescription = "SplashTime"
        return image
    }
}
