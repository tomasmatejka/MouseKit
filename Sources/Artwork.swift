import AppKit
import SwiftUI

// One mouse drawing, used by the app icon, the menu bar icon and the gesture pictures in Settings.
// Every function expects a context whose Y axis grows downwards.

enum Palette {
    static let cheese = CGColor(srgbRed: 1.00, green: 0.79, blue: 0.22, alpha: 1)      // #FFC938
    static let rind = CGColor(srgbRed: 0.96, green: 0.62, blue: 0.09, alpha: 1)        // #F59E17
    static let ink = CGColor(srgbRed: 0.13, green: 0.11, blue: 0.20, alpha: 1)         // #211C33
    static let ear = CGColor(srgbRed: 0.96, green: 0.53, blue: 0.60, alpha: 1)         // #F4869A
}

enum MouseButton { case left, right }

/// The outline of the body and the part of it that one button takes.
func mouseBody(_ r: CGRect) -> CGPath {
    CGPath(roundedRect: r, cornerWidth: r.width / 2, cornerHeight: r.width / 2, transform: nil)
}

func buttonArea(_ button: MouseButton, in r: CGRect) -> CGRect {
    CGRect(x: button == .left ? r.minX : r.midX, y: r.minY, width: r.width / 2, height: r.height * 0.42)
}

func drawArrow(_ c: CGContext, from: CGPoint, to: CGPoint, head: CGFloat) {
    let angle = atan2(to.y - from.y, to.x - from.x)
    c.move(to: from)
    c.addLine(to: to)
    for side in [-1.0, 1.0] {
        c.move(to: to)
        c.addLine(to: CGPoint(x: to.x - head * cos(angle + side * .pi / 4), y: to.y - head * sin(angle + side * .pi / 4)))
    }
    c.strokePath()
}

// MARK: - App icon (1024 x 1024)

private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> CGPath {
    CGPath(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r), transform: nil)
}

/// A computer mouse that is also the animal: ears beside the buttons, and the cable is its tail.
func drawAppIcon(_ c: CGContext) {
    func fill(_ path: CGPath, _ color: CGColor) {
        c.addPath(path)
        c.setFillColor(color)
        c.fillPath()
    }
    let tile = RoundedRectangle(cornerRadius: 185, style: .continuous)
        .path(in: CGRect(x: 100, y: 100, width: 824, height: 824)).cgPath

    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(gray: 0, alpha: 0.3))
    fill(tile, Palette.rind)
    c.restoreGState()

    c.saveGState()
    c.addPath(tile)
    c.clip()
    c.drawLinearGradient(CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    colors: [Palette.cheese, Palette.rind] as CFArray, locations: nil)!,
                         start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])

    c.setStrokeColor(Palette.ink)
    c.setLineWidth(38)
    c.setLineCap(.round)
    c.move(to: CGPoint(x: 512, y: 760))
    c.addCurve(to: CGPoint(x: 800, y: 730), control1: CGPoint(x: 530, y: 900), control2: CGPoint(x: 790, y: 890))
    c.strokePath()

    for x in [372.0, 652.0] {
        fill(circle(x, 350, 112), Palette.ink)
        fill(circle(x, 350, 62), Palette.ear)
    }
    fill(mouseBody(CGRect(x: 352, y: 300, width: 320, height: 490)), Palette.ink)

    c.setStrokeColor(Palette.cheese)
    c.setLineWidth(14)
    c.setLineCap(.butt)
    c.move(to: CGPoint(x: 366, y: 540))
    c.addLine(to: CGPoint(x: 658, y: 540))
    c.strokePath()
    fill(mouseBody(CGRect(x: 484, y: 372, width: 56, height: 112)), CGColor(gray: 1, alpha: 1))
    c.restoreGState()
}

// MARK: - Menu bar icon

/// The same mouse as a template image, so macOS colors it for light and dark menu bars.
func menuBarIcon() -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
        guard let c = NSGraphicsContext.current?.cgContext else { return false }
        let body = mouseBody(CGRect(x: 4.5, y: 3.75, width: 7.5, height: 10.5))
        c.setLineWidth(1.3)
        c.setLineCap(.round)
        c.addPath(circle(4.1, 4, 2.4))
        c.addPath(circle(12.4, 4, 2.4))
        c.strokePath()
        // The body covers the inner part of the ears.
        c.setBlendMode(.clear)
        c.addPath(body)
        c.fillPath()
        c.setBlendMode(.normal)
        c.addPath(body)
        c.move(to: CGPoint(x: 8.25, y: 6.5))
        c.addLine(to: CGPoint(x: 8.25, y: 8.5))
        c.move(to: CGPoint(x: 8.25, y: 14.5))
        c.addCurve(to: CGPoint(x: 16, y: 12.75), control1: CGPoint(x: 9, y: 17.75), control2: CGPoint(x: 15.6, y: 17.75))
        c.strokePath()
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "MouseKit"
    return image
}

// MARK: - Button pictures (44 x 44)

/// The button in question is filled; an unknown one leaves the mouse plain.
struct ButtonPicture: View {
    let button: Int

    var body: some View {
        Canvas { context, _ in
            context.withCGContext { c in
                let body = CGRect(x: 14, y: 8, width: 18, height: 28)
                let seam = buttonArea(.left, in: body).maxY
                c.setStrokeColor(NSColor.labelColor.cgColor)
                c.setFillColor(Palette.rind)
                c.setLineWidth(1.5)
                c.setLineCap(.round)
                // Front side button above the rear one, on the left like on most mice.
                for (number, y) in [(4, seam - 3), (3, seam + 5)] {
                    c.addPath(CGPath(roundedRect: CGRect(x: body.minX - 4, y: y, width: 6, height: 7), cornerWidth: 2, cornerHeight: 2, transform: nil))
                    c.drawPath(using: button == number ? .fillStroke : .stroke)
                }
                c.saveGState()
                c.setBlendMode(.clear)
                c.addPath(mouseBody(body))
                c.fillPath()
                c.restoreGState()
                c.addPath(mouseBody(body))
                c.strokePath()
                c.addPath(mouseBody(CGRect(x: body.midX - 2.5, y: body.minY + 4, width: 5, height: 9)))
                c.drawPath(using: button == 2 ? .fillStroke : .stroke)
            }
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }
}

// MARK: - Gesture pictures (44 x 44)

/// The held button is filled, a clicked button has a ring, a stroke is an arrow.
struct GesturePicture: View {
    let gesture: Gesture

    var body: some View {
        Canvas { context, _ in
            context.withCGContext { c in draw(c, line: NSColor.labelColor.cgColor) }
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }

    private func draw(_ c: CGContext, line: CGColor) {
        let held: MouseButton = gesture == .rockRight ? .left : .right
        var body = CGRect(x: 14, y: 10, width: 16, height: 24)
        var arrow: (CGPoint, CGPoint)?
        switch gesture {
        case .left: body.origin.x = 24; arrow = (CGPoint(x: 18, y: 22), CGPoint(x: 4, y: 22))
        case .right: body.origin.x = 4; arrow = (CGPoint(x: 26, y: 22), CGPoint(x: 40, y: 22))
        case .up: body.origin.x = 22; arrow = (CGPoint(x: 11, y: 30), CGPoint(x: 11, y: 14))
        case .down: body.origin.x = 22; arrow = (CGPoint(x: 11, y: 14), CGPoint(x: 11, y: 30))
        case .rockLeft, .rockRight: body.origin.y = 14
        }

        c.saveGState()
        c.addPath(mouseBody(body))
        c.clip()
        c.setFillColor(Palette.rind)
        c.fill(buttonArea(held, in: body))
        c.restoreGState()

        c.setStrokeColor(line)
        c.setLineWidth(1.5)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        c.addPath(mouseBody(body))
        let seam = buttonArea(.left, in: body).maxY
        c.move(to: CGPoint(x: body.minX, y: seam))
        c.addLine(to: CGPoint(x: body.maxX, y: seam))
        c.move(to: CGPoint(x: body.midX, y: body.minY))
        c.addLine(to: CGPoint(x: body.midX, y: seam))
        c.strokePath()

        if let arrow {
            c.setLineWidth(2)
            drawArrow(c, from: arrow.0, to: arrow.1, head: 6)
        } else {
            // Short rays above the clicked button.
            let x = held == .left ? body.maxX : body.minX
            let out: CGFloat = held == .left ? 1 : -1
            for (from, to) in [(CGPoint(x: 0, y: -1), CGPoint(x: 2, y: -6)), (CGPoint(x: 3, y: 3), CGPoint(x: 8, y: 1))] {
                c.move(to: CGPoint(x: x + out * from.x, y: body.minY + from.y))
                c.addLine(to: CGPoint(x: x + out * to.x, y: body.minY + to.y))
            }
            c.strokePath()
        }
    }
}
