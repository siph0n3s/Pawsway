import AppKit

struct Palette {
    var isFemme: Bool { name == "Femme Soule" }
    let name: String
    let fur, shade, ink: Int
    static let all = [
        Palette(name: "Mint", fur: 0x87E8CA, shade: 0x45C3AC, ink: 0x17454D),
        Palette(name: "Peach", fur: 0xFFBD91, shade: 0xED896F, ink: 0x603B45),
        Palette(name: "Lilac", fur: 0xC8B5FF, shade: 0xA087E2, ink: 0x383258),
        Palette(name: "Frost", fur: 0x94E4FF, shade: 0x5084BD, ink: 0x262744),
        Palette(name: "Femme Soule", fur: 0xFFE9E8, shade: 0x353342, ink: 0x241D2C)
    ]
}

func drawKitten(_ m: Motion, _ palette: Palette, in c: CGContext) {
    let ink = palette.ink, fur = palette.fur, shade = palette.shade, cream = 0xFFF9E9
    func color(_ n: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(n >> 16)/255, green: CGFloat((n >> 8)&255)/255,
                blue: CGFloat(n&255)/255, alpha: alpha)
    }
    c.setLineJoin(.round)
    c.setLineCap(.round)
    func paint(_ fill: Int?, _ width: Double) {
        c.setStrokeColor(color(ink))
        c.setLineWidth(width)
        if let fill {
            c.setFillColor(color(fill))
            c.drawPath(using: width > 0 ? .fillStroke : .fill)
        } else { c.strokePath() }
    }
    func oval(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ fill: Int, _ line: Double = 0) {
        c.addEllipse(in: CGRect(x:x-w/2, y:y-h/2, width:w, height:h))
        paint(fill,line)
    }
    func start(_ x: Double, _ y: Double) { c.move(to: CGPoint(x:x,y:y)) }
    func curve(_ a: Double,_ b: Double,_ d: Double,_ e: Double,_ x: Double,_ y: Double) {
        c.addCurve(to: CGPoint(x:x,y:y),control1: CGPoint(x:a,y:b),control2: CGPoint(x:d,y:e))
    }
    let pose = SmallPetPose(m,palette)
    let sleeping = m.mode == .sleep, running = m.mode == .run
    let sitting = m.mode == .sit
    let breath = sin(m.time * (sleeping ? 2 : 3))
    let grabbed = m.mode == .grabbed
    let stride = grabbed ? sin(m.actionTime * 8 * .pi) : (running ? sin(m.phase) : 0.0)
    let bob = running ? abs(stride)*4 : breath*1.2
    c.saveGState()
    c.translateBy(x:3.6,y:0.6)
    c.scaleBy(x:0.94,y:0.94)
    if m.direction < 0 { c.translateBy(x: 120,y: 0); c.scaleBy(x: -1,y: 1) }
    if !grabbed && !m.dangling && pose?.airborne != true {
        c.setAlpha(0.16)
        oval(60,11,69,7,ink)
        c.setAlpha(1)
    }
    let sleep = sleeping ? 1.0 : pose?.sleep ?? 0
    if sleep > 0 { c.translateBy(x:0,y:3*sleep); c.scaleBy(x:1,y:1-0.26*sleep) }

    // Curled tail and alternating steps
    let tip = 44 + (grabbed ? 15*stride : 0) + 5*sin(m.time*3) + 4*stride + (pose?.tail ?? 0)
    for (width, tint) in [(15.0,ink),(9.0,shade)] {
        start(46,23)
        curve(20,12,5,tip+4,19,tip)
        c.setStrokeColor(color(tint))
        c.setLineWidth(width)
        c.strokePath()
    }
    for side in [-1.0,1.0] {
        if m.dangling {
            let swing = side*breath
            let foot = 60+side*14+6*swing
            let h = 9+3*(1-swing)
            oval(60+side*14+3*swing,h+7,13,19,shade,2.5)
            oval(foot,h,17,12,fur,2.5)
            oval(foot,h,8,5,0xFF9B98)
            continue
        }
        if grabbed {
            let foot = 60+side*(15+stride*9)
            let h = 13+side*stride*6
            oval(foot,h+6,15,18,shade,3)
            oval(foot,h,18,13,fur,3)
            oval(foot,h,8,5,0xFF9B98)
            continue
        }
        if let pose {
            let foot = pose.foot(side)
            oval(60+foot.x,foot.y,17,12,side < 0 ? shade : fur,3)
            continue
        }
        oval(60+side*(13+12*stride), 16+max(0,side*stride*9),17,12,side < 0 ? shade : fur,3)
    }
    let sit = sitting ? 1.0 : pose?.sit ?? 0
    if sit > 0 { c.translateBy(x:0,y:3*sit); c.scaleBy(x:1,y:1-0.12*sit) }
    c.translateBy(x:0,y:bob+(pose?.lift ?? 0))
    oval(60,35,51,43,shade,3)
    oval(62,32,34,30,cream)
    for side in [-1.0,1.0] {
        if pose != nil || grabbed || m.mode == .drink { continue }
        oval(60+side*(21-6*stride),sitting ? 26 : 32+side*stride*5,13,17,fur,3)
    }
    oval(60,44,45,12,0xFF796C,2.6)
    oval(64,39,10,10,0xFFCD55,2)
    oval(65,40,3,3,cream)

    // Independent head tilt, leaf stems and ears
    c.saveGState()
    c.translateBy(x:60,y:68)
    c.rotate(by:(sitting ? 0.08*breath : 0.04*stride+0.025*breath)+(pose?.head ?? 0))
    c.translateBy(x:-60,y:-68)
    c.saveGState()
    c.translateBy(x:60,y:92)
    c.rotate(by: 0.12*breath+0.23*stride+(pose?.leaf ?? 0))
    start(0,0); curve(-2,14,-14,16,-16,15); curve(-16,5,-9,1,0,0); paint(0x6AC972,2.6)
    start(0,0); curve(-1,13,8,20,19,19); curve(20,8,11,2,0,0); paint(0xB9EB65,2.6)
    c.restoreGState()
    start(24,73)
    curve(24,101,28,106,45,91)
    curve(54,94,67,94,76,91)
    curve(94,106,97,100,97,73)
    curve(107,45,83,42,61,42)
    curve(38,42,14,45,24,73)
    paint(fur,3.2)
    for x in [32.0,89.0] {
        start(x-4,81); curve(x-3,96,x+3,96,x+5,82); paint(0xFFACAA,0)
    }
    oval(62,56,57,24,cream)
    if grabbed { c.restoreGState(); c.restoreGState(); return }
    let blink = m.time.truncatingRemainder(dividingBy:3.7) > 3.53
    for x in [46.0,78.0] {
        oval(x+(x<60 ? -8 : 8),59,11,6,0xFF9B98)
        if sleeping || blink || pose?.closed == true || (pose?.wink == true && x > 60) {
            start(x-5,68); curve(x-3,64,x+3,64,x+5,68); paint(nil,3)
        } else {
            oval(x,68,10,14,ink)
            oval(x+1,71,4,4,0xFFFFFF)
        }
    }
    if pose?.surprised == true { oval(62,56,7,9,ink) }
    else { start(55,60); curve(56,56,61,56,62,61); curve(63,56,68,56,69,60); paint(nil,2.2) }
    oval(62,62,5,3,ink)
    if sleeping {
        start(96,99); c.addLine(to: CGPoint(x:106,y:99))
        c.addLine(to: CGPoint(x:96,y:88)); c.addLine(to: CGPoint(x:106,y:88)); paint(nil,3)
    }
    c.restoreGState()
    if let pose {
        for side in [-1.0,1.0] {
            let hand = pose.hand(side)
            let x = 60+hand.x
            for (tint,width) in [(ink,14.0),(fur,9.0)] {
                start(60+side*18,35)
                c.addQuadCurve(to:CGPoint(x:x,y:hand.y),control:CGPoint(x:60+side*28,y:30+0.35*(hand.y-32)))
                c.setStrokeColor(color(tint))
                c.setLineWidth(width)
                c.strokePath()
            }
            oval(x,hand.y,14,15,fur,2.5)
            if hand.y > 48 { oval(x,hand.y,7,6,0xFF9B98) }
        }
    }
    c.restoreGState()
}
