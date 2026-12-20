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
    var character = Motion()
    character.selectCharacter(femme:true)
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
