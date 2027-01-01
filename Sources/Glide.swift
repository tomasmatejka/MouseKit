import AppKit

/// Marks the scroll events MouseKit posts itself, so that its own event tap lets them through.
let glideMarker: Int64 = 0x4D4B_474C

/// Plays the distance of wheel notches as small pixel scrolls, one per screen refresh.
final class Glide: NSObject {
    private var motion = GlideMotion()
    private var link: CADisplayLink?
    private var lastFrame = 0.0
    private let emit: (_ x: Int, _ y: Int) -> Void

    init(emit: @escaping (_ x: Int, _ y: Int) -> Void = Glide.post) {
        self.emit = emit
    }

    func add(linesX: Double, linesY: Double) {
        motion.add(x: linesX * GlideMotion.pixelsPerLine, y: linesY * GlideMotion.pixelsPerLine)
        // A link of a disconnected or sleeping screen never fires again, so a silent one is replaced.
        if link != nil, CACurrentMediaTime() - lastFrame < 0.25 { return }
        link?.invalidate()
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else { return stop() }
        link = screen.displayLink(target: self, selector: #selector(frame))
        lastFrame = CACurrentMediaTime()
        link?.add(to: .main, forMode: .common)
    }

    func stop() {
        link?.invalidate()
        link = nil
        motion = GlideMotion()
    }

    @objc private func frame() {
        let now = CACurrentMediaTime()
        let step = motion.step(now - lastFrame)
        lastFrame = now
        if step.x != 0 || step.y != 0 { emit(step.x, step.y) }
        if motion.isDone { stop() }
    }

    static func event(_ x: Int, _ y: Int) -> CGEvent? {
        let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(y), wheel2: Int32(x), wheel3: 0)
        e?.setIntegerValueField(.eventSourceUserData, value: glideMarker)
        return e
    }

    private static func post(_ x: Int, _ y: Int) {
        event(x, y)?.post(tap: .cgSessionEventTap)
    }
}
