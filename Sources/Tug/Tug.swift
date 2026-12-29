import CoreGraphics

/// What he is doing and where he stands. No drawing and no AppKit, so it can be tested.
struct Tug {
    enum Phase { case hidden, arriving, throwing, pulling, waiting, showing, waving, leaving }
    enum Reason { case needsYou, done }

    static let twirl: CGFloat = 0.8
    static let flight: CGFloat = 0.25
    static let standoff: CGFloat = 150
    static let ropeReach: CGFloat = 260
    static let offscreen: CGFloat = 280
    /// How long he pulls before he sits down.
    static let patience: CGFloat = 60
    /// How long he shows that Claude is done.
    static let linger: CGFloat = 12

    private(set) var phase = Phase.hidden
    private(set) var reason = Reason.needsYou
    /// Reduce Motion is on: he appears and disappears without running, throwing or pulling.
    private(set) var calm = false
    private(set) var t: CGFloat = 0
    private(set) var x: CGFloat = 0
    private(set) var facing: CGFloat = 1
    private(set) var turn: CGFloat = 1
    private(set) var speed: CGFloat = 0
    private(set) var stride: CGFloat = 0
    private(set) var lean: CGFloat = 0
    private(set) var signWidth: CGFloat = 0
    private(set) var bounds = CGRect.zero
    private(set) var cursor = CGPoint.zero

    /// 0 to 1, peaking once per pull.
    var heave: CGFloat {
        guard phase == .pulling, !cursorIsClose else { return 0 }
        let s = max(0, sin(t * 5))
        return s * s
    }

    /// He stops pulling when you come to him, so you can click him.
    var cursorIsClose: Bool { abs(cursor.x - x) < 70 }

    private var nearestEdge: CGFloat { x < bounds.midX ? bounds.minX - Self.offscreen : bounds.maxX + Self.offscreen }

    private var destination: CGFloat {
        let fromLeft = x < cursor.x
        if reason == .done {
            let margin = signWidth / 2 + 60
            return min(max(x, bounds.minX + margin), bounds.maxX - margin)
        }
        // The sign hangs behind him, so leave room for it on the side away from the cursor.
        let left = cursor.x - Self.standoff, right = cursor.x + Self.standoff
        let leftFits = left - signWidth > bounds.minX, rightFits = right + signWidth < bounds.maxX
        return (fromLeft && leftFits) || !rightFits ? left : right
    }

    mutating func summon(_ reason: Reason, signWidth: CGFloat, cursor: CGPoint, bounds: CGRect, calm: Bool = false) {
        if phase == .hidden || bounds != self.bounds {
            x = cursor.x < bounds.midX ? bounds.minX - Self.offscreen : bounds.maxX + Self.offscreen
            facing = x < cursor.x ? 1 : -1
            turn = facing
        }
        (self.reason, self.signWidth, self.cursor, self.bounds, self.calm) = (reason, signWidth, cursor, bounds, calm)
        guard calm else { return enter(.arriving) }
        x = destination
        faceCursor()
        (turn, lean, speed) = (facing, 0, 0)
        enter(reason == .done ? .showing : .waiting)
    }

    mutating func dismiss() {
        if calm { return enter(.hidden) }
        if phase != .hidden && phase != .leaving && phase != .waving { enter(.waving) }
    }

    mutating func step(_ elapsed: CGFloat, cursor: CGPoint) {
        guard phase != .hidden else { return }
        let dt = min(elapsed, 0.05)
        self.cursor = cursor
        t += dt
        let before = x

        switch phase {
        case .hidden: break
        case .arriving:
            if walk(to: destination, at: reason == .done ? 230 : 560, dt) {
                enter(reason == .done ? .showing : .throwing)
            }
        case .throwing:
            faceCursor()
            if t > Self.twirl + Self.flight { enter(.pulling) }
        case .pulling:
            faceCursor()
            let excess = abs(cursor.x - x) - Self.ropeReach
            if t > Self.patience { enter(.waiting) }
            else if excess > 0 { x += (cursor.x > x ? 1 : -1) * min(excess, excess * 9 * dt) }
        case .waiting: break
        case .showing:
            // Don't walk off while you are reaching for him.
            let reaching = abs(cursor.x - x) < 110 && cursor.y < bounds.minY + 220
            if t > Self.linger, !reaching { enter(calm ? .hidden : .leaving) }
        case .waving:
            if t > 0.9 { enter(.leaving) }
        case .leaving:
            if walk(to: nearestEdge, at: reason == .done ? 230 : 560, dt) { enter(.hidden) }
        }

        speed = dt > 0 ? (x - before) / dt : 0
        if phase == .arriving || phase == .leaving { stride += abs(x - before) * .pi / 34 }
        let ease = 1 - exp(-12 * dt)
        lean += (targetLean - lean) * ease
        turn += (facing - turn) * ease
    }

    private var targetLean: CGFloat {
        switch phase {
        case .arriving, .leaving: return reason == .done ? 0.06 : 0.28
        case .pulling where !cursorIsClose: return abs(speed) > 40 ? -0.75 : -0.35 - 0.35 * heave
        default: return 0
        }
    }

    private mutating func enter(_ next: Phase) { phase = next; t = 0 }

    private mutating func faceCursor() {
        if abs(cursor.x - x) > 20 { facing = cursor.x > x ? 1 : -1 }
    }

    private mutating func walk(to goal: CGFloat, at pace: CGFloat, _ dt: CGFloat) -> Bool {
        let gap = goal - x
        if abs(gap) <= pace * dt { x = goal; return true }
        facing = gap > 0 ? 1 : -1
        x += facing * pace * dt
        return false
    }
}
