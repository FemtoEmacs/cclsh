import AppKit
// Exact pixel dimensions must not depend on the display's Retina scale.
let directory=CommandLine.arguments[1]
let output=CommandLine.arguments[2]
var images=[Int:Data]()
func bigEndian(_ n:Int)->Data {
 var v=UInt32(n).bigEndian
 return withUnsafeBytes(of:&v) { Data($0) }
}
try! FileManager.default.createDirectory(atPath:directory,withIntermediateDirectories:true)
for pixels in [16,32,64,128,256,512,1024] {
 let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,
 pixelsHigh:pixels,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,
 isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
 NSGraphicsContext.saveGraphicsState()
 NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bitmap)!
 NSGraphicsContext.current!.cgContext.clear(
 CGRect(x:0,y:0,width:pixels,height:pixels))
 let scale=CGFloat(pixels)/512
 NSAffineTransform().concat()
 let transform=NSAffineTransform();transform.scale(by:scale);transform.concat()
 NSColor(calibratedRed:0.11,green:0.14,blue:0.20,alpha:1).setFill()
 NSBezierPath(roundedRect:NSRect(x:18,y:18,width:476,height:476),xRadius:94,yRadius:94).fill()
 NSColor(calibratedRed:0.22,green:0.27,blue:0.36,alpha:1).setFill()
 NSBezierPath(roundedRect:NSRect(x:46,y:60,width:420,height:390),xRadius:30,yRadius:30).fill()
 let dotColors:[NSColor]=[.systemRed,.systemYellow,.systemGreen]
 for i in 0..<3 {dotColors[i].setFill();NSBezierPath(ovalIn:NSRect(x:72+i*34,y:402,width:19,height:19)).fill()}
 let attributes:[NSAttributedString.Key:Any]=[.font:NSFont.monospacedSystemFont(ofSize:180,weight:.semibold),.foregroundColor:NSColor(calibratedRed:0.60,green:0.91,blue:0.64,alpha:1)]
 ("λ" as NSString).draw(at:NSPoint(x:86,y:130),withAttributes:attributes)
 let purple:[NSAttributedString.Key:Any]=[.font:NSFont.monospacedSystemFont(ofSize:150,weight:.medium),.foregroundColor:NSColor(calibratedRed:0.82,green:0.64,blue:0.95,alpha:1)]
 (">" as NSString).draw(at:NSPoint(x:270,y:142),withAttributes:purple)
 NSGraphicsContext.restoreGraphicsState()
 let png=bitmap.representation(using:.png,properties:[:])!
 images[pixels]=png
 if [16,32,128,256,512].contains(pixels) {try! png.write(to:URL(fileURLWithPath:"\(directory)/icon_\(pixels)x\(pixels).png"))}
 if [32,64,256,512,1024].contains(pixels) {let half=pixels/2;try! png.write(to:URL(fileURLWithPath:"\(directory)/icon_\(half)x\(half)@2x.png"))}
}

// Write the PNG-based ICNS container directly; iconutil need not encode it.
// Retina entries supply the small sizes without legacy icp4/icp5 formats.
let entries:[(String,Int)]=[("ic11",32),("ic12",64),("ic07",128),
 ("ic08",256),("ic13",256),("ic09",512),("ic14",512),("ic10",1024)]
var body=Data()
for (kind,pixels) in entries {
 let png=images[pixels]!
 body.append(kind.data(using:.ascii)!)
 body.append(bigEndian(png.count+8))
 body.append(png)
}
var icon=Data("icns".utf8)
icon.append(bigEndian(body.count+8))
icon.append(body)
try! icon.write(to:URL(fileURLWithPath:output),options:.atomic)
