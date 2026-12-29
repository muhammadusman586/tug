import CoreGraphics

func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
func * (a: CGPoint, s: CGFloat) -> CGPoint { CGPoint(x: a.x * s, y: a.y * s) }
func mix(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint { a + (b - a) * t }

/// Where every joint is, worked out from what he is doing.
struct Pose {
    var hip = CGPoint.zero, shoulder = CGPoint.zero, head = CGPoint.zero
    var feet: [CGPoint] = [], knees: [CGPoint] = []
    var hands: [CGPoint] = [], elbows: [CGPoint] = []
    /// Centre of the lasso, or nil when he has no rope out.
    var loop: CGPoint?
    var loopSize = CGSize(width: 15, height: 9)
    var sag: CGFloat = 0

    static let leg: CGFloat = 21, arm: CGFloat = 16, torso: CGFloat = 29, headRadius: CGFloat = 12

    init(_ tug: Tug) {
        let f = tug.facing, t = tug.t
        let base = CGPoint(x: tug.x, y: tug.bounds.minY + 3)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { base + CGPoint(x: f * x, y: y) }
        let moving = tug.phase == .arriving || tug.phase == .leaving
        let straining = tug.phase == .pulling && !tug.cursorIsClose

        if moving {
            let reach: CGFloat = tug.reason == .done ? 11 : 17
            hip = at(0, 37 + 2.5 * abs(sin(tug.stride)))
            feet = [0, .pi].map { at(-cos(tug.stride + $0) * reach, max(0, sin(tug.stride + $0)) * 13) }
        } else if straining {
            hip = at(-10 - 5 * tug.heave, 31 - 4 * tug.heave)
            feet = [at(8, 0), at(20, 0)]
        } else if tug.phase == .waiting {
            hip = at(-10, 5)
            feet = [at(13, 0), at(20, 0)]
        } else {
            hip = at(0, 38 + (tug.calm ? 0 : sin(t * 3) * 0.7))
            feet = [at(-8, 0), at(8, 0)]
        }

        let up = CGPoint(x: f * sin(tug.lean), y: cos(tug.lean))
        shoulder = hip + up * Self.torso
        head = shoulder + up * (Self.headRadius + 3)

        func reachOut(_ x: CGFloat, _ y: CGFloat) -> CGPoint { shoulder + CGPoint(x: f * x, y: y) }
        switch tug.phase {
        case .throwing where t < Tug.twirl:
            hands = [reachOut(24, 18), reachOut(12, -18)]
            loop = reachOut(34, 38) + CGPoint(x: cos(t * 22) * 6, y: sin(t * 22) * 2)
            loopSize = CGSize(width: 17, height: 5)
        case .throwing:
            let k = min(1, (t - Tug.twirl) / Tug.flight)
            hands = [reachOut(28, 10), reachOut(14, -10)]
            loop = mix(reachOut(34, 38), Self.grip(tug.cursor), k)
            sag = 30 * (1 - k)
        case .pulling:
            let aim = Self.grip(tug.cursor) - shoulder
            let dir = aim * (1 / max(1, hypot(aim.x, aim.y)))
            let far = straining ? 27 - 9 * tug.heave : 20
            let chest = reachOut(9, -9) // keeps his hands off his face
            hands = [chest + dir * (far - 7), chest + dir * (far - 16)]
            loop = Self.grip(tug.cursor)
            sag = straining ? 14 * (1 - tug.heave) : 34
        case .waiting:
            hands = [reachOut(14, -14), reachOut(18, -13)]
        case .showing:
            hands = [reachOut(-17, 26), reachOut(17, 26)]
        case .waving:
            hands = [reachOut(16 + sin(t * 18) * 8, 25), reachOut(-9, -23)]
        default:
            if tug.reason == .done && tug.phase == .arriving {
                hands = [reachOut(-17, 26), reachOut(17, 26)]
            } else {
                hands = [0, .pi].map { reachOut(cos(tug.stride + $0) * 17, -17 + 5 * abs(cos(tug.stride + $0))) }
            }
        }

        knees = feet.map { Self.bend(hip, $0, Self.leg, side: f) }
        elbows = hands.map { Self.bend(shoulder, $0, Self.arm, side: -f) }
    }

    /// The middle of the arrow, rather than its tip.
    static func grip(_ cursor: CGPoint) -> CGPoint { cursor + CGPoint(x: 5, y: -9) }

    /// The joint between two equal bones. Straightens when the target is out of reach.
    static func bend(_ a: CGPoint, _ b: CGPoint, _ bone: CGFloat, side: CGFloat) -> CGPoint {
        let d = b - a, length = max(0.001, hypot(d.x, d.y))
        let out = sqrt(max(0, bone * bone - length * length / 4)) * side
        return mix(a, b, 0.5) + CGPoint(x: -d.y / length * out, y: d.x / length * out)
    }
}
