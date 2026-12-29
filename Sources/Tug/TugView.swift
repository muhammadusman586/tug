import AppKit

/// Draws him with shape layers, so a full-screen window never repaints its pixels.
final class TugView: NSView {
    var onClick: () -> Void = {}
    private(set) var signSize = CGSize.zero

    private let ropeHalo = CAShapeLayer(), rope = CAShapeLayer()
    private let stick = CAShapeLayer(), card = CALayer(), text = CATextLayer()
    private let bodyHalo = CAShapeLayer(), body = CAShapeLayer()
    private let head = CAShapeLayer(), eyes = CAShapeLayer(), scarf = CAShapeLayer()

    private static let ink = NSColor(red: 0.13, green: 0.12, blue: 0.15, alpha: 1).cgColor
    private static let paper = NSColor(red: 1, green: 0.985, blue: 0.94, alpha: 1).cgColor
    private static let red = NSColor(red: 0.90, green: 0.25, blue: 0.21, alpha: 1).cgColor
    private static let hemp = NSColor(red: 0.76, green: 0.54, blue: 0.27, alpha: 1).cgColor
    private static let font = NSFont(name: "Noteworthy-Bold", size: 15) ?? .boldSystemFont(ofSize: 15)

    override init(frame: NSRect) {
        super.init(frame: frame)
        let root = CALayer()
        layer = root
        wantsLayer = true

        func line(_ l: CAShapeLayer, _ color: CGColor, _ width: CGFloat) {
            (l.strokeColor, l.lineWidth, l.fillColor, l.lineCap, l.lineJoin) = (color, width, nil, .round, .round)
        }
        line(stick, Self.hemp, 4)
        line(bodyHalo, Self.paper, 10)
        line(body, Self.ink, 5)
        line(head, Self.ink, 4)
        head.fillColor = Self.paper
        eyes.fillColor = Self.ink
        line(scarf, Self.red, 6)
        line(ropeHalo, Self.paper, 6)
        line(rope, Self.hemp, 3)

        card.backgroundColor = Self.paper
        card.borderColor = Self.ink
        card.borderWidth = 2.5
        card.cornerRadius = 7
        text.isWrapped = true
        text.alignmentMode = .center
        card.addSublayer(text)
        [stick, card, bodyHalo, body, head, eyes, scarf, ropeHalo, rope].forEach(root.addSublayer)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick() }

    func setSign(_ message: String, scale: CGFloat) {
        let words = NSAttributedString(string: message, attributes: [.font: Self.font, .foregroundColor: NSColor(cgColor: Self.ink)!])
        let fit = words.boundingRect(with: CGSize(width: 190, height: 66), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        let size = CGSize(width: ceil(fit.width) + 4, height: ceil(fit.height))
        signSize = CGSize(width: size.width + 24, height: size.height + 14)
        text.string = words
        text.contentsScale = scale
        text.truncationMode = .end
        card.bounds = CGRect(origin: .zero, size: signSize)
        text.frame = CGRect(x: 12, y: 7, width: size.width, height: size.height)
    }

    /// True over him or his sign, which is the only place clicks should land.
    func isOver(_ p: CGPoint, _ tug: Tug) -> Bool {
        guard tug.phase != .hidden else { return false }
        let him = CGRect(x: tug.x - 32, y: tug.bounds.minY, width: 64, height: 108)
        return him.contains(p) || card.frame.contains(p)
    }

    func show(_ tug: Tug) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        layer?.isHidden = tug.phase == .hidden
        guard tug.phase != .hidden else { return }
        let pose = Pose(tug)

        let limbs = CGMutablePath()
        limbs.addLines(between: [pose.shoulder, pose.hip])
        for i in 0..<2 {
            limbs.addLines(between: [pose.hip, pose.knees[i], pose.feet[i], pose.feet[i] + CGPoint(x: tug.facing * 6, y: 0)])
            limbs.addLines(between: [pose.shoulder, pose.elbows[i], pose.hands[i]])
        }
        body.path = limbs
        bodyHalo.path = limbs

        let r = Pose.headRadius
        head.path = CGPath(ellipseIn: CGRect(x: pose.head.x - r, y: pose.head.y - r, width: r * 2, height: r * 2), transform: nil)
        let look = [.pulling, .throwing, .waiting].contains(tug.phase) ? tug.cursor - pose.head : CGPoint(x: tug.facing * 100, y: 0)
        let gaze = look * (4.5 / max(1, hypot(look.x, look.y)))
        let blink: CGFloat = tug.t.truncatingRemainder(dividingBy: 2.7) > 2.58 || tug.heave > 0.6 ? 1.2 : 4.6
        let face = CGMutablePath()
        for dx: CGFloat in [-3.6, 3.6] {
            face.addEllipse(in: CGRect(x: pose.head.x + gaze.x + dx - 1.7, y: pose.head.y + gaze.y - blink / 2, width: 3.4, height: blink))
        }
        eyes.path = face

        let neck = pose.shoulder + CGPoint(x: 0, y: 1)
        let wind = -tug.facing * (9 + min(12, abs(tug.speed) / 45))
        let flap = tug.calm ? 0 : sin(tug.t * 11) * (abs(tug.speed) > 40 ? 5 : 1.5)
        let cloth = CGMutablePath()
        cloth.addLines(between: [neck + CGPoint(x: -5, y: 0), neck + CGPoint(x: 5, y: 0)])
        cloth.move(to: neck)
        cloth.addQuadCurve(to: neck + CGPoint(x: wind, y: -11 + min(9, abs(tug.speed) / 60) + flap), control: neck + CGPoint(x: wind * 0.6, y: 2))
        scarf.path = cloth

        drawSign(tug, pose)
        drawRope(pose)
    }

    private func drawSign(_ tug: Tug, _ pose: Pose) {
        let shown = tug.reason == .needsYou || tug.phase == .arriving || tug.phase == .showing || tug.phase == .waving
        card.isHidden = !shown
        stick.isHidden = !shown || tug.reason == .done
        guard shown else { return }
        let overhead = tug.reason == .done
        let tilt = overhead ? (tug.calm ? 0 : sin(tug.t * 4) * 0.05) : -tug.turn * tug.lean * 0.35
        let foot = overhead ? pose.shoulder + CGPoint(x: 0, y: 30) : pose.shoulder
        let top = foot + CGPoint(x: -sin(tilt), y: cos(tilt)) * (overhead ? 0 : 48)
        // Hang the sign behind him, clear of the rope.
        var middle = top.x - (overhead ? 0 : tug.turn * (signSize.width / 2 - 14))
        if [.pulling, .throwing, .waiting].contains(tug.phase) {
            middle = min(max(middle, tug.bounds.minX + signSize.width / 2 + 4), tug.bounds.maxX - signSize.width / 2 - 4)
        }
        card.position = CGPoint(x: middle, y: top.y + signSize.height / 2 - 2)
        card.transform = CATransform3DMakeRotation(tilt, 0, 0, 1)
        let pole = CGMutablePath()
        pole.addLines(between: [foot, top + CGPoint(x: 0, y: 6)])
        stick.path = pole
    }

    private func drawRope(_ pose: Pose) {
        guard let loop = pose.loop else { rope.path = nil; ropeHalo.path = nil; return }
        let size = pose.loopSize, hand = pose.hands[0]
        let toHand = atan2((hand.y - loop.y) / size.height, (hand.x - loop.x) / size.width)
        let knot = loop + CGPoint(x: cos(toHand) * size.width, y: sin(toHand) * size.height)
        let path = CGMutablePath()
        path.addEllipse(in: CGRect(x: loop.x - size.width, y: loop.y - size.height, width: size.width * 2, height: size.height * 2))
        path.move(to: knot)
        path.addQuadCurve(to: hand, control: mix(knot, hand, 0.5) + CGPoint(x: 0, y: -pose.sag * 2))
        path.addLine(to: pose.hands[1])
        path.addQuadCurve(to: pose.hands[1] + CGPoint(x: -4, y: -26), control: pose.hands[1] + CGPoint(x: 8, y: -14))
        rope.path = path
        ropeHalo.path = path
    }
}
