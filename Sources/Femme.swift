import AppKit

// Vector rig in the same 120-point coordinate system as the shared props.
func drawFemme(_ m: Motion, in c: CGContext) {
    let ink = 0x241D2C, dress = 0x353342, satin = 0x5D596A
    let skin = 0xFFE9E8, hair = 0xFFF3F7, pink = 0xF79CB9, ruby = 0xF13775
    let white = 0xFFFFFF
    func color(_ n: Int) -> CGColor {
        CGColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat(n>>8&255)/255,blue:CGFloat(n&255)/255,alpha:1)
    }
    func point(_ x:Double,_ y:Double) -> CGPoint { CGPoint(x:x,y:y) }
    func start(_ x:Double,_ y:Double) { c.move(to:point(x,y)) }
    func to(_ x:Double,_ y:Double) { c.addLine(to:point(x,y)) }
    func q(_ x:Double,_ y:Double,_ u:Double,_ v:Double) {
        c.addQuadCurve(to:point(u,v),control:point(x,y))
    }
    func curve(_ x:Double,_ y:Double,_ u:Double,_ v:Double,_ a:Double,_ b:Double) {
        c.addCurve(to:point(a,b),control1:point(x,y),control2:point(u,v))
    }
    func fill(_ tint:Int,_ width:Double = 1.6) {
        c.closePath()
        c.setFillColor(color(tint))
        c.setStrokeColor(color(ink))
        c.setLineWidth(width)
        c.drawPath(using:width == 0 ? .fill : .fillStroke)
    }
    func stroke(_ tint:Int,_ width:Double) {
        c.setStrokeColor(color(tint))
        c.setLineWidth(width)
        c.strokePath()
    }
    func line(_ x:Double,_ y:Double,_ a:Double,_ b:Double,_ tint:Int,_ width:Double) {
        start(x,y); to(a,b); stroke(tint,width)
    }
    func oval(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ tint:Int,_ width:Double = 0) {
        c.addEllipse(in:CGRect(x:x-w/2,y:y-h/2,width:w,height:h))
        fill(tint,width)
    }
    func jewel(_ x:Double,_ y:Double,_ r:Double,_ tint:Int) {
        start(x,y+r); to(x+0.5*r,y); to(x,y-r); to(x-0.5*r,y); fill(tint,0)
    }

    let t = m.actionTime
    let held = m.mode == .grabbed || m.mode == .angry
    let sleeping = m.mode == .sleep
    let seated = m.mode == .sit || sleeping
    let dance = m.mode == .dance, drink = m.mode == .drink, carry = m.mode == .carry
    let cycle = held ? t*8 * .pi : (dance ? t*2 * .pi : m.phase)
    let stride = held || dance || carry || m.mode == .run ? sin(cycle) : 0
    let breath = sin(m.time*(sleeping ? 2 : 3))
    let beat = min(1,max(0,t/3))
    let accent = pow(sin(.pi*beat),2)
    let a = m.mode == .extraA ? accent : 0
    let b = m.mode == .extraB ? accent : 0
    let lift = seated ? (sleeping ? -17.0 : -13.0) : ((held || dance) ? 0 : 3.4*abs(stride))
    let sway = 3*breath + 6*stride
    c.saveGState()
    if !held {
        c.setAlpha(0.16)
        oval(60,5,63,6,ink)
        c.setAlpha(1)
    }
    // Tail, legs, stockings and shoes
    for (width,tint) in [(8.0,ink),(4.5,dress)] {
        start(53,36+lift)
        curve(5,17,83,4,99,19)
        curve(113,31,85,34,99+sway,47+5*breath+10*b)
        stroke(tint,width)
    }
    jewel(99+sway,48+5*breath+10*b,4,ink)
    for s in [-1.0,1.0] {
        let hip = 60+s*7
        let foot = hip+s*(seated ? 14 : 1+stride*(held ? 14 : 10))
        let ankle = 9+(held ? 6+s*stride*6 : max(0,s*stride*10))
        let knee = hip+s*(seated ? 7 : 2+stride*5)
        let ky = seated ? 16.0 : 24+max(0,s*stride*5)
        line(hip,34+lift,knee,ky,ink,8.4)
        line(hip,34+lift,knee,ky,skin,5.8)
        line(knee,ky,foot,ankle,ink,8.5)
        line(knee,ky-1,foot,ankle,satin,5.8)
        line(knee-3,ky,knee+3,ky,pink,1.4)
        oval(foot,ankle-1,7,4,0xD7D3DB)
        oval(foot+s,ankle-4,10,6,ink,1)
    }
    c.translateBy(x:0,y:lift+0.8*breath)
    // Hair behind shoulders
    for s in [-1.0,1.0] {
        c.saveGState()
        c.translateBy(x:60,y:0)
        c.scaleBy(x:s,y:1)
        let d = s*sway*0.6
        start(14,91)
        curve(34,89,28,76,35,65)
        q(40,59,33,57)
        curve(29,49,44+d,47,32+d,35)
        q(34+d,40,27+d,42)
        curve(8,46,27,62,12,68)
        fill(0xFFD6E5)
        start(25,63); curve(37,65,26,54,35+d,45)
        q(21+d,35,25,52); fill(pink,0)
        c.restoreGState()
    }
    // Pleated bell skirt, fitted bodice and bow
    start(48,49); q(44,38,34,32); q(60,22,86,32); q(75,38,72,49); fill(dress,2)
    for i in -3...3 {
        let x = Double(i)*6.6
        let y = 28+abs(x)*0.13
        start(60+x*0.50,43); to(57+x,y); to(63+x,y); fill(i%2 == 0 ? satin : ink,0)
        oval(60+x,y,7.8,3.8,ink)
    }
    start(35,33); q(60,24,85,33); stroke(0x858194,1.2)
    start(43,56); to(77,56); to(71,42); q(60,39,49,42); fill(dress)
    line(60,43,60,52,0xBAB1C2,1)
    for s in [-1.0,1.0] {
        line(60+s*8,43,60+s*10,53,satin,1.5)
        start(60,54); to(60+s*10,60); to(60+s*9,50); fill(ink,1)
    }
    jewel(60,53,4,white)
    if !held && !drink {
        for s in [-1.0,1.0] {
            if carry && s > 0 { continue }
            var x = 60+s*(seated ? 10 : 31-7*stride)
            var y = seated ? 37.0 : 34+s*stride*8
            if dance { x = 60+s*40; y = 51+s*stride*10 }
            if s < 0 { x += 24*a; y += 29*a }
            x += s*7*b
            y += b*(18+s*5*sin(beat*6 * .pi))
            let elbow = 60+s*23
            line(60+s*13,54,elbow,46,ink,10)
            line(60+s*13,54,elbow,46,dress,7)
            line(elbow,46,x,y,ink,13)
            line(elbow,46,x,y,dress,10)
            line(elbow,46,x,y,satin,1.3)
            oval(x,y,12,7,white,1.4)
            oval(x+s*2,y-2,8,7,skin,1.4)
        }
    }

    c.saveGState()
    c.translateBy(x:60,y:64)
    c.rotate(by:(sleeping ? 0.22 : 0.025*breath-0.05*stride)+0.16*a-0.09*b)
    c.translateBy(x:-60,y:-64)
    for s in [-1.0,1.0] {
        c.saveGState()
        c.translateBy(x:60,y:0)
        c.scaleBy(x:s,y:1)
        // Short swept horns and long drooping ears
        start(11,99); curve(18,114,29,111,21,95); to(18,103); to(16,97); fill(s < 0 ? ink : 0x938D9C)
        line(17,104,22,106,0xCEC3CA,1)
        let ey = 72+s*stride*4+breath*2+b*12
        start(19,96); curve(28,87,35,ey+6,48,ey)
        curve(50,ey-10,31,ey-10,20,77); fill(hair)
        start(23,82); q(34,ey,44,ey-2); q(34,ey-6,23,78); fill(0xFAC6D8,0)
        if s > 0 { line(34,ey+6,38,ey+2,ink,2.6) }
        c.restoreGState()
    }
    oval(60,81,55,53,hair,2)
    oval(60,76,48,39,skin,1.6)
    let blink = m.time.truncatingRemainder(dividingBy:3.7)>3.54
    for s in [-1.0,1.0] {
        let x = 60+s*11
        oval(x+s*5,68,8,3.8,0xFFA0B4)
        if sleeping || (!held && blink) || dance || (drink && t>2.3 && t<4.2) || (a>0.5 && s<0) || (carry && s>0) {
            start(x-5,74); q(x,sleeping ? 70 : 79,x+5,74); stroke(ink,2.3)
        } else {
            let dark = s < 0
            oval(x,75,12,15,white,1.5)
            oval(x,75,9,14,dark ? 0x253D43 : ruby)
            oval(x,73,5,7,dark ? ink : 0x9C164D)
            jewel(x,75,5,dark ? 0x98DFCE : white)
            oval(x-2,79,3.6,3.6,white)
            start(x-s*5,80); q(x,84,x+s*8,82); stroke(ink,2.2)
            if held { line(x-s*6,79,x+s*6,85,ink,3.3) }
        }
        if held { oval(x+s*5,68,9,4,0xFF7489) }
    }
    if held || dance {
        oval(60,64,12,held ? 9+2*stride : 7,0x7B183F,1.4)
        oval(60,62,8,3,pink)
        for x in [55.0,62.0] { start(x,67); to(x+3,67); to(x+1,64); fill(white,0) }
    } else if drink || sleeping { oval(60,63,4,3,ink) }
    else {
        start(55,65); q(60,60,66,66); stroke(ink,1.7)
        start(62,64); to(65,65); to(63,62); fill(white,0.6)
    }
    // Layered bangs and crown
    start(34,80); curve(30,103,55,112,61,106)
    curve(80,106,91,91,84,78)
    q(74,82,69,91); q(71,86,73,83)
    q(63,85,60,95); q(61,84,59,79)
    q(53,82,51,92); q(47,83,34,80); fill(hair,1.5)
    start(39,89); q(43,100,55,102); stroke(0xF6BCD1,2)
    start(64,101); q(72,99,77,91); stroke(0xF6BCD1,2)
    for s in [-1.0,1.0] {
        start(60+s*24,87); q(60+s*31,71,60+s*17,60)
        q(60+s*23,69,60+s*20,82); fill(hair,1)
    }
    jewel(60,105,5,ink)
    jewel(60,105,2.7,ruby)
    jewel(34,73,5,white)
    c.restoreGState()
    if a > 0.01 {
        c.setAlpha(min(1,a*3))
        for i in 0..<3 {
            let u = (beat*1.6+Double(i)/3).truncatingRemainder(dividingBy:1)
            c.saveGState()
            c.translateBy(x:38-24*u,y:62+36*u)
            let r = 0.7*sin(.pi*u)
            c.scaleBy(x:r,y:r)
            start(0,-8); curve(-24,8,-5,14,0,5); curve(5,14,24,8,0,-8); fill(ruby,1.7)
            oval(-4,6,3,2,white)
            c.restoreGState()
        }
    }
    if b > 0.01 {
        c.setAlpha(min(1,b*3))
        for i in 0..<3 {
            let p = beat*4 * .pi+Double(i)*2 * .pi/3
            let x = 60+45*cos(p), y = 55+22*sin(p)
            start(x,y+4); q(x+10*cos(p),y+14,x-4,y+15)
            q(x+2,y+11,x-5,y+2); fill(0xBA84FB,1.2)
            oval(x,y,13,13,0xE6CBFF,1.5)
            for d in [-2.0,2.0] { oval(x+d,y+1,1.8,4,ink) }
        }
    }
    c.restoreGState()
}
