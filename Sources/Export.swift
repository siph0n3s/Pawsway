import AppKit

let animationFrameCount = 144
// The sequence order matches Mode in Windows/Pawsway.cs.
let animationClips: [Motion.Mode] = [.idle,.run,.sleep,.sit,.dance,.drink,.grabbed,.carry,.extraA,.extraB]
let legacyCounts: [Motion.Mode:Int] = [
    .idle:24,.run:48,.sleep:24,.sit:24,.dance:60,.drink:192,.grabbed:120,.carry:48
]

private func cycleSeconds(_ mode:Motion.Mode) -> Double {
    switch mode {
    case .drink: return Motion.shotDuration
    case .dance: return 2
    case .extraA, .extraB: return 3
    default: return 1
    }
}

// Both the live renderer and exported sprites sample the same pose timeline.
func sampleMotion(_ mode:Motion.Mode, frame:Int, count:Int = animationFrameCount) -> Motion {
    let progress = Double(frame)/Double(count)
    var m = Motion()
    m.mode = mode
    m.phase = progress * 2 * .pi
    let duration = count == animationFrameCount ? cycleSeconds(mode) : (mode == .drink ? 8 : 1)
    m.actionTime = progress * duration
    m.time = mode == .drink ? m.actionTime : m.phase / (mode == .sleep ? 2 : 3)
    if count != animationFrameCount && mode == .sit && frame == count-1 { m.time = 3.63 }
    return m
}

extension Motion {
    func femmePose() -> Motion {
        let progress: Double
        switch mode {
        case .run, .carry: progress = phase/(2 * .pi)
        case .idle, .sleep, .sit: progress = time*(mode == .sleep ? 2 : 3)/(2 * .pi)
        case .drink,.extraA,.extraB: progress = min(1-1e-9,actionTime/cycleSeconds(mode))
        default: progress = actionTime/cycleSeconds(mode)
        }
        let frame = Int((progress*Double(animationFrameCount)+1e-8).rounded(.down)) % animationFrameCount
        var pose = self
        let sample = sampleMotion(mode,frame:frame)
        pose.phase = sample.phase
        pose.actionTime = sample.actionTime
        pose.time = sample.time
        return pose
    }
}

private func writeSheet(_ clips:[Motion.Mode], palette:Palette, name:String, columns:Int) throws {
    let tile = 144
    let counts = clips.map { palette.isFemme ? animationFrameCount : legacyCounts[$0] ?? animationFrameCount }
    let rows = (counts.reduce(0,+)+columns-1)/columns
    try autoreleasepool {
        let c = CGContext(data:nil,width:tile*columns,height:tile*rows,bitsPerComponent:8,bytesPerRow:0,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        var slot = 0
        for (mode,count) in zip(clips,counts) {
            for i in 0..<count {
                let m = sampleMotion(mode,frame:i,count:count)
                c.saveGState()
                c.translateBy(x:CGFloat(slot%columns*tile),y:CGFloat((rows-1-slot/columns)*tile))
                c.clip(to:CGRect(x:0,y:0,width:tile,height:tile))
                c.scaleBy(x:CGFloat(tile)/120,y:CGFloat(tile)/120)
                drawCharacter(m,palette,in:c)
                c.restoreGState()
                slot += 1
            }
        }
        let png = NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.png,properties:[:])!
        try png.write(to:URL(fileURLWithPath:"Windows/\(name).png"))
    }
}

func exportFrames() throws {
    for (index,palette) in Palette.all.enumerated() {
        let name = "skin\(index)"
        if palette.isFemme {
            for (clip,mode) in animationClips.enumerated() {
                try writeSheet([mode],palette:palette,name:clip == 0 ? name : "\(name)-\(clip)",columns:12)
            }
        } else {
            try writeSheet(Array(animationClips.prefix(8)),palette:palette,name:name,columns:18)
        }
    }
}
