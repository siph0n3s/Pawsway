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
        if let (action,index) = performance {
            var pose = sampleMotion(.idle,frame:index)
            pose.direction = direction
            pose.gesture = FemmeGesture(action,index)
            return pose
        }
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

let skinFolders = ["Mint","Peach","Lilac","Frost","FemmeSoule"]
let clipFiles = ["Idle","Run","Sleep","Sit","Dance","Drink","Grabbed","Carry","ExtraA","ExtraB"]
let sheetColumns = 12
let tileSize = 144

private func writeSheet(_ mode:Motion.Mode, palette:Palette, url:URL, dangling:Bool = false, action:FemmeAction? = nil) throws {
    let count = palette.isFemme || dangling ? animationFrameCount : legacyCounts[mode] ?? animationFrameCount
    let rows = (count+sheetColumns-1)/sheetColumns
    let tile = tileSize
    try autoreleasepool {
        let c = CGContext(data:nil,width:tile*sheetColumns,height:tile*rows,bitsPerComponent:8,bytesPerRow:0,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        for i in 0..<count {
            var m = sampleMotion(mode,frame:i,count:count)
            m.dangling = dangling
            if let action { m.gesture = FemmeGesture(action,i) }
            c.saveGState()
            c.translateBy(x:CGFloat(i%sheetColumns*tile),y:CGFloat((rows-1-i/sheetColumns)*tile))
            c.clip(to:CGRect(x:0,y:0,width:tile,height:tile))
            c.scaleBy(x:CGFloat(tile)/120,y:CGFloat(tile)/120)
            drawCharacter(m,palette,in:c)
            c.restoreGState()
        }
        let png = NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.png,properties:[:])!
        try png.write(to:url,options:.atomic)
    }
}

func exportFrames() throws {
    try exportEventArt()
    try exportReactions()
    for (index,palette) in Palette.all.enumerated() {
        let folder = URL(fileURLWithPath:"Windows/Skins").appendingPathComponent(skinFolders[index])
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        if palette.isFemme {
            for action in FemmeAction.allCases {
                try writeSheet(.idle,palette:palette,url:folder.appendingPathComponent(action.rawValue+".png"),action:action)
            }
        }
        try writeSheet(.sit,palette:palette,url:folder.appendingPathComponent("Dangle.png"),dangling:true)
        for (i,mode) in animationClips.enumerated() where palette.isFemme || legacyCounts[mode] != nil {
            try writeSheet(mode,palette:palette,url:folder.appendingPathComponent(clipFiles[i]+".png"))
        }
    }
}

// Windows uses the very same 144 samples as the live Mac renderer.
func exportReactions() throws {
    var data = Data()
    for reaction in Reaction.allCases {
        for frame in 0..<animationFrameCount {
            let pose = reaction.pose(frame)
            for value in [reaction.duration,pose.x,pose.y,pose.angle,pose.scale] {
                var bits = Float(value).bitPattern.littleEndian
                withUnsafeBytes(of:&bits) { data.append(contentsOf:$0) }
            }
        }
    }
    try data.write(to:URL(fileURLWithPath:"Windows/Reactions.bin"),options:.atomic)
}
