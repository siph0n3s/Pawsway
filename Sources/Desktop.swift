import AppKit

// Global screen points, y increasing downwards (negated AppKit y).
struct Ledge {
    let id: UInt32
    let frame: CGRect
    let area: CGRect
    var left: Double
    var right: Double

    static func visible(_ windows:[(UInt32,CGRect)], areas:[CGRect], size:Double) -> [Ledge] {
        var result = [Ledge]()
        var above = [CGRect]()
        for (id,r) in windows {
            defer { above.append(r) }
            guard r.width >= size, r.height >= size*0.65 else { continue }
            var best: Ledge?
            for a in areas where r.minY >= a.minY+size*0.94 && r.minY < a.maxY-size*0.25 {
                var spans = [(max(r.minX,a.minX),min(r.maxX,a.maxX))]
                for blocker in above where blocker.maxY > r.minY-size*0.75 && blocker.minY <= r.minY+2 {
                    spans = spans.flatMap { l,h in
                        [(l,min(h,blocker.minX)),(max(l,blocker.maxX),h)].filter { $0.1-$0.0 >= size }
                    }
                }
                for (l,h) in spans where h-l >= size {
                    if let old = best, old.right-old.left >= h-l { continue }
                    best = Ledge(id:id,frame:r,area:a,left:l,right:h)
                }
            }
            if let best { result.append(best) }
        }
        return result
    }
}

struct Desktop {
    var areas: [CGRect]
    var windows: [Ledge]
    static func flip(_ rect:CGRect) -> CGRect {
        CGRect(x:rect.minX,y:-rect.maxY,width:rect.width,height:rect.height)
    }
    static func read(size:Double) -> Desktop {
        let screens = NSScreen.screens
        let areas = screens.map { flip($0.visibleFrame) }
        let origin = screens.first?.frame.maxY ?? 0
        let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        let windows: [(UInt32,CGRect)] = rows.compactMap { row in
            guard row[kCGWindowLayer as String] as? Int == 0,
                  row[kCGWindowOwnerPID as String] as? Int32 != getpid(),
                  (row[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
                  let id = row[kCGWindowNumber as String] as? UInt32,
                  let dict = row[kCGWindowBounds as String] as? NSDictionary,
                  let box = CGRect(dictionaryRepresentation:dict) else { return nil }
            return (id,box.offsetBy(dx:0,dy:-origin))
        }
        return Desktop(areas:areas,windows:Ledge.visible(windows,areas:areas,size:size))
    }
}

struct Excursion {
    enum Step { case approach, climb, walk, perch, runup, jump, hide, fall, ground, cross, cling }
    private(set) var step: Step?
    var active: Bool { step != nil }
    var tracking: Bool { support != nil || step == .fall }
    private var switchingScreen = false
    var delay = 6.0
    var requested = false
    private(set) var userTrip = false
    private var previousWindow: UInt32?
    private var stayed = 0
    private var support: UInt32?
    private var departed: UInt32?
    private var start = CGPoint.zero, target = CGPoint.zero
    private var elapsed = 0.0, duration = 1.0
    private var fraction = 0.0
    private var fromLeft = true, jumped = false
    private var velocity = CGPoint.zero
    private var previousTop: CGPoint?
    private var nextWindow: UInt32?
    private var caught = false
    private var skid = 0.0
    private(set) var lean = 0.0
    private(set) var impact = 0.0
    private var landTime: Double { 0.42+0.36*impact }

    mutating func resize(by delta:Double) {
        start.x += delta/2
        start.y += delta
        target.x += delta/2
        target.y += delta
    }

    mutating func launch(_ speed:CGPoint) {
        cancel()
        userTrip = true
        velocity = speed
        begin(.fall,.zero,1)
    }

    private mutating func fall(_ p:CGPoint,dx:Double = 0) {
        departed = support
        support = nil
        velocity = CGPoint(x:dx,y:0)
        begin(.fall,p,1)
    }

    private mutating func fly(_ dt:Double, _ world:Desktop, _ area:CGRect, _ s:Double,
                              _ grip:Double, _ sole:Double, _ p:inout CGPoint, _ direction:inout Double) {
        let count = max(1,Int(ceil(dt*120)))
        let h = dt/Double(count)
        for _ in 0..<count {
            let old = p
            p.x += velocity.x*h
            p.y += velocity.y*h+850*h*h
            velocity.y += 1700*h
            if abs(velocity.x)>1 { direction = velocity.x>0 ? 1 : -1 }
            if p.x < area.minX || p.x > area.maxX-s {
                p.x = max(area.minX,min(area.maxX-s,p.x))
                velocity.x = 0
            }
            if p.y < area.minY { p.y = area.minY; velocity.y = max(0,velocity.y) }
            guard velocity.y >= 0 else { continue }
            let center = p.x+s/2
            for w in world.windows where w.area == area && w.id != departed {
                let feet = w.frame.minY-s*sole
                let hands = w.frame.minY-s*0.30
                if old.y <= feet && p.y >= feet && center >= w.left && center <= w.right {
                    support = w.id
                    fraction = min(1,max(0,(p.x-w.left)/max(1,w.right-w.left-s)))
                    p.y = feet
                    jumped = true
                    impact = min(1,velocity.y/1450)
                    skid = velocity.x*0.055
                    begin(.perch,p,3+impact*2)
                    return
                }
                let left = center < w.left
                let reach = (grip-0.5)*s
                let gap = left ? w.left-center : center-w.right
                if old.y <= hands && p.y >= hands && gap >= 0 && gap <= reach &&
                    (left ? w.left == w.frame.minX : w.right == w.frame.maxX) {
                    support = w.id
                    fromLeft = left
                    fraction = left ? 0 : 1
                    direction = left ? 1 : -1
                    p.x = left ? w.left-s*grip : w.right-s*(1-grip)
                    p.y = hands
                    caught = true
                    jumped = true
                    begin(.climb,p,1.15)
                    return
                }
            }
            if p.y >= area.maxY-s {
                p.y = area.maxY-s
                impact = min(1,velocity.y/1450)
                skid = velocity.x*0.085
                begin(.ground,p,1.5+3*impact)
                return
            }
        }
    }
    private(set) var rotation = 0.0
    private(set) var mask: CGRect?
    var frame: Int { min(animationFrameCount-1,Int(elapsed/duration*Double(animationFrameCount))) }
    var secondsLeft: Double { duration-elapsed }
    var landing: Bool { step == .ground && elapsed < landTime }
    var landingFrame: Int { min(animationFrameCount-1,Int(elapsed/landTime*Double(animationFrameCount))) }
    var rate: Int { step == .ground && !landing ? 20 : 60 }

    mutating func cancel() {
        if active { delay = Double.random(in:14...23) }
        skid = 0; impact = 0; velocity = .zero; lean = 0
        departed = nil
        step = nil
        userTrip = false
        requested = false
        support = nil
        rotation = 0
        mask = nil
    }

    private mutating func begin(_ next:Step,_ p:CGPoint,_ seconds:Double) {
        start = p
        elapsed = 0
        duration = seconds
        if next != .runup { nextWindow = nil }
        if next != .climb { caught = false }
        if next != .perch && next != .ground && next != .walk { skid = 0 }
        previousTop = nil
        lean = 0
        step = next
        rotation = 0
        mask = nil
    }

    mutating func update(_ dt:Double, world:Desktop, area:CGRect, size:Double,
                         position p:inout CGPoint, direction:inout Double,
                         canStart:Bool, dropped:Bool, speed:Double, femme:Bool = false, widthRatio:Double = 1, keepVisible:Bool = false) -> Motion.Mode? {
        let s = size
        let sole = femme ? 0.95 : 0.93
        let grip = 0.5+(femme ? 0.225 : 0.41)*widthRatio
        delay -= dt
        if !active {
            let near = world.windows.first { w in
                p.x+s/2 >= w.left && p.x+s/2 <= w.right && abs(p.y+s*sole-w.frame.minY) < s*0.26
            }
            if dropped, let w = near {
                userTrip = true
                support = w.id
                fraction = min(1,max(0,(p.x-w.left)/max(1,w.right-w.left-s)))
                jumped = true
                begin(.perch,p,5)
            } else {
                guard requested || (delay <= 0 && canStart) else { return nil }
                let force = requested
                userTrip = requested
                requested = false
                jumped = false
                let choices = world.windows.filter { $0.area == area }
                let other = world.areas.filter { $0 != area }
                switchingScreen = !force && !other.isEmpty && (stayed >= 2 || (stayed > 0 && Bool.random()))
                stayed = switchingScreen ? 0 : stayed+1
                if switchingScreen {
                    let a = other.randomElement()!
                    target = CGPoint(x:a.midX-s/2,y:a.maxY-s)
                    begin(.cross,p,min(8,max(1,hypot(target.x-p.x,target.y-p.y)/(2*speed))))
                } else if !choices.isEmpty && (force || Int.random(in:0..<5) != 0) {
                    let fresh = choices.filter { $0.id != previousWindow }
                    let w = force ? choices.min { abs($0.frame.midX-p.x) < abs($1.frame.midX-p.x) }! :
                        (fresh.randomElement() ?? choices[0])
                    previousWindow = w.id
                    support = w.id
                    let canLeft = w.left == w.frame.minX && w.left-s >= area.minX
                    let canRight = w.right == w.frame.maxX && w.right+s <= area.maxX
                    fromLeft = canLeft && (!canRight || p.x < w.frame.midX)
                    fraction = fromLeft ? 0 : 1
                    if canLeft || canRight {
                        begin(.approach,p,min(5,max(0.8,abs(p.x-(fromLeft ? w.left : w.right))/speed)))
                    } else { nextWindow = w.id; begin(.runup,p,0.48) }
                } else {
                    fromLeft = Bool.random()
                    target = CGPoint(x:fromLeft ? area.minX : area.maxX-s,y:area.midY-s/2)
                    begin(.cross,p,min(5,max(1,abs(target.x-p.x)/speed)))
                }
            }
        }
        if keepVisible && step == .hide { fall(p) }
        let w = world.windows.first { $0.id == support }
        if support != nil && w == nil {
            fall(p)
        }
        // Match the fall pose to the ballistic arrival time, including upward throws.
        if step == .fall && elapsed == 0 {
            let v = Double(velocity.y)
            let height = max(0,Double(area.maxY-s-p.y))
            duration = max(0.12,(sqrt(v*v+3400*height)-v)/1700)
        }
        elapsed += dt
        let done = elapsed >= duration
        // Interpolate the path between the 144 samples on long walks.
        let phase = min(1,elapsed/duration)*Double(animationFrameCount-1)
        let i = Int(phase)
        var glide = Reaction.glide.pose(i)
        let next = Reaction.glide.pose(min(animationFrameCount-1,i+1))
        glide.x += (next.x-glide.x)*(phase-Double(i))
        let jump = Reaction.leap.pose(frame)
        func blend(_ a:Double,_ b:Double) -> Double { a+(b-a)*glide.x }
        var mode = Motion.Mode.run
        if let w {
            let top = w.frame.minY
            let side = fromLeft ? w.left-s*grip : w.right-s*(1-grip)
            let base = caught ? top-s*0.30 : min(w.area.maxY-s,top+min(s*1.4,w.frame.height*0.5)-s/2)
            let edge = top-s*sole
            let length = max(0,w.right-w.left-s)
            let x = w.left+length*fraction
            let origin = w.frame.origin
            if step == .walk || step == .perch || step == .runup {
                lean *= exp(-6*dt)
                if let old = previousTop {
                    let dx = origin.x-old.x, dy = origin.y-old.y
                    lean = max(-0.32,min(0.32,lean+dx/s*0.48))
                    if hypot(dx,dy) > s*1.15 {
                        fall(p,dx:max(-650,min(650,dx*2)))
                        return .idle
                    }
                }
                previousTop = origin
            }
            let slide = 1-pow(max(0,1-elapsed/0.32),2)
            switch step {
            case .approach:
                direction = side >= start.x ? 1 : -1
                p = CGPoint(x:blend(start.x,side),y:blend(start.y,base))
                if done { begin(.climb,p,1.65) }
            case .climb:
                direction = fromLeft ? 1 : -1
                let reach = max(0,(glide.x-0.68)/0.32)
                p = CGPoint(x:side+(x-side)*reach,y:base+(edge-base)*min(1,glide.x*1.25))
                rotation = direction*glide.y
                if done { begin(.walk,p,max(1.2,min(7,length/speed))) }
            case .runup:
                guard let dest = world.windows.first(where:{ $0.id == nextWindow }) else {
                    fall(p); return .idle
                }
                let sign = dest.frame.midX >= start.x ? 1.0 : -1.0
                direction = sign
                let onLedge = dest.id != w.id
                let originX = onLedge ? x : start.x
                let u = min(1,elapsed/duration)
                let push = u < 0.4 ? -sin(u/0.4 * .pi/2) : pow((u-0.4)/0.6,2)-1
                let low = onLedge ? w.left : area.minX
                let high = (onLedge ? w.right : area.maxX)-s
                let room = sign > 0 ? originX-low : high-originX
                let advance = max(0,0.46*s-room)*u*u
                p.x = min(high,max(low,originX+sign*(min(0.46*s,room)*push+advance)))
                if onLedge { p.y = edge }
                if done {
                    support = dest.id
                    fromLeft = sign > 0
                    fraction = fromLeft ? 0 : 1
                    begin(.jump,p,1.25)
                }
            case .jump:
                direction = x >= start.x ? 1 : -1
                let headroom = max(0,min(start.y,edge)-w.area.minY)
                let height = min(s,headroom/0.85)
                p = CGPoint(x:start.x+(x-start.x)*jump.x,y:max(w.area.minY,start.y+(edge-start.y)*jump.x-height*jump.y))
                rotation = direction*jump.angle
                if done {
                    skid = min(length*0.55,abs(x-start.x)*0.1)
                    begin(.walk,p,max(1.2,min(7,length/speed)))
                }
            case .walk:
                if length < 2 { mode = .idle }
                direction = fromLeft ? 1 : -1
                let distance = (length-min(length,skid))*glide.x+min(length,skid)*slide
                p = CGPoint(x:w.left+(fromLeft ? distance : length-distance),y:edge)
                if done { skid = 0; fraction = fromLeft ? 1 : 0; begin(.perch,p,4.8) }
            case .perch:
                mode = .sit
                let depth = femme ? 0.26*BodyGesture.perch(frame) : 0.14
                p = CGPoint(x:min(w.right-s,max(w.left,x+skid*slide)),y:edge+depth*s)
                if slide >= 1 && skid != 0 {
                    fraction = min(1,max(0,(p.x-w.left)/max(1,length)))
                    skid = 0
                }
                if done {
                    let others = world.windows.filter { $0.id != w.id && $0.area == w.area }
                    if !jumped, let next = others.min(by:{ abs($0.frame.midX-x)<abs($1.frame.midX-x) }) {
                        jumped = true
                        nextWindow = next.id
                        fraction = min(1,max(0,(p.x-w.left)/max(1,length)))
                        begin(.runup,p,0.48)
                    } else if keepVisible { mode = .idle; fall(p) }
                    else { mode = .idle; begin(.hide,p,2.8) }
                }
            case .hide:
                mode = .idle
                let cover = Reaction.cover.pose(frame)
                let offset = femme ? 0.14*(1-phase/Double(animationFrameCount-1)) : 0
                p = CGPoint(x:x,y:edge+s*(cover.y-offset))
                mask = w.frame
                if done {
                    fall(p)
                }
            default: break
            }
            p.x = max(w.area.minX,min(w.area.maxX-s,p.x))
            p.y = max(w.area.minY,min(w.area.maxY-s,p.y))
        } else {
            switch step {
            case .fall:
                mode = .idle
                rotation = direction*Reaction.drop.pose(frame).angle
                fly(dt,world,area,s,grip,sole,&p,&direction)
            case .ground:
                let slide = 1-pow(max(0,1-elapsed/0.32),2)
                p.x = max(area.minX,min(area.maxX-s,start.x+skid*slide))
                rotation = direction*impact*0.17*sin(.pi*min(1,elapsed/landTime))
                mode = .sit
                p.y = area.maxY-s
                if done { mode = .idle; cancel() }
            case .cross:
                direction = target.x >= start.x ? 1 : -1
                p = CGPoint(x:blend(start.x,target.x),y:blend(start.y,target.y))
                if switchingScreen && !world.areas.contains(where:{ $0.contains(CGPoint(x:target.x+s/2,y:target.y+s/2)) }) {
                    cancel()
                    return .idle
                }
                if done {
                    if switchingScreen { begin(.ground,p,4) }
                    else { begin(.cling,p,2.2) }
                }
            case .cling:
                mode = .idle
                direction = fromLeft ? -1 : 1
                rotation = direction*glide.y
                p.y = start.y+s*0.25*glide.x
                if done { fall(p) }
            default: cancel()
            }
        }
        return mode
    }
}
