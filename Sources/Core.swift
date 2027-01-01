import CoreGraphics
import Foundation

// Pure logic, no system side effects: covered by Tests/main.swift.

enum Gesture: String, CaseIterable {
    case left, right, up, down
    case rockLeft   // right button held, left clicked
    case rockRight  // left button held, right clicked
}

enum Verdict: Equatable {
    case pass
    case swallow
    case click              // plain right click: replay the withheld press, let the release through
    case perform(Gesture)   // swallow the event and run the action
}

/// The right button press is withheld until its release decides between a click and a gesture.
struct GestureRecognizer {
    static let threshold = 20.0  // points of travel that turn a click into a gesture

    private var leftHeld = false
    private var rightHeld = false
    private var consumed = false       // this right press already fired a rocker gesture
    private var leftWithheld = false   // the left press belonged to a rocker gesture
    private var dx = 0.0, dy = 0.0, farthest = 0.0

    mutating func handle(_ type: CGEventType, dx moveX: Double = 0, dy moveY: Double = 0) -> Verdict {
        switch type {
        case .rightMouseDown:
            rightHeld = true
            consumed = leftHeld
            (dx, dy, farthest) = (0, 0, 0)
            return leftHeld ? .perform(.rockRight) : .swallow

        case .leftMouseDown:
            guard rightHeld else { leftHeld = true; return .pass }
            consumed = true
            leftWithheld = true
            return .perform(.rockLeft)

        case .leftMouseUp:
            if leftWithheld { leftWithheld = false; return .swallow }
            leftHeld = false
            return .pass

        case .rightMouseDragged, .leftMouseDragged:
            if rightHeld {
                dx += moveX
                dy += moveY
                farthest = max(farthest, abs(dx), abs(dy))
            }
            return (type == .rightMouseDragged ? rightHeld : leftWithheld) ? .swallow : .pass

        case .rightMouseUp:
            guard rightHeld else { return .pass }
            rightHeld = false
            if consumed { return .swallow }
            if farthest < Self.threshold { return .click }
            // Moved away and came back: the gesture was called off.
            if max(abs(dx), abs(dy)) < Self.threshold { return .swallow }
            if abs(dx) > abs(dy) { return .perform(dx < 0 ? .left : .right) }
            return .perform(dy < 0 ? .up : .down)  // screen Y grows downwards

        default:
            return .pass
        }
    }
}

/// The middle button and everything above it (2 = middle, 3 and 4 = usually the side buttons).
/// A button with an action is hidden from apps from its press to its release.
struct ExtraButtons {
    private var withheld: Set<Int> = []

    mutating func handle(_ type: CGEventType, button: Int, hasAction: Bool) -> (swallow: Bool, fire: Bool) {
        switch type {
        case .otherMouseDown:
            guard hasAction else { return (false, false) }
            withheld.insert(button)
            return (true, true)
        case .otherMouseUp:
            return (withheld.remove(button) != nil, false)
        default:
            return (withheld.contains(button), false)
        }
    }
}

/// Distance still to scroll. Every step covers a share of it, so the movement starts at once and eases out.
struct GlideMotion {
    static let pixelsPerLine = 35.0
    static let easing = 0.09  // seconds; about 95 % of the distance is covered in three times this

    private var x = 0.0, y = 0.0
    var isDone: Bool { x == 0 && y == 0 }

    mutating func add(x moreX: Double, y moreY: Double) {
        // Turning the wheel back takes effect at once instead of finishing the old direction first.
        x = x * moreX < 0 ? moreX : x + moreX
        y = y * moreY < 0 ? moreY : y + moreY
    }

    /// Whole pixels to scroll now; the rest stays for the next step.
    mutating func step(_ seconds: Double) -> (x: Int, y: Int) {
        let share = 1 - exp(-max(0, seconds) / Self.easing)
        func take(_ left: inout Double) -> Int {
            // At least one pixel, otherwise the tail would never end.
            let whole = abs(left) < 1 ? left.rounded() : (abs(left) * share).rounded(.up) * (left < 0 ? -1 : 1)
            left = abs(left) < 1 || abs(left - whole) < 0.5 ? 0 : left - whole
            return Int(whole)
        }
        return (take(&x), take(&y))
    }
}

/// The lines a wheel notch asks for, or nil when the event should not be smoothed: it already comes in
/// pixels, or a modifier key gives the wheel another meaning (zoom, sideways scrolling).
func glideLines(_ e: CGEvent) -> (x: Double, y: Double)? {
    guard e.getIntegerValueField(.scrollWheelEventIsContinuous) == 0,
          e.flags.isDisjoint(with: [.maskCommand, .maskControl, .maskAlternate, .maskShift]) else { return nil }
    func lines(_ line: CGEventField, _ fixed: CGEventField) -> Double {
        let whole = e.getIntegerValueField(line)
        return whole != 0 ? Double(whole) : e.getDoubleValueField(fixed)
    }
    return (lines(.scrollWheelEventDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2),
            lines(.scrollWheelEventDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1))
}

/// Rewrites a wheel event of a mouse; leaves trackpad events alone. Without `linesPerNotch` the speed stays.
func adjustScroll(_ e: CGEvent, invert: Bool, linesPerNotch: Int?) {
    // Only gesture devices (trackpad, Magic Mouse) report a phase.
    guard e.getIntegerValueField(.scrollWheelEventScrollPhase) == 0,
          e.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0 else { return }

    let axes: [(line: CGEventField, point: CGEventField, fixed: CGEventField)] = [
        (.scrollWheelEventDeltaAxis1, .scrollWheelEventPointDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1),
        (.scrollWheelEventDeltaAxis2, .scrollWheelEventPointDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2),
    ]
    let sign: Int64 = invert ? -1 : 1
    for f in axes {
        let line = e.getIntegerValueField(f.line)
        let point = e.getIntegerValueField(f.point)
        let fixed = e.getDoubleValueField(f.fixed)
        // A slow notch can have a zero line delta and still carry a fraction.
        guard let direction = [Double(line), fixed, Double(point)].first(where: { $0 != 0 }) else { continue }

        if let linesPerNotch {
            // Setting the line delta makes the system recompute the other two.
            e.setIntegerValueField(f.line, value: sign * Int64(direction > 0 ? linesPerNotch : -linesPerNotch))
        } else if invert {
            // The line delta goes first, because it overwrites the other two.
            e.setIntegerValueField(f.line, value: -line)
            e.setIntegerValueField(f.point, value: -point)
            e.setDoubleValueField(f.fixed, value: -fixed)
        }
    }
}
