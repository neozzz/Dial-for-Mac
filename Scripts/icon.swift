// Run from the repository root with "swift Scripts/icon.swift".
import AppKit

func color(_ hex:Int, _ alpha:CGFloat = 1) -> NSColor {
    NSColor(srgbRed:CGFloat(hex >> 16)/255, green:CGFloat((hex >> 8)&255)/255, blue:CGFloat(hex&255)/255, alpha:alpha)
}
func rect(_ size:CGFloat, _ y:CGFloat=512) -> NSRect {
    NSRect(x:512-size/2,y:y-size/2,width:size,height:size)
}
func disc(_ size:CGFloat,_ y:CGFloat=512) -> NSBezierPath { NSBezierPath(ovalIn:rect(size,y)) }
func shade(_ path:NSBezierPath,_ stops:[Int],_ angle:CGFloat = -65) {
    NSGradient(colors:stops.map {color($0)})!.draw(in:path,angle:angle)
}
func render(_ pixels:Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let ctx = NSGraphicsContext(bitmapImageRep:bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    defer { NSGraphicsContext.restoreGraphicsState() }
    let g = ctx.cgContext
    g.scaleBy(x:CGFloat(pixels)/1024,y:CGFloat(pixels)/1024)
    let tile = NSBezierPath(roundedRect:rect(824),xRadius:187,yRadius:187)
    g.saveGState()
    g.setShadow(offset:CGSize(width:0,height:-12),blur:25,color:color(0x000000,0.42).cgColor)
    color(0x121628).setFill(); tile.fill()
    g.restoreGState()
    shade(tile,[0x485c85,0x1b2748,0x0b1124])
    color(0xffffff,0.21).setStroke(); tile.lineWidth=4; tile.stroke()
    g.saveGState()
    g.setShadow(offset:CGSize(width:0,height:-22),blur:34,color:color(0x000000,0.85).cgColor)
    color(0x040917).setFill(); disc(654,494).fill()
    g.restoreGState()
    shade(disc(640,509),[0xbabdc9,0x787f95,0xe0e4eb,0x989eb0,0x565f74],0)
    shade(disc(640,535),[0xffffff,0x969eae,0xf2f6ff])
    shade(disc(630,535),[0xffffff,0xe1e5eb,0xa9b1c2])
    let count = pixels >= 128 ? 36 : 12
    for i in 0..<count {
        if i == 0 || (pixels < 32 && i != 1) { continue }
        g.saveGState()
        g.translateBy(x:512,y:535)
        g.rotate(by:-CGFloat(i)*2*CGFloat.pi/CGFloat(count))
        let major = i % (count/12) == 0
        let tick = NSBezierPath()
        tick.lineCapStyle = .round
        tick.lineWidth = major ? 11 : 6
        tick.move(to:NSPoint(x:0,y:major ? 236 : 253))
        tick.line(to:NSPoint(x:0,y:273))
        color(0x43506a,major ? 0.72 : 0.38).setStroke()
        tick.stroke()
        g.restoreGState()
    }
    let marker = NSBezierPath(roundedRect:NSRect(x:490,y:693,width:44,height:131),xRadius:22,yRadius:22)
    shade(marker,[0x1938df,0x318cff],90)
    g.saveGState()
    g.setShadow(offset:.zero,blur:22,color:color(0x35bbff).cgColor)
    tile.addClip()
    let arc = NSBezierPath()
    arc.appendArc(withCenter:NSPoint(x:512,y:522),radius:365,startAngle:52,endAngle:128)
    arc.lineCapStyle = .round; arc.lineWidth = 28
    color(0x61e6ff).setStroke(); arc.stroke()
    g.restoreGState()
    return bitmap.representation(using:.png,properties:[:])!
}
let folder = URL(fileURLWithPath:".build/Dial.iconset")
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let suffix = scale == 1 ? "" : "@2x"
        let data = render(size*scale)
        try data.write(to:folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
        if size*scale == 1024 { try data.write(to:URL(fileURLWithPath:"Artwork/Dial.png")) }
    }
}
