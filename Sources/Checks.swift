import AppKit

func runChecks() {
    var m = Motion()
    let bounds = CGRect(x:-800,y:40,width:800,height:600)
    m.x = -600
    m.y = 100
    let cursor = CGPoint(x:-250,y:400)
    func tick() { m.advance(1/60,bounds:bounds,size:120,cursor:cursor) }
    m.destination = cursor
    m.following = true
    m.remaining = 6
    for _ in 0..<200 { tick() }
    precondition(m.mode == .sit && abs(hypot(m.x+310,m.y-340)-102)<0.01)
    m.advance(1/60,bounds:bounds,size:120,cursor:CGPoint(x:-700,y:500))
    precondition(m.mode == .run && m.direction == -1)
    m.remaining = 0
    tick()
    precondition(!m.following && m.destination == nil)
    let pos = CGPoint(x:m.x,y:m.y)
    for _ in 0..<60 { tick() }
    precondition(pos == CGPoint(x:m.x,y:m.y))
    for _ in 0..<18000 {
        tick()
        precondition((-800 ... -120).contains(m.x) && (40 ... 520).contains(m.y))
    }
    m.introduceWinter()
    for _ in 0..<239 { tick() }
    precondition(m.mode == .dance)
    for _ in 0..<480 { tick() }
    precondition(m.mode == .drink)
    for _ in 0..<5 { tick() }
    precondition(m.destination != nil || m.mode != .drink)
    for state in [Motion.Mode.run,.dance,.drink,.sit,.sleep] {
        m.introduceWinter()
        m.mode = state
        m.grab(at:CGPoint(x:28,y:36))
        for _ in 0..<420 { tick() }
        precondition(m.mode == .grabbed && m.x == -278 && m.y == 364)
        precondition(m.destination == nil && !m.following)
        m.advance(1/60,bounds:bounds,size:120,cursor:CGPoint(x:-900,y:800))
        precondition(m.x == -800 && m.y == 520 && m.tilt > 0)
        m.release()
        for _ in 0..<170 { tick() }
        precondition(m.mode == .sit && m.x == -800 && m.y == 520 && m.tilt == 0)
        for _ in 0..<11 { tick() }
        precondition(m.mode == .run || m.destination == nil)
    }
    m.perform(6,cursor:cursor,bounds:bounds,size:120)
    for _ in 0..<56 { m.advance(1/60,bounds:bounds,size:120,cursor:m.cursorTarget ?? cursor) }
    precondition(m.mode == .carry && m.cursorTarget != nil)
    m.advance(1/60,bounds:bounds,size:120,cursor:.zero)
    precondition(!m.chasing)
    m.perform(6,cursor:cursor,bounds:bounds,size:120)
    for _ in 0..<150 { m.advance(1/60,bounds:bounds,size:120,cursor:m.cursorTarget ?? cursor) }
    precondition(!m.chasing && m.x < -750)
    for (i,state) in [Motion.Mode.dance,.drink,.run,.sleep,.sit,.run,.angry].enumerated() {
        m.perform(UInt32(i+4),cursor:cursor,bounds:bounds,size:120)
        precondition(m.mode == state && m.chasing == (i == 2))
    }
    // The grab must stay pinned to the same point at different display rates.
    for hz in [60, 90, 120, 144] {
        var drag = Motion()
        drag.grab(at:CGPoint(x:35,y:65))
        precondition(drag.preferredRate == 120)
        for frame in 1...hz {
            let t = Double(frame)/Double(hz)
            let mouse = CGPoint(x:-380+250*sin(t*4 * .pi),y:300+100*cos(t*2 * .pi))
            drag.advance(1/Double(hz),bounds:bounds,size:120,cursor:mouse)
            precondition(abs(drag.x+35-mouse.x)<0.001 && abs(drag.y+65-mouse.y)<0.001)
            precondition(abs(drag.tilt)<=0.231)
        }
        precondition(abs(drag.actionTime-1)<0.00001)
        drag.release()
        precondition(drag.preferredRate == 20)
        drag.mode = .sleep
        precondition(drag.preferredRate == 12)
    }
    let root = URL(fileURLWithPath:"Windows/Skins",isDirectory:true)
    let folders = SkinSheet.files(in:root)
    precondition(skinFolders == Palette.all.map { $0.name.replacingOccurrences(of:" ",with:"") })
    precondition(clipFiles.count == animationClips.count)
    for (i,name) in skinFolders.enumerated() {
        let folder = folders.first { $0.lastPathComponent == name }!
        if Palette.all[i].isFemme {
            for clip in clipFiles {
                autoreleasepool {
                    let url = folder.appendingPathComponent(clip+".png")
                    precondition(SkinSheet.read(url,columns:sheetColumns,count:animationFrameCount) != nil)
                }
            }
        } else {
            autoreleasepool { precondition(SkinSheet(folder)?.pages.count == SkinSheet.clips.count) }
        }
    }
    precondition(SkinSheet(URL(fileURLWithPath:"README.md")) == nil)
    var slot = 0
    for clip in SkinSheet.clips {
        let count = legacyCounts[clip]!
        for frame in 0..<count {
            var pose = sampleMotion(clip,frame:frame,count:count)
            // The last sitting tile is drawn at a special time, but plays in the last slot.
            if clip == .sit { pose.time = pose.phase/3 }
            precondition(SkinSheet.slot(pose) == slot)
            slot += 1
        }
    }
    precondition(slot == 540)
    precondition(animationFrameCount == 144)
    for clip in animationClips {
        for index in 0..<animationFrameCount {
            let sample = sampleMotion(clip,frame:index)
            let pose = sample.femmePose()
            precondition(abs(sample.phase-pose.phase)<0.00001)
        }
    }
    var character = Motion()
    character.selectCharacter(femme:true)
    character.perform(5,cursor:cursor,bounds:bounds,size:120)
    precondition(character.mode == .drink && character.remaining == Motion.shotDuration)
    character.rest()
    let first = character.mode
    precondition(first == .extraA || first == .extraB)
    for _ in 0..<4 {
        character.rest()
        if character.mode == .extraA || character.mode == .extraB { break }
    }
    precondition(character.mode != first && (character.mode == .extraA || character.mode == .extraB))
    character.selectCharacter(femme:false)
    precondition(character.mode == .idle)
    for _ in 0..<100 {
        character.rest()
        precondition(character.mode != .extraA && character.mode != .extraB)
    }
    func height(_ index:Int) -> Int {
        let context = CGContext(data:nil,width:120,height:120,bitsPerComponent:8,bytesPerRow:480,
                                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        drawCharacter(Motion(),Palette.all[index],in:context)
        let pixels = context.data!.assumingMemoryBound(to:UInt8.self)
        let rows = (0..<120).filter { y in
            (0..<120).contains { x in pixels[(y*120+x)*4+3] > 80 }
        }
        return rows.isEmpty ? 0 : rows.last! - rows.first! + 1
    }
    let catHeight = height(0), femmeHeight = height(4)
    print("Idle heights: cat \(catHeight), Femme Soule \(femmeHeight)")
    precondition(femmeHeight > 90 && abs(femmeHeight-catHeight) <= 6)
    let c = CGContext(data:nil,width:900,height:300,bitsPerComponent:8,bytesPerRow:0,
                      space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x:2.5,y:2.5)
    for (i,mode) in [Motion.Mode.idle,.run,.sleep].enumerated() {
        m.mode = mode
        m.time = 1
        m.phase = 1
        m.direction = 1
        drawKitten(m,Palette.all[i],in:c)
        c.translateBy(x:120,y:0)
    }
    let png = NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.png,properties:[:])!
    try! png.write(to:URL(fileURLWithPath:".build/preview.png"))
    print("Motion checks passed. Rendered .build/preview.png")
}
