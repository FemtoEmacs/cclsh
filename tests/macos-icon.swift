import AppKit
import Foundation
// Parse the produced file independently and decode every embedded PNG.
let data=try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]))
func uint32(_ offset:Int)->Int {
 return data[offset..<offset+4].reduce(0) { ($0<<8)|Int($1) }
}
precondition(String(data:data[0..<4],encoding:.ascii)=="icns")
precondition(uint32(4)==data.count)
let sizes=["ic11":32,"ic12":64,"ic07":128,"ic08":256,
 "ic13":256,"ic09":512,"ic14":512,"ic10":1024]
var offset=8
var seen=Set<String>()
while offset<data.count {
 precondition(offset+8<=data.count)
 let kind=String(data:data[offset..<offset+4],encoding:.ascii)!
 let length=uint32(offset+4)
 precondition(length>8 && offset+length<=data.count)
 let png=data.subdata(in:offset+8..<offset+length)
 precondition(png.starts(with:[137,80,78,71,13,10,26,10]))
 let bitmap=NSBitmapImageRep(data:png)!
 precondition(bitmap.pixelsWide==sizes[kind])
 precondition(bitmap.pixelsHigh==sizes[kind])
 precondition(seen.insert(kind).inserted)
 offset+=length
}
precondition(seen==Set(sizes.keys))
precondition(NSImage(contentsOfFile:CommandLine.arguments[1]) != nil)
