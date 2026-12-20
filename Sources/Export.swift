import AppKit

// The sequence order matches Mode in Windows/Mintu.cs. Keep a single atlas per skin.
let animationClips: [(mode: Motion.Mode, frames: Int)] = [
    (.idle,24), (.run,48), (.sleep,24), (.sit,24),
    (.dance,60), (.drink,192), (.grabbed,120), (.carry,48)
]

func exportFrames() throws {
    let tile = 144, columns = 18
    for (index, palette) in Palette.all.enumerated() {
        let clips = animationClips + (palette.isFemme ? [(.extraA,72),(.extraB,72)] : [])
        let total = clips.reduce(0) { $0 + $1.frames }
        let rows = (total+columns-1)/columns
        try autoreleasepool {
            let c = CGContext(data:nil,width:tile*columns,height:tile*rows,bitsPerComponent:8,bytesPerRow:0,
                              space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            var m = Motion()
            var frame = 0
            for (mode,count) in clips {
                m.mode = mode
                for i in 0..<count {
                    let progress = Double(i)/Double(count)
                    m.actionTime = progress * (mode == .drink ? 8 : (mode == .extraA || mode == .extraB ? 3 : 1))
                    m.phase = progress * 2 * .pi
                    m.time = mode == .drink ? m.actionTime : m.phase / (mode == .sleep ? 2 : 3)
                    if mode == .sit && i == count-1 { m.time = 3.63 }
                    c.saveGState()
                    c.translateBy(x:CGFloat(frame%columns*tile),y:CGFloat((rows-1-frame/columns)*tile))
                    c.clip(to:CGRect(x:0,y:0,width:tile,height:tile))
                    c.scaleBy(x:CGFloat(tile)/120,y:CGFloat(tile)/120)
                    drawCharacter(m,palette,in:c)
                    c.restoreGState()
                    frame += 1
                }
            }
            let png = NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.png,properties:[:])!
            try png.write(to:URL(fileURLWithPath:"Windows/skin\(index).png"))
        }
    }
}
