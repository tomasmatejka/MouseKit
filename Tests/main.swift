import CoreGraphics
import Foundation

var failures = 0
func expect<T: Equatable>(_ actual: T, _ expected: T, _ name: String) {
    if actual == expected { print("ok   \(name)") } else {
        failures += 1
        print("FAIL \(name): got \(actual), expected \(expected)")
    }
}

/// Feeds the events to a fresh recognizer and returns every verdict.
func play(_ events: [(CGEventType, Double, Double)]) -> [Verdict] {
    var r = GestureRecognizer()
    return events.map { r.handle($0.0, dx: $0.1, dy: $0.2) }
}
func stroke(_ moves: [(Double, Double)]) -> Verdict {
    play([(.rightMouseDown, 0, 0)] + moves.map { (.rightMouseDragged, $0.0, $0.1) } + [(.rightMouseUp, 0, 0)]).last!
}

// Gestures
expect(stroke([]), .click, "plain right click")
expect(stroke([(3, -4), (2, 1)]), .click, "right click with a shaky hand")
expect(stroke([(-30, 4), (-30, 5)]), .perform(.left), "left")
expect(stroke([(30, -9), (30, 5)]), .perform(.right), "right")
expect(stroke([(5, -30), (5, -30)]), .perform(.up), "up")
expect(stroke([(5, 30), (-5, 30)]), .perform(.down), "down")
expect(stroke(Array(repeating: (-1, 0), count: 25)), .perform(.left), "slow left")
expect(stroke([(60, 0), (-58, 0)]), .swallow, "moved out and back cancels")

expect(play([(.rightMouseDown, 0, 0), (.leftMouseDown, 0, 0), (.leftMouseDragged, 40, 0), (.leftMouseUp, 0, 0), (.rightMouseUp, 0, 0)]),
       [.swallow, .perform(.rockLeft), .swallow, .swallow, .swallow], "rock left")
expect(play([(.rightMouseDown, 0, 0), (.leftMouseDown, 0, 0), (.rightMouseUp, 0, 0), (.leftMouseUp, 0, 0), (.leftMouseDown, 0, 0), (.leftMouseUp, 0, 0)]),
       [.swallow, .perform(.rockLeft), .swallow, .swallow, .pass, .pass], "rock left, right released first")
expect(play([(.leftMouseDown, 0, 0), (.rightMouseDown, 0, 0), (.rightMouseDragged, 50, 0), (.rightMouseUp, 0, 0), (.leftMouseUp, 0, 0)]),
       [.pass, .perform(.rockRight), .swallow, .swallow, .pass], "rock right")
expect(play([(.leftMouseDown, 0, 0), (.leftMouseDragged, 90, 0), (.leftMouseUp, 0, 0), (.rightMouseDown, 0, 0), (.rightMouseUp, 0, 0)]),
       [.pass, .pass, .pass, .swallow, .click], "left drag is untouched")
expect(play([(.rightMouseUp, 0, 0)]), [.pass], "release without a press")

// Extra buttons
func press(_ events: [(CGEventType, Int, Bool)]) -> [String] {
    var b = ExtraButtons()
    return events.map { let r = b.handle($0.0, button: $0.1, hasAction: $0.2); return r.fire ? "fire" : r.swallow ? "swallow" : "pass" }
}
expect(press([(.otherMouseDown, 3, true), (.otherMouseDragged, 3, true), (.otherMouseUp, 3, true)]),
       ["fire", "swallow", "swallow"], "side button with an action")
expect(press([(.otherMouseDown, 2, false), (.otherMouseDragged, 2, false), (.otherMouseUp, 2, false)]),
       ["pass", "pass", "pass"], "middle button left alone")
expect(press([(.otherMouseDown, 3, true), (.otherMouseDown, 2, false), (.otherMouseUp, 2, false), (.otherMouseUp, 3, true)]),
       ["fire", "pass", "pass", "swallow"], "two buttons at once")
expect(press([(.otherMouseDown, 4, true), (.otherMouseUp, 4, false)]),
       ["fire", "swallow"], "action removed while held")
expect(press([(.otherMouseDown, 4, false), (.otherMouseUp, 4, true)]),
       ["pass", "pass"], "action added while held")

// Scrolling
func wheel(_ v: Int32, _ h: Int32 = 0, phase: Int64 = 0, momentum: Int64 = 0, invert: Bool = true, lines: Int? = 3) -> [Int64] {
    let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: v, wheel2: h, wheel3: 0)!
    e.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
    e.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
    adjustScroll(e, invert: invert, linesPerNotch: lines)
    return [e.getIntegerValueField(.scrollWheelEventDeltaAxis1), e.getIntegerValueField(.scrollWheelEventDeltaAxis2),
            e.getIntegerValueField(.scrollWheelEventPointDeltaAxis1).signum()]
}
expect(wheel(1), [-3, 0, -1], "slow notch: inverted, 3 lines")
expect(wheel(17), [-3, 0, -1], "fast notch: same 3 lines")
expect(wheel(17, lines: 5), [-5, 0, -1], "five lines per notch")
expect(wheel(-17), [3, 0, 1], "other direction")
expect(wheel(0, 5), [0, -3, 0], "horizontal wheel")
expect(wheel(7, phase: 2), [7, 0, 1], "trackpad untouched")
expect(wheel(7, momentum: 2), [7, 0, 1], "trackpad momentum untouched")
expect(wheel(7, lines: nil), [-7, 0, -1], "inversion only")
expect(wheel(7, invert: false), [3, 0, 1], "constant speed only")
expect(wheel(7, invert: false, lines: nil), [7, 0, 1], "both off")

// Smooth scrolling
func glide(_ notches: [Double], fps: Double = 60) -> [Int] {
    var m = GlideMotion()
    notches.forEach { m.add(x: 0, y: $0) }
    var steps: [Int] = []
    while !m.isDone, steps.count < 1000 { steps.append(m.step(1 / fps).y) }
    return steps
}
for fps in [60.0, 120.0] {
    let steps = glide([-105], fps: fps)
    expect(steps.reduce(0, +), -105, "one notch covers its whole distance at \(Int(fps)) Hz")
    expect(steps.allSatisfy { $0 < 0 }, true, "never moves back at \(Int(fps)) Hz")
    expect(zip(steps, steps.dropFirst()).allSatisfy { $0 <= $1 }, true, "only slows down at \(Int(fps)) Hz")
    expect((0.2...0.6).contains(Double(steps.count) / fps), true, "takes a fraction of a second at \(Int(fps)) Hz (\(steps.count) frames)")
}
expect(glide([35, 35, 35]).reduce(0, +), 105, "notches add up")
expect(glide([105, -35]).reduce(0, +), -35, "turning back cancels the rest")
expect(glide([0.3]).reduce(0, +), 0, "less than half a pixel ends")

func lines(continuous: Int64 = 0, flags: CGEventFlags = []) -> [Double]? {
    let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: -3, wheel2: 1, wheel3: 0)!
    e.setIntegerValueField(.scrollWheelEventIsContinuous, value: continuous)
    e.flags = flags
    return glideLines(e).map { [$0.x, $0.y] }
}
expect(lines(), [1, -3], "wheel notch is smoothed")
expect(lines(continuous: 1), nil, "pixel scrolling is not smoothed")
expect(lines(flags: .maskCommand), nil, "wheel with Command is not smoothed")

print(failures == 0 ? "all passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
