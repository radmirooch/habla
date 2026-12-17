import AppKit
let base = "Assets.xcassets/AppIcon.appiconset"
try FileManager.default.createDirectory(atPath:base,withIntermediateDirectories:true)
try FileManager.default.createDirectory(atPath:".build/Habla.iconset",withIntermediateDirectories:true)
func draw(_ n:Int,_ name:String,mac:Bool) throws {
    let image = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:mac ? 4:3,hasAlpha:mac,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:image)
    let s = CGFloat(n)/1024
    let t = NSAffineTransform()
    t.scale(by:s)
    t.concat()
    let tile = mac ? NSRect(x:56,y:56,width:912,height:912) : NSRect(x:0,y:0,width:1024,height:1024)
    let r:CGFloat = mac ? 205 : 0
    NSGradient(starting:NSColor(srgbRed:0.02,green:0.27,blue:0.28,alpha:1),ending:NSColor(srgbRed:0.02,green:0.68,blue:0.55,alpha:1))!.draw(in:NSBezierPath(roundedRect:tile,xRadius:r,yRadius:r),angle:65)
    NSColor.white.setFill()
    NSBezierPath(roundedRect:NSRect(x:190,y:285,width:644,height:500),xRadius:164,yRadius:164).fill()
    let p = NSBezierPath()
    p.move(to:NSPoint(x:338,y:335));p.line(to:NSPoint(x:316,y:186));p.line(to:NSPoint(x:525,y:320));p.close();p.fill()
    for (i,h) in [90,175,292,150,95].enumerated() {
        (i == 2 ? NSColor(srgbRed:0.99,green:0.39,blue:0.24,alpha:1):NSColor(srgbRed:0.01,green:0.46,blue:0.42,alpha:1)).setFill()
        NSBezierPath(roundedRect:NSRect(x:319+84*i,y:536-h/2,width:50,height:h),xRadius:25,yRadius:25).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    try image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:name))
}
try draw(1024,base+"/Habla.png",mac:false)
for i in [16,32,128,256,512] {
    for j in [1,2] { try draw(i*j,".build/Habla.iconset/icon_\(i)x\(i)\(j==2 ? "@2x":"").png",mac:true) }
}
