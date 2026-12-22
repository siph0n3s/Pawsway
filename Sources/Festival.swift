import AppKit

func drawCharacter(_ m: Motion, _ palette: Palette, in c: CGContext) {
    let winter = palette.name == "Frost"
    let ink = palette.ink, snow = 0xFFFCF2, red = 0xEF4562, gold = 0xFFD054
    let glove = winter ? red : palette.fur
    func color(_ n: Int) -> CGColor {
        CGColor(srgbRed: CGFloat(n>>16)/255,green: CGFloat(n>>8&255)/255,blue: CGFloat(n&255)/255,alpha:1)
    }
    func fill(_ n:Int,_ w:Double) {
        c.setFillColor(color(n))
        c.setStrokeColor(color(ink))
        c.setLineWidth(w)
        c.drawPath(using:w == 0 ? .fill : .fillStroke)
    }
    func oval(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ n:Int,_ line:Double = 0) {
        c.addEllipse(in:CGRect(x:x-w/2,y:y-h/2,width:w,height:h))
        fill(n,line)
    }
    func box(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ r:Double,_ n:Int,_ line:Double = 2) {
        c.addPath(CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerWidth:r,cornerHeight:r,transform:nil))
        fill(n,line)
    }
    func line(_ x:Double,_ y:Double,_ xx:Double,_ yy:Double,_ n:Int,_ w:Double) {
        c.move(to:CGPoint(x:x,y:y))
        c.addLine(to:CGPoint(x:xx,y:yy))
        c.setStrokeColor(color(n))
        c.setLineWidth(w)
        c.strokePath()
    }
    func star(_ x:Double,_ y:Double,_ r:Double) {
        for i in 0..<10 {
            let a = Double(i)*Double.pi/5, d = i%2 == 0 ? r : r*0.48
            let p = CGPoint(x:x+sin(a)*d,y:y+cos(a)*d)
            if i == 0 { c.move(to:p) } else { c.addLine(to:p) }
        }
        c.closePath()
        fill(gold,1.5)
    }
    let drink = m.mode == .drink, dance = m.mode == .dance
    let t = m.actionTime
    let grabbed = m.mode == .grabbed || m.mode == .angry
    let carry = m.mode == .carry
    let kick = sin(t * 8 * .pi)
    let shake = sin(t * 8 * .pi + 0.65)
    let wave = sin(t * 2 * .pi)
    let stride = dance ? wave : (m.mode == .run || carry ? sin(m.phase) : 0)
    let bob = abs(stride)*(dance ? 8 : 4)
    let breath = sin(m.time*3)
    c.saveGState()
    c.setLineCap(.round)
    c.setLineJoin(.round)
    if grabbed {
        c.translateBy(x:60+0.8*shake,y:60+0.7*kick)
        c.rotate(by:m.tilt + 0.06*sin(t*6 * .pi))
        c.scaleBy(x:0.88,y:0.94)
        c.translateBy(x:-60,y:-60)
    }
    if m.direction < 0 { c.translateBy(x:120,y:0); c.scaleBy(x:-1,y:1) }
    if dance && !palette.isFemme {
        c.translateBy(x:60+6*wave,y:10+bob)
        c.rotate(by:-0.15*wave)
        c.scaleBy(x:0.9,y:0.9)
        c.translateBy(x:-60,y:-10)
        star(12,72+10*wave,6+2*wave)
        star(108,78-12*wave,6-2*wave)
    }
    if palette.isFemme {
        drawFemme(m,in:c)
    } else if !winter {
        var cat = m
        cat.direction = 1
        if grabbed { cat.mode = .grabbed; cat.time = t*2 * .pi/3 }
        if carry { cat.mode = .run }
        if dance { cat.mode = .run; cat.phase = t*2 * .pi }
        drawKitten(cat,palette,in:c)
    } else {
        let pose = SmallPetPose(m,palette)
        let asleep = m.mode == .sleep
        c.setAlpha(grabbed || m.dangling || pose?.airborne == true ? 0 : 0.16)
        oval(60,10,68,7,ink)
        c.setAlpha(1)
        let sleep = asleep ? 1.0 : pose?.sleep ?? 0
        let sit = m.mode == .sit ? 1.0 : pose?.sit ?? 0
        c.translateBy(x:0,y:3*(sleep+sit))
        c.scaleBy(x:1,y:1-0.27*sleep-0.12*sit)
        for s in [-1.0,1.0] {
            if m.dangling {
                let swing = s*breath
                let x = 60+s*13+6*swing
                let y = 9+3*(1-swing)
                line(60+s*12,25,x,y,ink,12)
                box(x-9,y-6,18,13,5,ink)
                line(x-5,y-3,x+5,y-3,gold,2)
                continue
            }
            if grabbed {
                let x = 60+s*(16+10*kick)
                let y = 13+6*s*kick
                line(60+s*12,23,x,y,ink,12)
                box(x-9,y-6,18,13,5,ink)
                line(x-5,y-3,x+5,y-3,gold,2)
                continue
            }
            if let pose {
                let foot = pose.foot(s)
                box(51+foot.x-s,foot.y-7,18,17,6,ink)
                continue
            }
            box(51+s*(12+stride*9),9+max(0,s*stride*8),18,17,6,ink)
        }
        c.translateBy(x:0,y:dance ? 0 : bob+breath+(pose?.lift ?? 0))
        oval(60,36,52,44,0x258599,3)
        box(33,17,54,10,5,snow)
        for y in [32.0,39] { oval(60,y,5,5,gold,1) }
        c.saveGState()
        c.translateBy(x:60,y:68)
        c.rotate(by:pose?.head ?? 0)
        c.translateBy(x:-60,y:-68)
        // Winter braids and antlers
        for s in [-1.0,1.0] {
            for i in 0..<3 {
                let d = Double(i)
                oval(60+s*(32+d*2)+(grabbed ? kick : stride)*d*2+(pose?.tail ?? 0)*d*0.22,59-d*10,17-d*2,16,palette.shade,2.5)
            }
            let x = 60+s*23
            for (width,tint) in [(10.0,ink),(5.0,gold)] {
                line(x,88,x+8*s,108,tint,width)
                line(x+4*s,98,x+15*s,102,tint,width)
            }
        }
        box(31,41,58,14,7,red,2.5)
        oval(60,74,76,56,palette.shade,3)
        oval(60,68,64,44,0xFFE0C7,2)
        for s in [-1.0,1.0] {
            let x = 60+s*15
            oval(x+s*6,61,10,5,0xFFA09A)
            if grabbed { oval(60+s*34,75,11,30,palette.fur,2); continue }
            if asleep || dance || pose?.closed == true || (pose?.wink == true && s > 0) || (drink && t>2.3 && t<4.2) || m.time.truncatingRemainder(dividingBy:3.7)>3.53 {
                line(x-5,67,x,69,ink,3)
                line(x,69,x+5,67,ink,3)
            } else {
                oval(x,69,10,14,ink)
                oval(x+1,72,4,4,snow)
                oval(x,65,5,3,0x4AB9D7)
            }
            oval(60+s*34,75,11,30,palette.fur,2)
        }
        c.move(to:CGPoint(x:27,y:77))
        c.addCurve(to:CGPoint(x:94,y:76),control1:CGPoint(x:23,y:108),control2:CGPoint(x:98,y:112))
        c.addCurve(to:CGPoint(x:64,y:87),control1:CGPoint(x:83,y:76),control2:CGPoint(x:73,y:79))
        c.addCurve(to:CGPoint(x:27,y:77),control1:CGPoint(x:52,y:76),control2:CGPoint(x:44,y:75))
        fill(palette.fur,2.4)
        oval(49,92,13,4,snow)
        star(84,85,9)
        if !grabbed { oval(60,59,dance ? 12 : 7,dance || pose?.surprised == true ? 12 : 4,ink) }
        if dance { oval(60,56,8,5,red) }
        c.restoreGState()
        if !drink && !grabbed {
            for s in [-1.0,1.0] {
                let x = 60+(pose?.hand(s).x ?? (s*(dance ? 37 : 22-stride*6)))
                let y = pose?.hand(s).y ?? (dance ? 49+s*wave*12 : 32+s*stride*6)
                line(60+s*18,37,x,y,ink,15)
                line(60+s*18,37,x,y,0x258599,10)
                oval(x,y,14,15,red,2)
            }
        }
    }
    if grabbed {
        // A clenched face, alternating punches and a pulsing comic anger mark.
        for s in [-1.0,1.0] {
            if !palette.isFemme {
                let x = 60+s*15
                oval(x,67,13,10,snow,2)
                oval(x-s*2,67,5,8,ink)
                line(x-s*7,70,x+s*8,76+shake,ink,4)
                oval(x+s*7,59,11,5,0xFF7777)
            }
            let fistX = 60+s*(35+4*shake)
            let fistY = 36+s*15*kick
            if palette.isFemme {
                let hand = CGPoint(x:60+s*(30+3*shake),y:76+s*11*kick)
                femmeReach(c,side:s < 0 ? 0 : 1,hand:hand)
                line(hand.x+s*4,hand.y-2*s*kick,hand.x+s*6,hand.y-9*s*kick,red,1.8)
                continue
            }
            line(60+s*19,35,fistX,fistY,ink,15)
            line(60+s*19,35,fistX,fistY,glove,10)
            oval(fistX,fistY,16,16,glove,2.5)
            for d in [-3.0,2.0] {
                line(fistX+d,fistY+5,fistX+d,fistY+2,ink,1.6)
            }
            line(fistX+s*11,fistY-6*s*kick,fistX+s*13,fistY-15*s*kick,red,3)
        }
        if !palette.isFemme {
            let h = 12+3*shake
            oval(60,55,18,h,0x792039,2.5)
            oval(60,55-h*0.23,11,4,0xFF7384)
            for x in [54.0,62.0] {
                c.move(to:CGPoint(x:x,y:55+h*0.32))
                c.addLine(to:CGPoint(x:x+4,y:55+h*0.32))
                c.addLine(to:CGPoint(x:x+2,y:54))
                fill(snow,0)
            }
        }
        c.translateBy(x:palette.isFemme ? 43 : 24,y:palette.isFemme ? 106 : 92)
        if palette.isFemme { c.scaleBy(x:0.62,y:0.62) }
        c.rotate(by:0.15*shake)
        for _ in 0..<4 {
            for (tint,w) in [(snow,6.0),(0xF02945,3.5)] {
                c.move(to:CGPoint(x:2,y:9))
                c.addQuadCurve(to:CGPoint(x:9,y:2),control:CGPoint(x:2,y:2))
                c.setStrokeColor(color(tint))
                c.setLineWidth(w)
                c.strokePath()
            }
            c.rotate(by:.pi/2)
        }
    }
    if carry {
        let h = 43+4*abs(stride)
        if palette.isFemme {
            femmeReach(c,side:1,hand:CGPoint(x:84,y:63+4*abs(stride)),shoulderY:84.5+3*abs(stride))
        } else {
            line(78,33,88,h,ink,16)
            line(78,33,88,h,glove,11)
            oval(88,h,16,15,glove,2)
        }
        for i in 0..<3 {
            let y = 24+Double(i)*11
            let x = 6+Double(i)*3+stride*3
            line(x,y,x+11,y,gold,3)
        }
        star(101,57+stride*3,6)
        if !palette.isFemme { line(71,68,82,68,ink,3) }
    }
    if drink && !palette.isFemme {
        func ramp(_ a:Double,_ b:Double) -> Double {
            let u = max(0,min(1,(t-a)/(b-a)))
            return u*u*(3-2*u)
        }
        let out = ramp(0,0.7)
        let twist = ramp(0.8,1.5)-ramp(4.8,5.3)
        let off = ramp(1.45,1.95)-ramp(4.45,4.85)
        let sip = ramp(1.95,2.55)-ramp(3.95,4.45)
        let x = 88-20*out-7*sip
        let y = 21+25*out+(13+breath)*sip
        let angle = sip*(1.91+0.11*sin(t*10))
        let wind = ramp(5.3,5.7)
        let fling = ramp(5.7,6)
        let reachX = 26*wind-13*fling
        let relax = ramp(6,6.45)
        let gripX = x+sin(angle)*23*out+reachX-6*relax
        let gripY = y-cos(angle)*23*out+12*wind+24*fling-26*relax
        let reach = ramp(0.3,0.85)-ramp(5.25,5.75)
        let capX = 39+(68-39)*reach-32*off
        let capY = 32+16*reach+4*twist-13*off + 4*sin(twist * .pi)
        for (sx,ex,ey) in [(79.0,gripX,gripY),(41.0,capX,capY)] {
            line(sx,35,ex,ey,ink,13)
            line(sx,35,ex,ey,glove,9)
        }
        c.saveGState()
        if t >= 6 {
            let f = min(1,(t-6)/1.25)
            let bounce = min(1,max(0,(t-7.25)/0.45))
            let cy = 64-50*f+236*f*(1-f)+36*bounce*(1-bounce)
            c.translateBy(x:81-64*f+9*bounce,y:cy)
            c.rotate(by:f*4.5 * .pi+bounce*0.14)
            let scale = 1-0.38*f
            c.scaleBy(x:scale,y:scale)
            c.translateBy(x:0,y:18)
            c.setAlpha(1-ramp(7.7,8))
        } else {
            c.translateBy(x:x+reachX,y:y+12*wind+24*fling)
            c.rotate(by:angle)
        }
        c.scaleBy(x:out+0.001,y:out+0.001)
        box(-5,-12,10,12,2,0xD5FAFF)
        box(-10,-36,20,29,6,0xB4ECFF,2.5)
        box(-8,-34,16,20-8*ramp(2.6,3.95),4,0x42BAEF,0)
        box(-10,-25,20,11,2,snow,1.5)
        star(0,-19,5)
        line(-6,-11,-6,-14,snow,2)
        if t >= 5.3 { box(-7,-1,14,7,2,red) }
        c.restoreGState()
        let capMove = ramp(1.45,1.55)-ramp(4.75,4.85)
        let lidX = x+(capX-x)*capMove
        let lidY = y+2+4*twist+(capY-y-2-4*twist)*capMove
        if out>0.05 && t < 5.3 {
            box(lidX-7*out,lidY-3*out,14*out,7*out,2,red)
            line(lidX+sin(twist*12)*4,lidY-1,lidX+sin(twist*12)*4,lidY+2,snow,1.6)
        }
        oval(gripX+6,gripY,12,13,glove,2)
        oval(capX-5,capY,12,12,glove,2)
    }
    c.restoreGState()
}
