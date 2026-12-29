import AppKit
import ImageIO

/// `Tug --preview out.gif` plays a scripted scene without touching the screen.
func preview(to url: URL) throws {
    let size = CGSize(width: 760, height: 400), fps = 25
    let view = TugView(frame: CGRect(origin: .zero, size: size))
    var tug = Tug()
    var cursor = CGPoint(x: 330, y: 270)
    let bounds = CGRect(origin: .zero, size: size)
    func call(_ reason: Tug.Reason, _ message: String) {
        view.setSign(message, scale: 1)
        tug.summon(reason, signWidth: view.signSize.width, cursor: cursor, bounds: bounds)
    }
    call(.needsYou, "my-app: can I run npm test?")

    let frames = fps * 17
    guard let gif = CGImageDestinationCreateWithURL(url as CFURL, "com.compuserve.gif" as CFString, frames, nil) else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    for i in 0..<frames {
        let s = CGFloat(i) / CGFloat(fps)
        if s > 5, s < 6 { cursor.x += 8 }                       // drag him along
        if s > 7.5, s < 8.3 { cursor = mix(cursor, CGPoint(x: tug.x, y: 60), 0.2) }
        if i == Int(8.6 * Double(fps)) { tug.dismiss() }
        if i == Int(11 * Double(fps)) { call(.done, "my-app: done!") }
        tug.step(1 / CGFloat(fps), cursor: cursor)
        view.show(tug)

        let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0.87, green: 0.91, blue: 0.94, alpha: 1))
        ctx.fill(bounds)
        ctx.setFillColor(CGColor(red: 0.16, green: 0.18, blue: 0.23, alpha: 1))
        ctx.fill(CGRect(x: 520, y: 0, width: 240, height: 400))
        if view.layer?.isHidden == false { view.layer?.render(in: ctx) }
        let arrow = [(0, 0), (0, -17), (4, -13), (7, -19), (9.5, -18), (7, -12), (12, -12)].map { cursor + CGPoint(x: $0.0, y: $0.1) }
        ctx.addLines(between: arrow)
        ctx.closePath()
        ctx.setFillColor(.black)
        ctx.setStrokeColor(.white)
        ctx.setLineWidth(1.5)
        ctx.drawPath(using: .fillStroke)
        CGImageDestinationAddImage(gif, ctx.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / Double(fps)]] as CFDictionary)
    }
    guard CGImageDestinationFinalize(gif) else { throw CocoaError(.fileWriteUnknown) }
}
