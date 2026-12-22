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
    enum Step { case approach, climb, walk, perch, jump, hide, fall, ground, cross, cling }
    private(set) var step: Step?
    var active: Bool { step != nil }
    var tracking: Bool { support != nil }
    private var switchingScreen = false
    var delay = 6.0
    var requested = false
    private(set) var userTrip = false
    private var previousWindow: UInt32?
    private var stayed = 0
    private var support: UInt32?
    private var start = CGPoint.zero, target = CGPoint.zero
    private var elapsed = 0.0, duration = 1.0
    private var fraction = 0.0
    private var fromLeft = true, jumped = false
    private(set) var rotation = 0.0
    private(set) var mask: CGRect?
    var frame: Int { min(animationFrameCount-1,Int(elapsed/duration*Double(animationFrameCount))) }
    var secondsLeft: Double { duration-elapsed }
    var landing: Bool { step == .ground && elapsed < 0.64 }
    var landingFrame: Int { min(animationFrameCount-1,Int(elapsed/0.64*Double(animationFrameCount))) }
    var rate: Int { step == .ground ? 20 : 60 }

    mutating func cancel() {
        if active { delay = Double.random(in:14...23) }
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
        step = next
        rotation = 0
        mask = nil
    }

    mutating func update(_ dt:Double, world:Desktop, area:CGRect, size:Double,
                         position p:inout CGPoint, direction:inout Double,
                         canStart:Bool, dropped:Bool, speed:Double, articulated:Bool = false) -> Motion.Mode? {
        let s = size
        delay -= dt
        if !active {
            let near = world.windows.first { w in
                p.x+s/2 >= w.left && p.x+s/2 <= w.right && abs(p.y+s*0.93-w.frame.minY) < s*0.26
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
                    } else { begin(.jump,p,1.25) }
                } else {
                    fromLeft = Bool.random()
                    target = CGPoint(x:fromLeft ? area.minX : area.maxX-s,y:area.midY-s/2)
                    begin(.cross,p,min(5,max(1,abs(target.x-p.x)/speed)))
                }
            }
        }
        let w = world.windows.first { $0.id == support }
        if support != nil && w == nil {
            support = nil
            begin(.fall,p,max(0.2,sqrt(max(0,Double(area.maxY-s-p.y))/850)))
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
            let grip = articulated ? 0.725 : 0.91
            let side = fromLeft ? w.left-s*grip : w.right-s*(1-grip)
            let base = min(w.area.maxY-s,top+min(s*1.4,w.frame.height*0.5)-s/2)
            let edge = top-s*0.93
            let length = max(0,w.right-w.left-s)
            let x = w.left+length*fraction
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
            case .jump:
                direction = x >= start.x ? 1 : -1
                let headroom = max(0,min(start.y,edge)-w.area.minY)
                let height = articulated ? min(s,headroom/0.85) : s
                p = CGPoint(x:start.x+(x-start.x)*jump.x,y:max(w.area.minY,start.y+(edge-start.y)*jump.x-height*jump.y))
                rotation = direction*jump.angle
                if done { begin(.walk,p,max(1.2,min(7,length/speed))) }
            case .walk:
                if articulated && length < 2 { mode = .idle }
                direction = fromLeft ? 1 : -1
                p = CGPoint(x:w.left+length*(fromLeft ? glide.x : 1-glide.x),y:edge)
                if done { fraction = fromLeft ? 1 : 0; begin(.perch,p,4.8) }
            case .perch:
                mode = .sit
                let depth = articulated ? 0.26*FemmeGesture.perch(frame) : 0.14
                p = CGPoint(x:x,y:edge+depth*s)
                if done {
                    let others = world.windows.filter { $0.id != w.id && $0.area == w.area }
                    if !jumped, let next = others.min(by:{ abs($0.frame.midX-x)<abs($1.frame.midX-x) }) {
                        jumped = true
                        support = next.id
                        fromLeft = next.frame.midX > x
                        fraction = fromLeft ? 0 : 1
                        begin(.jump,p,1.3)
                    } else { mode = .idle; begin(.hide,p,2.8) }
                }
            case .hide:
                mode = .idle
                let cover = Reaction.cover.pose(frame)
                let offset = articulated ? 0.14*(1-phase/Double(animationFrameCount-1)) : 0
                p = CGPoint(x:x,y:edge+s*(cover.y-offset))
                mask = w.frame
                if done {
                    support = nil
                    begin(.fall,p,max(0.2,sqrt(max(0,Double(w.area.maxY-s-p.y))/850)))
                }
            default: break
            }
            p.x = max(w.area.minX,min(w.area.maxX-s,p.x))
            p.y = max(w.area.minY,min(w.area.maxY-s,p.y))
        } else {
            switch step {
            case .fall:
                mode = .idle
                let drop = Reaction.drop.pose(frame)
                p.y = start.y+(area.maxY-s-start.y)*drop.y
                rotation = direction*drop.angle
                if done { begin(.ground,p,4) }
            case .ground:
                p.x = max(area.minX,min(area.maxX-s,p.x))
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
                if done { begin(.fall,p,max(0.2,sqrt(max(0,Double(area.maxY-s-p.y))/850))) }
            default: cancel()
            }
        }
        return mode
    }
}
