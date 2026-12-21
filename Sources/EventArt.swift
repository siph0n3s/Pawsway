import AppKit
import CoreText

// Static accessories share one transparent strip with the Windows renderer.
enum EventArt: Int, CaseIterable {
    case cap, smallCap, battery, greeting
    func draw(in c:CGContext) {
        func color(_ rgb:Int) -> CGColor {
            CGColor(srgbRed:Double(rgb>>16)/255,green:Double(rgb>>8&255)/255,blue:Double(rgb&255)/255,alpha:1)
        }
        func rect(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ r:Double,_ rgb:Int) {
            c.setFillColor(color(rgb))
            c.addPath(CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerWidth:r,cornerHeight:r,transform:nil))
            c.fillPath()
        }
        c.saveGState()
        defer { c.restoreGState() }
        switch self {
        case .cap,.smallCap:
            if self == .smallCap { c.translateBy(x:37,y:45); c.scaleBy(x:0.48,y:0.48) }
            c.setStrokeColor(color(0x30294F))
            c.setLineWidth(2.2)
            c.move(to:CGPoint(x:31,y:76))
            c.addCurve(to:CGPoint(x:100,y:85),control1:CGPoint(x:42,y:113),control2:CGPoint(x:86,y:119))
            c.addQuadCurve(to:CGPoint(x:84,y:76),control:CGPoint(x:81,y:94))
            c.closePath()
            c.setFillColor(color(0x7664CB))
            c.drawPath(using:.fillStroke)
            rect(27,71,61,10,5,0x30294F)
            rect(29,73,57,6,3,0xFFF5F0)
            c.setFillColor(color(0xFFF5F0))
            c.addEllipse(in:CGRect(x:94,y:78,width:13,height:13))
            c.drawPath(using:.fillStroke)
            c.setFillColor(color(0xFFE694))
            c.fillEllipse(in:CGRect(x:52,y:86,width:13,height:13))
            c.setFillColor(color(0x7664CB))
            c.fillEllipse(in:CGRect(x:57,y:89,width:11,height:11))
        case .battery:
            rect(82,91,31,18,4,0x392F48)
            rect(112,96,4,8,2,0x392F48)
            rect(84,93,27,14,3,0xFFEEEC)
            rect(86,95,6,10,2,0xEB4861)
        case .greeting:
            rect(1,1,118,23,11,0x502446)
            rect(3,3,114,19,9,0xFFF0D9)
            let text = NSAttributedString(string:"С днём рождения!",attributes:[
                .font:NSFont.systemFont(ofSize:10.5,weight:.bold),
                .foregroundColor:NSColor(cgColor:color(0x922352))!])
            let line = CTLineCreateWithAttributedString(text)
            c.textMatrix = .identity
            c.textPosition = CGPoint(x:60-CTLineGetTypographicBounds(line,nil,nil,nil)/2,y:9)
            CTLineDraw(line,c)
        }
    }
}

func exportEventArt() throws {
    let context = CGContext(data:nil,width:240*EventArt.allCases.count,height:240,bitsPerComponent:8,bytesPerRow:0,
                            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.scaleBy(x:2,y:2)
    for art in EventArt.allCases {
        art.draw(in:context)
        context.translateBy(x:120,y:0)
    }
    let png = NSBitmapImageRep(cgImage:context.makeImage()!).representation(using:.png,properties:[:])!
    try png.write(to:URL(fileURLWithPath:"Windows/EventArt.png"),options:.atomic)
}
