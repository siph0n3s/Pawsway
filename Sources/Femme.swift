import AppKit
import ImageIO

// Coordinates are in the uploaded 167 x 301 drawing, measured from the top left.
// Cache the clipped pieces once, keeping the original JPEG and facial details intact.
private struct Piece {
    let image: CGImage
    let rect: CGRect

    init(_ source: CGImage, _ contour: [CGFloat]) {
        let path = CGMutablePath()
        path.move(to:CGPoint(x:contour[0],y:contour[1]))
        for i in stride(from:2,to:contour.count,by:2) {
            path.addLine(to:CGPoint(x:contour[i],y:contour[i+1]))
        }
        path.closeSubpath()
        rect = path.boundingBox.integral
        let ctx = CGContext(data:nil,width:Int(rect.width),height:Int(rect.height),bitsPerComponent:8,
                            bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x:-rect.minX,y:rect.maxY)
        ctx.scaleBy(x:1,y:-1)
        ctx.addPath(path)
        ctx.clip()
        ctx.translateBy(x:0,y:301)
        ctx.scaleBy(x:1,y:-1)
        ctx.draw(source,in:CGRect(x:0,y:0,width:167,height:301))
        image = ctx.makeImage()!
    }

    func draw(_ c: CGContext) {
        c.saveGState()
        c.translateBy(x:rect.minX,y:rect.maxY)
        c.scaleBy(x:1,y:-1)
        c.draw(image,in:CGRect(origin:.zero,size:rect.size))
        c.restoreGState()
    }
}

private struct FemmeRig {
    let head, hair, dress, tail, leftLock, rightLock: Piece

    static let shared: FemmeRig? = {
        let url = Bundle.main.url(forResource:"Famme",withExtension:"jpeg")
            ?? URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("Famme.jpeg")
        guard let file = CGImageSourceCreateWithURL(url as CFURL,nil),
              let original = CGImageSourceCreateImageAtIndex(file,0,nil) else { return nil }
        return FemmeRig(original)
    }()

    init(_ src:CGImage) {
        leftLock = Piece(src,[33,60,34,57,48,47,56,39,63,28,67,42,59,52,51,58,44,62,37,62])
        rightLock = Piece(src,[103,27,110,38,118,46,132,57,133,60,131,62,125,63,118,61,111,56,102,48,97,38])
        head = Piece(src,[56,41,63,28,60,23,57,28,56,21,57,18,60,17,67,20,
                          74,15,81,13,88,13,94,16,99,20,106,17,110,18,111,21,109,28,107,24,
                          104,27,110,38,108,46,104,49,109,54,101,53,95,56,86,59,80,59,70,56,
                          64,53,57,54,60,49,55,46])
        hair = Piece(src,[60,48,106,48,116,63,123,63,117,67,121,74,120,79,129,81,
                          119,85,113,96,118,100,103,102,98,105,84,87,68,105,49,100,
                          54,96,48,85,39,81,46,79,47,72,50,66,42,63,53,61])
        dress = Piece(src,[78,55,87,55,88,62,94,64,102,67,104,73,99,83,96,94,98,105,
                           108,118,126,141,132,139,131,142,135,142,134,147,128,159,
                           123,158,119,161,115,159,108,161,102,164,94,166,78,166,70,165,
                           62,166,57,162,50,159,47,161,42,159,39,160,32,149,31,142,35,142,
                           35,139,41,141,69,105,71,95,66,85,62,72,65,67,73,64,77,62])
        tail = Piece(src,[67,162,77,165,66,185,63,189,64,194,69,197,95,199,113,202,125,206,
                          134,211,140,221,141,231,138,240,132,247,124,252,116,254,98,255,
                          97,253,112,251,120,246,126,239,128,232,127,225,122,221,115,218,
                          104,216,71,215,55,213,45,210,39,205,36,198,37,191,40,183,48,175,58,168])
    }
}

private func pivot(_ c:CGContext,_ x:Double,_ y:Double,_ angle:Double) {
    c.translateBy(x:x,y:y)
    c.rotate(by:angle)
    c.translateBy(x:-x,y:-y)
}

// The arm and leg paths share joint centres. Only the projected length changes
// with perspective, so the widths of the cuffs, wrists and ankles stay stable.
private struct FemmeLimbs {
    let c: CGContext
    private let ink = 0x27242D, cloth = 0x39393E, fold = 0x53525A
    private let stocking = 0x555559, glove = 0xFAF3F5
    init(_ context:CGContext) { c = context }

    private func tint(_ n:Int) -> CGColor {
        CGColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat(n>>8&255)/255,blue:CGFloat(n&255)/255,alpha:1)
    }
    private func move(_ x:Double,_ y:Double) { c.move(to:CGPoint(x:x,y:y)) }
    private func line(_ x:Double,_ y:Double) { c.addLine(to:CGPoint(x:x,y:y)) }
    private func bend(_ x:Double,_ y:Double,_ u:Double,_ v:Double) {
        c.addQuadCurve(to:CGPoint(x:u,y:v),control:CGPoint(x:x,y:y))
    }
    private func finish(_ color:Int,_ width:Double = 1.5) {
        c.closePath()
        c.setFillColor(tint(color))
        c.setStrokeColor(tint(ink))
        c.setLineWidth(width)
        c.drawPath(using:width == 0 ? .fill : .fillStroke)
    }
    private func seam(_ color:Int,_ width:Double) {
        c.setStrokeColor(tint(color))
        c.setLineWidth(width)
        c.strokePath()
    }
    private func segment(_ from:CGPoint,_ to:CGPoint,_ draw:(Double)->Void) {
        let x = to.x-from.x, y = to.y-from.y
        c.saveGState()
        c.translateBy(x:from.x,y:from.y)
        c.rotate(by:atan2(-x,y))
        draw(hypot(x,y))
        c.restoreGState()
    }

    func arm(_ side:Double, hand:CGPoint, elbow:CGPoint, closed:Bool) {
        let shoulder = CGPoint(x:83+side*20,y:74)
        segment(shoulder,elbow) { l in
            move(-6,l)
            bend(-6,l*0.55,-9,5)
            bend(-10,-8,0,-7)
            bend(11,-6,8,7)
            line(5.5,l)
            bend(0,l+9,-6,l)
            finish(cloth)
            move(-6,3); bend(-4,-5,3,-4); seam(fold,2.2)
            move(-4,9); line(-3,l-6); seam(fold,1.6)
        }
        segment(elbow,hand) { l in
            let cuff = max(6,l-9)
            move(-5.5,0)
            bend(0,-6,5.5,0)
            bend(6,cuff*0.55,10,cuff)
            bend(0,cuff+4,-10,cuff)
            bend(-6,cuff*0.52,-5.8,0)
            finish(cloth)
            c.setFillColor(tint(cloth))
            c.fillEllipse(in:CGRect(x:-5,y:-5,width:10,height:10))
            move(-2,2); line(-5,cuff-3); line(-1,cuff-2); finish(fold,0)
            move(-9,cuff-6); bend(0,cuff-3,9,cuff-6)
            line(10,cuff+1); bend(0,cuff+5,-10,cuff+1); finish(0x302E35)
            move(-8,cuff-4); bend(0,cuff-1,8,cuff-4); seam(0x78727D,1.4)
            c.translateBy(x:0,y:cuff+0.5)
            c.scaleBy(x:side,y:1)
            if closed {
                move(-4,-1); line(4,-1); bend(9,4,5,10)
                bend(2,13,-4,10); bend(-8,6,-4,0); finish(glove,1.3)
                move(-5,5); bend(-1,2,2,6); seam(0xA79BA4,1.3)
            } else {
                move(-4,0); line(4,0); bend(7,6,6,15)
                bend(5,18,3,15); line(1,10); line(1,16)
                bend(-2,17,-3,10); line(-4,6)
                bend(-9,11,-9,8); bend(-8,5,-4,0)
                finish(glove,1.2)
                move(2,5); line(3,11); seam(0xC7BDC6,1.1)
            }
        }
    }

    func leg(_ side:Double, knee:CGPoint, ankle:CGPoint, toe:Double) {
        let hip = CGPoint(x:83+side*8.7,y:152)
        segment(hip,knee) { l in
            let band = min(20,l*0.52)
            move(-8,-3); line(8,-3); line(7,band+1); line(-7,band+1)
            finish(0xFFE3DF,1.3)
            move(-7.8,band); bend(0,band+3,7.8,band)
            line(6.6,l); bend(0,l+9,-6.6,l)
            finish(stocking,1.3)
            move(-7,band+4); bend(0,band+6,7,band+4); seam(0xB9B2B6,1.5)
            move(-5,band+8); line(-4,l-3); seam(0x6D6B72,1.5)
        }
        segment(knee,ankle) { l in
            move(-6.6,0); bend(-6,-6,0,-6); bend(6,-6,6.6,0)
            bend(9,l*0.36,4.7,l); bend(0,l+5,-4.7,l)
            bend(-9,l*0.37,-6.6,0); finish(stocking,1.25)
            c.setFillColor(tint(stocking))
            c.fillEllipse(in:CGRect(x:-6.5,y:-8,width:13,height:16))
            move(-4,2); bend(-6,l*0.41,-3,l*0.78); seam(0x747179,1.7)
            move(-5.5,l-9); bend(0,l-6,5.5,l-9); line(5,l); line(-5,l)
            finish(0xD2CACF,0)
            move(-5,l-1); bend(0,l+2,5,l-1); seam(ink,2.6)
        }
        c.saveGState()
        c.translateBy(x:ankle.x,y:ankle.y)
        c.rotate(by:toe)
        move(-5,-1); bend(0,2,5,-1); line(6,10)
        bend(6,18,0,19); bend(-6,18,-6,10); finish(0xC7C3C8,1.4)
        move(-6,9); bend(0,15,6,9); bend(7,19,0,20); bend(-7,19,-6,9)
        finish(ink,1.1)
        move(-4,14); line(-2,16); seam(0x777582,1.5)
        c.restoreGState()
    }
}

// Work in drawing coordinates even for targets supplied in desktop sprite space.
func femmeReach(_ c:CGContext, side:Int, hand:CGPoint, shoulderY:Double = 84.5) {
    let s = side == 0 ? -1.0 : 1.0
    let origin = CGPoint(x:83+s*20,y:74)
    let target = CGPoint(x:83+(hand.x-60)/0.36,y:74+(shoulderY-hand.y)/0.36)
    let dx = target.x-origin.x, dy = target.y-origin.y
    let distance = max(0.001,hypot(dx,dy))
    let reach = min(distance,80)
    let end = CGPoint(x:origin.x+dx*reach/distance,y:origin.y+dy*reach/distance)
    // Use a stable downward elbow when the hand is close to the face.
    let bend = max(0,min(1,(reach-38)/33))
    let along = (reach*reach+36*36-44*44)/(2*max(12,reach))
    let offset = sqrt(max(0,36*36-along*along))
    let jointX = (dx*along-s*dy*offset)/distance
    let jointY = (dy*along+s*dx*offset)/distance
    let fold = min(1,max(0,(s*dx+8)/26))
    let foldedX = 22 + 13*fold * max(0,min(1,dy/23))
    let foldedY = sqrt(36*36-foldedX*foldedX)
    var elbow = CGPoint(x:origin.x+(1-bend)*s*foldedX+bend*jointX,
                         y:origin.y+(1-bend)*foldedY+bend*jointY)
    // Keep room for the cuff when the forearm points towards the viewer.
    let forearm = hypot(elbow.x-end.x,elbow.y-end.y)
    if forearm < 19 {
        let extra = 19/max(0.001,forearm)
        elbow = CGPoint(x:end.x+(elbow.x-end.x)*extra,y:end.y+(elbow.y-end.y)*extra)
    }
    c.saveGState()
    c.translateBy(x:60,y:shoulderY)
    c.scaleBy(x:0.36,y:-0.36)
    c.translateBy(x:-83,y:-74)
    FemmeLimbs(c).arm(s,hand:end,elbow:elbow,closed:true)
    c.restoreGState()
}

// Details use the same top-left drawing space as the supplied artwork.
private struct FemmeDetails {
    let c: CGContext
    private func color(_ n:Int, _ alpha:Double = 1) -> CGColor {
        CGColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat(n>>8&255)/255,blue:CGFloat(n&255)/255,alpha:alpha)
    }
    func ellipse(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ n:Int,_ alpha:Double = 1) {
        c.setFillColor(color(n,alpha))
        c.fillEllipse(in:CGRect(x:x-w/2,y:y-h/2,width:w,height:h))
    }
    func line(_ x:Double,_ y:Double,_ u:Double,_ v:Double,_ n:Int,_ width:Double) {
        c.move(to:CGPoint(x:x,y:y))
        c.addLine(to:CGPoint(x:u,y:v))
        c.setLineWidth(width)
        c.setStrokeColor(color(n))
        c.strokePath()
    }

    func seat() {
        ellipse(83,252,76,12,0x211925,0.2)
        ellipse(83,248,62,11,0x2E2534)
        ellipse(83,246,54,6,0x846049)
        line(83,163,83,245,0x201C2C,12)
        line(81,167,81,244,0xCE9B61,2)
        c.setLineWidth(3)
        c.setStrokeColor(color(0xBC905B))
        c.strokeEllipse(in:CGRect(x:55,y:211,width:56,height:9))
        ellipse(83,161,94,20,0x301D31)
        ellipse(83,159,94,18,0xA77347)
        ellipse(83,154,94,20,0x6F183D)
        ellipse(83,151,92,17,0xB43554)
    }

    func collar(_ swing:Double) {
        line(76,62,90,62,0x18141E,4)
        line(83,63,83+swing,68,0x413036,1.5)
        ellipse(83+swing,68,7,7,0x241C25)
        ellipse(83+swing,68,5,5,0xF7BF65)
        ellipse(82+swing,67,2,2,0xFFEFAC)
        line(83,92,83,104,0xE6D6CA,1.7)
        line(78,97,88,97,0xE6D6CA,1.7)
    }

    func face(_ m:Motion, closed:Bool, wink:Bool, angry:Bool, sip:Double, blush:Double) {
        let dark = 0x160F1B
        for s in [-1.0,1.0] {
            let x = s < 0 ? 75.0 : 90.0
            ellipse(x,43,12.1,11.8,0xFFF0EE)
            ellipse(x+s*2,49,8,3.6,0xFF698F,0.26+blush*0.48)
            if closed || (wink && s<0) {
                c.move(to:CGPoint(x:x-5,y:43))
                c.addQuadCurve(to:CGPoint(x:x+5,y:43),control:CGPoint(x:x,y:wink ? 38 : 48))
                c.setLineWidth(1.9)
                c.setStrokeColor(color(dark))
                c.strokePath()
            } else {
                ellipse(x,43,11,10,0xFFFAFF)
                ellipse(x,43,8.8,10.8,s < 0 ? 0x141920 : 0xC00D4E)
                ellipse(x,45,6,5,s < 0 ? 0x313C48 : 0xFF5A85)
                if s < 0 {
                    line(x,39.5,x,46.5,0xFBFFFD,1.3)
                    line(x-2.1,42.7,x+2.1,42.7,0xFBFFFD,1.2)
                } else {
                    ellipse(x,42,2,6,0x780833)
                    ellipse(x+1.7,40.9,3.1,2.8,0xFFF8ED)
                    ellipse(x-1.5,45.6,1.6,1.6,0xFFF4F4)
                }
                c.move(to:CGPoint(x:x-5*s,y:40))
                c.addQuadCurve(to:CGPoint(x:x+6*s,y:40),control:CGPoint(x:x,y:36))
                c.addLine(to:CGPoint(x:x+7*s,y:38.8))
                c.setLineWidth(1.65)
                c.setStrokeColor(color(dark))
                c.strokePath()
            }
            if angry { line(x-s*5,41,x+s*5,36,dark,2.4) }
        }
        ellipse(82.5,52.7,11,5.4,0xFFECEC)
        if sip>0.2 || m.mode == .sleep {
            ellipse(82.5,52.5,3.4,2.6,dark)
        } else {
            let depth = angry ? 9.0 : (m.mode == .dance || wink ? 7.0 : 4.3)
            c.move(to:CGPoint(x:77.5,y:51.5))
            c.addQuadCurve(to:CGPoint(x:87.5,y:50.7),control:CGPoint(x:82,y:53.6))
            c.addQuadCurve(to:CGPoint(x:77.5,y:51.5),control:CGPoint(x:83,y:51.5+depth))
            c.setFillColor(color(0x0B0811))
            c.fillPath()
            if depth>5 { ellipse(85,52.6,1.4,2,0xFFFFFF) }
        }
    }
}

private struct ShotPose {
    var lift, tip, toast, empty, show, blush: Double
    init(_ t:Double) {
        func ramp(_ a:Double,_ b:Double) -> Double {
            let u = min(1,max(0,(t-a)/(b-a)))
            return u*u*(3-2*u)
        }
        show = ramp(0.08,0.45)-ramp(4.24,4.62)
        toast = ramp(0.35,1.03)-ramp(3.5,4.45)
        lift = ramp(1.4,2.04)-ramp(2.98,3.65)
        tip = ramp(2.0,2.64)-ramp(2.8,3.16)
        empty = ramp(2.24,2.79)
        blush = ramp(2.52,3.14)-ramp(4.12,4.8)
    }

    func draw(_ c:CGContext, mouth:CGPoint, shoulderY:Double) {
        let angle = 0.08*toast+0.44*lift+1.30*tip
        let scale = 0.78
        let x = (78+5*toast)*(1-lift)+(mouth.x+2.2)*lift
        let y = (69+21*toast)*(1-lift)+(mouth.y+1.0*tip)*lift
        let grip = CGPoint(x:x+scale*(5.5*sin(angle)+2.6*cos(angle)),y:y+scale*(2.6*sin(angle)-5.5*cos(angle)))
        femmeReach(c,side:1,hand:grip,shoulderY:shoulderY)
        guard show>0.001 else { return }
        c.saveGState()
        c.translateBy(x:x,y:y)
        c.rotate(by:angle)
        c.scaleBy(x:scale,y:scale)
        c.setAlpha(show)
        let d = FemmeDetails(c:c)
        func vessel() {
            c.move(to:CGPoint(x:-4.6,y:0))
            c.addLine(to:CGPoint(x:-3.2,y:-10.5))
            c.addLine(to:CGPoint(x:3.2,y:-10.5))
            c.addLine(to:CGPoint(x:4.6,y:0))
            c.closePath()
        }
        vessel()
        c.setFillColor(CGColor(srgbRed:0.88,green:0.96,blue:1,alpha:0.65))
        c.setStrokeColor(CGColor(srgbRed:0.20,green:0.12,blue:0.21,alpha:1))
        c.setLineWidth(1.15)
        c.drawPath(using:.fillStroke)
        c.saveGState()
        vessel()
        c.clip()
        c.rotate(by:-angle)
        if empty < 1 {
            c.setFillColor(CGColor(srgbRed:0.94,green:0.22,blue:0.16,alpha:1-empty))
            c.fill(CGRect(x:-14,y:-16,width:28,height:13.4+2*tip-11*empty))
            d.line(-10,-2.6+2*tip-11*empty,10,-2.6+2*tip-11*empty,0xFFD071,0.8)
        }
        c.restoreGState()
        d.ellipse(0,0,10.3,3.2,0x382234)
        d.ellipse(0,0,9.7,2.5,0xFFFEF6)
        d.ellipse(0,0,7.5,1.5,0x8B6670)
        d.line(-3.5,-1.4,-2.5,-8.7,0xFFF7E9,0.85)
        d.line(-2.7,-9.4,2.7,-9.4,0xFFF9DF,1)
        for i in 0..<3 {
            let v = -4.2-Double(i)*1.45
            d.line(0.8+Double(i)*0.5,v,4.5,v+0.25,0x4D3643,1.9)
            d.line(0.8+Double(i)*0.5,v,4.5,v+0.25,0xFFF1EF,1.2)
        }
        c.restoreGState()
    }
}

func drawFemme(_ m:Motion,in c:CGContext) {
    guard let rig = FemmeRig.shared else { return }
    let t = m.actionTime
    let held = m.mode == .grabbed || m.mode == .angry
    let sleeping = m.mode == .sleep
    let seated = sleeping || m.mode == .sit
    let dancing = m.mode == .dance
    let running = m.mode == .run || m.mode == .carry
    let beat = max(0,min(1,t/3))
    let a = m.mode == .extraA ? pow(sin(.pi*beat),2) : 0
    let b = m.mode == .extraB ? pow(sin(.pi*beat),2) : 0
    let shot = ShotPose(m.mode == .drink ? t : 0)
    let dancePhase = t * 2 * .pi / 2
    let stride = held ? sin(t*8 * .pi) : (dancing ? sin(dancePhase) : (running ? sin(m.phase) : 0))
    let period = sleeping ? 2.0 : 3.0
    let rhythm = running ? m.phase : (dancing ? dancePhase : (held ? t*2 * .pi : m.time*period))
    let breath = sin(rhythm)
    let gesture = m.gesture
    let seatWeight = m.dangling ? FemmeGesture.perch(Int(m.phase/(2 * .pi)*Double(animationFrameCount)+1e-8)) : 1.0
    let drop = gesture?.bend ?? (sleeping ? 66.0 : (seated ? 35*seatWeight : 0))
    let lift = running ? 5*stride*stride : (dancing ? 4*sin(2*dancePhase) : 0)
    let details = FemmeDetails(c:c)
    c.saveGState()
    c.interpolationQuality = .high
    c.translateBy(x:60,y:111.5)
    c.scaleBy(x:0.36,y:-0.36)
    c.translateBy(x:-83,y:drop-lift)
    if m.mode == .sit && !m.dangling { details.seat() }
    if let g = gesture, g.sit > 0 {
        c.saveGState()
        c.setAlpha(g.sit)
        c.translateBy(x:0,y:35-drop)
        details.seat()
        c.restoreGState()
    }
    let lean = gesture?.lean ?? (dancing ? 0.095*stride : (m.mode == .run ? 0.076 : 0))
    c.saveGState()
    pivot(c,68,164,0.076*sin(rhythm-0.45)+0.115*stride-0.23*b+(gesture?.trail ?? 0)-(seated ? 0.56*seatWeight : 0))
    rig.tail.draw(c)
    // Continue the tail behind the stockings where the reference is occluded.
    c.setFillColor(CGColor(srgbRed:0.15,green:0.147,blue:0.169,alpha:1))
    c.move(to:CGPoint(x:63,y:197))
    c.addLine(to:CGPoint(x:103,y:201))
    c.addLine(to:CGPoint(x:103,y:215))
    c.addLine(to:CGPoint(x:63,y:214))
    c.fillPath()
    c.restoreGState()
    let limbs = FemmeLimbs(c)
    for s in [-1.0,1.0] {
        let k = s*stride
        let knee, ankle: CGPoint
        let toe: Double
        if let gesture {
            (knee,ankle,toe) = gesture.leg(s)
        } else if m.dangling {
            let swing = s*sin(2*rhythm)
            knee = CGPoint(x:83+s*10+11*seatWeight,y:201-(20-2*s)*seatWeight)
            ankle = CGPoint(x:83+s*11+(12-s+6*swing)*seatWeight,
                            y:273-(34+7*swing+4*swing*swing)*seatWeight)
            toe = -s*0.08*(1-seatWeight)+(-0.13+0.21*swing)*seatWeight
        } else if m.mode == .sit {
            knee = CGPoint(x:94+s*8,y:178+2*s)
            ankle = CGPoint(x:98-s*8+6*sin(rhythm-0.4),y:229+s*5+3*breath)
            toe = -0.21+0.14*breath
        } else if sleeping {
            knee = CGPoint(x:95+s*9,y:175+s*2)
            ankle = CGPoint(x:108+s*9,y:208+s*2)
            toe = -0.34
        } else if running {
            // Offset the two foot tracks and lift only the returning leg.
            let recovery = max(0,s*cos(m.phase))
            let swing = recovery*recovery
            let forward = max(0,k), back = max(0,-k)
            let footX = 83+s*12+(11+8*stride)*k-5*swing
            let kneeX = 83+s*10+(6+5*stride)*k+9*swing
            knee = CGPoint(x:kneeX,y:202-11*swing-4*forward)
            ankle = CGPoint(x:footX,y:272+lift-35*swing-7*back*back)
            toe = 0.32*back-0.21*forward+0.29*swing
        } else {
            let spread = held ? 13+7*stride : (dancing ? 5+4*stride : 0)
            let up = held ? 13+10*k : (dancing ? 18*max(0,k)-lift : 0)
            knee = CGPoint(x:83+s*(10+spread*0.5),y:201-up*0.3)
            ankle = CGPoint(x:83+s*(11+spread),y:273-up)
            toe = -s*(0.08+spread*0.012)
        }
        limbs.leg(s,knee:knee,ankle:ankle,toe:toe)
    }
    c.translateBy(x:0,y:-1.3*breath)
    pivot(c,83,144,lean)
    c.saveGState()
    pivot(c,83,58,-lean*0.65+0.042*sin(rhythm-0.6))
    rig.hair.draw(c)
    c.restoreGState()
    rig.dress.draw(c)
    details.collar(1.3*sin(rhythm-0.36))
    if !held {
        for s in [-1.0,1.0] {
            if s > 0 && (m.mode == .carry || m.mode == .drink) { continue }
            var elbow = CGPoint(x:83+s*26,y:106)
            var hand = CGPoint(x:83+s*(59+2*breath),y:139)
            if let gesture {
                (elbow,hand) = gesture.arm(s)
            } else if m.mode == .sit && s < 0 {
                elbow = CGPoint(x:41,y:101)
                hand = CGPoint(x:60,y:54)
            } else if m.mode == .drink {
                elbow = CGPoint(x:40,y:99)
                hand = CGPoint(x:68,y:110+2*breath)
            } else if seated {
                elbow = CGPoint(x:83+s*25,y:107)
                hand = CGPoint(x:87+s*9,y:137)
            } else if dancing {
                let reach = 0.5+0.5*s*stride
                elbow = CGPoint(x:83+s*(42+9*reach),y:97-36*reach)
                hand = CGPoint(x:83+s*(18+45*reach),y:122-95*reach+5*cos(dancePhase))
            } else if running {
                let swing = s*sin(m.phase-0.24)
                elbow = CGPoint(x:83+s*33-7*swing,y:103+3*swing)
                hand = CGPoint(x:83+s*38-22*swing,y:117+13*swing-3*abs(stride))
            } else {
                elbow.x += s*13*b
                hand.y -= b*31
                if s < 0 {
                    hand.x += a*45
                    hand.y -= a*66
                }
            }
            if m.dangling {
                let rest = 1-seatWeight
                elbow.x += rest*(83+s*26-elbow.x)
                elbow.y += rest*(106-elbow.y)
                hand.x += rest*(83+s*59-hand.x)
                hand.y += rest*(139-hand.y)
            }
            limbs.arm(s,hand:hand,elbow:elbow,closed:running)
        }
    }
    c.saveGState()
    let nod = dancing ? 0.11*sin(dancePhase-0.65) : (running ? 0.045*stride : 0.03*breath)
    let tilt = (gesture?.nod ?? (sleeping ? 0.33 : (seated ? -0.18*seatWeight : nod)))+0.14*a-0.1*b-0.22*shot.tip
    pivot(c,83,58,tilt)
    c.translateBy(x:83,y:58-3*shot.tip)
    c.scaleBy(x:1.105,y:1.105)
    c.translateBy(x:-83,y:-58)
    let flutter = (running ? 0.22 : (dancing ? 0.27 : 0.085))*sin(rhythm-0.7)
    for side in [-1.0,1.0] {
        c.saveGState()
        pivot(c,83+side*20,38,side*(flutter-0.14*shot.toast))
        (side < 0 ? rig.leftLock : rig.rightLock).draw(c)
        c.restoreGState()
    }
    rig.head.draw(c)
    let blink = cos(rhythm-4.8) > 0.989 && !running && !held
    let wink = gesture?.wink == true || a>0.5 || (dancing && stride>0.8) || (m.mode == .sit && breath>0.88)
    details.face(m,closed:gesture?.closed == true || sleeping || blink || shot.tip>0.17,wink:wink,angry:held,sip:shot.lift,blush:shot.blush)
    c.restoreGState()
    c.restoreGState()
    if m.mode == .drink {
        shot.draw(c,mouth:CGPoint(x:59.8-0.5*shot.tip,y:92.0+0.47*breath+1.1*shot.tip),
                  shoulderY:84.86+0.47*breath)
    }
    guard a > 0.01 || b > 0.01 else { return }
    c.saveGState()
    let ruby = 0xF13775, ink = 0x241D2C, white = 0xFFFFFF
    func color(_ n: Int) -> CGColor {
        CGColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat(n>>8&255)/255,blue:CGFloat(n&255)/255,alpha:1)
    }
    func point(_ x:Double,_ y:Double) -> CGPoint { CGPoint(x:x,y:y) }
    func start(_ x:Double,_ y:Double) { c.move(to:point(x,y)) }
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
    func oval(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ tint:Int,_ width:Double = 0) {
        c.addEllipse(in:CGRect(x:x-w/2,y:y-h/2,width:w,height:h))
        fill(tint,width)
    }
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
