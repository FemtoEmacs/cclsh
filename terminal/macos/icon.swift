import AppKit
let directory=CommandLine.arguments[1]
try! FileManager.default.createDirectory(atPath:directory,withIntermediateDirectories:true)
for pixels in [16,32,64,128,256,512,1024] {
 let image=NSImage(size:NSSize(width:pixels,height:pixels));image.lockFocus()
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
 image.unlockFocus()
 let bitmap=NSBitmapImageRep(data:image.tiffRepresentation!)!
 let png=bitmap.representation(using:.png,properties:[:])!
 if pixels<=512 {try! png.write(to:URL(fileURLWithPath:"\(directory)/icon_\(pixels)x\(pixels).png"))}
 if pixels>=32 {let half=pixels/2;try! png.write(to:URL(fileURLWithPath:"\(directory)/icon_\(half)x\(half)@2x.png"))}
}
