import CoreGraphics
import Foundation
import ImageIO

@main struct Render {
    static func main() throws {
        let args = CommandLine.arguments
        let scene = try Scene(url: URL(fileURLWithPath: args[1]))
        let icon = args[2] == "icon"
        let n = icon ? 1024 : 960
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let flags = CGImageAlphaInfo.premultipliedLast.rawValue
        let ctx = CGContext(
            data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: space, bitmapInfo: flags)!
        let box = CGRect(x: 0, y: 0, width: n, height: n)
        if icon {
            scene.draw(ctx, center: CGPoint(x: 512, y: 512), size: 817, action: Action(), height: 817)
            let dest = CGImageDestinationCreateWithURL(
                URL(fileURLWithPath: args[3]) as CFURL, "public.png" as CFString, 1, nil)!
            CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
            precondition(CGImageDestinationFinalize(dest))
            return
        }
        ctx.gradient(
            CGPath(rect: box, transform: nil), CGPoint(x: 120, y: 960), CGPoint(x: 870, y: 120),
            [color(0x162C53), color(0x2A7B90), color(0x102744)])
        let glow = CGGradient(
            colorsSpace: space, colors: [color(0x73DAC5, 0.48), color(0x61BCD3, 0)] as CFArray, locations: nil)!
        ctx.drawRadialGradient(
            glow, startCenter: CGPoint(x: 916, y: 900), startRadius: 0,
            endCenter: CGPoint(x: 916, y: 900), endRadius: 690, options: [])
        for j in 0..<3 {
            let v = CGFloat(j)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: 560 - 128 * v))
            path.addCurve(
                to: CGPoint(x: 960, y: 288 + 132 * v), control1: CGPoint(x: 288, y: 498 - 173 * v),
                control2: CGPoint(x: 735, y: -65 + 146 * v))
            path.addLine(to: CGPoint(x: 960, y: 0))
            path.addLine(to: .zero)
            path.closeSubpath()
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: 21), blur: 90, color: color(0x030D23, 0.26))
            ctx.paint(path, color(0x102035, 0.21))
            ctx.restoreGState()
            ctx.gradient(
                path, CGPoint(x: 0, y: 292), CGPoint(x: 888, y: 170), [color(0x6BCDCB, 0.14), color(0x122340, 0.68)])
        }
        // A close-up of the end of the Dock, with a separator and a neighboring folder.
        let bar = CGPath(
            roundedRect: CGRect(x: -300, y: 38, width: 1100, height: 226),
            cornerWidth: 79, cornerHeight: 79, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -15), blur: 38, color: color(0x08111D, 0.43))
        ctx.paint(bar, color(0x101E25))
        ctx.restoreGState()
        ctx.gradient(bar, CGPoint(x: 640, y: 264), CGPoint(x: 640, y: 38), [color(0x111F27), color(0x101C23)])
        ctx.setLineWidth(3)
        ctx.setStrokeColor(color(0xD5F8FF, 0.16))
        ctx.addPath(bar)
        ctx.strokePath()
        ctx.setLineWidth(3)
        ctx.setStrokeColor(color(0xCCF0FF, 0.35))
        ctx.move(to: CGPoint(x: 506, y: 76))
        ctx.addLine(to: CGPoint(x: 506, y: 226))
        ctx.strokePath()
        for x in [120, 348] {
            ctx.saveGState()
            ctx.translateBy(x: CGFloat(x), y: 151)
            if x == 120 { ctx.setAlpha(0.58) }
            Scene.sampleFolder(ctx, 158)
            ctx.restoreGState()
        }
        let background = ctx.makeImage()!
        let stream = FileHandle.standardOutput
        for j in 0..<180 {
            autoreleasepool {
                ctx.draw(background, in: box)
                let action = Action(elapsed: Double(j) / 60, startPoint: CGPoint(x: 192, y: 625))
                scene.draw(ctx, center: CGPoint(x: 642, y: 151), size: 184, action: action, height: 766, inDock: true)
                stream.write(Data(bytesNoCopy: ctx.data!, count: n * n * 4, deallocator: .none))
            }
        }
    }
}
