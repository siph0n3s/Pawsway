import Foundation

struct Motion {
    enum Mode { case idle, run, sleep, sit, dance, drink, grabbed, carry, angry, extraA, extraB }
    var mode = Mode.idle
    private(set) var femme = false
    var hasExtras = true
    static let shotDuration = 4.8
    private var drinkDuration: Double { femme ? Self.shotDuration : 8 }
    var mind = Temperament()
    var outing = Excursion()
    var alwaysOnTop = false
    var dangling = false
    var gesture: BodyGesture?
    var desktop: Desktop?
    private var justDropped = false
    mutating func visitWindows() {
        guard mode != .grabbed else { return }
        cancelChase()
        resetPlan()
        intro = false
        outing.requested = true
    }
    var reaction: Reaction?
    private var manual = false, edgeTrip = false, settling = false, released = false
    private var recoilStart = 0.0
    private var dragVelocity = CGPoint.zero
    private var swing = 0.0, travel = 0.0, pace = 0.0
    private mutating func stride(_ dt:Double, distance:Double, limit:Double) -> Double {
        let acceleration = limit*4.5
        let target = min(limit,sqrt(2*acceleration*max(0,distance)))
        pace += min(acceleration*dt,max(-acceleration*dt,target-pace))
        return min(distance,pace*dt)
    }
    private var longHold = false

    private(set) var cue: SystemCue?
    private var quietLeft: Bool?

    // Only cancel an action we started. Hotkeys, grabs and window commands win.
    mutating func respond(_ event:SystemCue?) {
        guard event != cue, mode != .grabbed, !chasing, !manual, !released,
              !outing.requested, !outing.userTrip, !intro else { return }
        resetPlan()
        cue = event
        previousCursor = nil
        remaining = 4
        switch event {
        case .away,.bedtime: mode = .sleep
        case .download,.writing: mode = .sit
        case .tired: mode = .sleep
        case .music: musicStep(first:true)
        case .birthday: mode = .dance
        case .charging,.welcome:
            reaction = .joy
            mode = .idle
            mind.mood = min(100,mind.mood+10)
        case nil: mode = .idle; remaining = 1.2
        }
    }

    private mutating func resetPlan() {
        pace = 0
        cue = nil
        quietLeft = nil
        outing.cancel()
        dangling = false
        justDropped = false
        reaction = nil
        edgeTrip = false
        manual = false
        settling = false
        released = false
        following = false
        destination = nil
        actionTime = 0
    }

    private mutating func react(_ kind:Reaction) {
        resetPlan()
        reaction = kind
        recoilStart = x
        mode = kind == .inspect || kind == .sulk ? .sit : .idle
        remaining = kind.duration
    }

    private var sinceListen = 0, sinceRest = 0, sinceDance = 0
    private mutating func musicStep(first:Bool = false) {
        if first { sinceListen = 0; sinceRest = 0; sinceDance = 0; mode = .idle }
        let listened = reaction == .listen
        let danced = mode == .dance && !first
        let tired = mind.energy < 34
        let chance = mind.profile.rhythm*(mind.mood+mind.energy)/150
        reaction = nil
        actionTime = 0
        sinceListen += 1; sinceRest += 1; sinceDance += 1
        if !tired && !danced && sinceRest < 4 && sinceListen < 4 &&
            (first || sinceDance >= 3 || Double.random(in:0..<1) < chance) {
            sinceDance = 0
            mode = .dance
            remaining = Double(Int.random(in:2...5))*2
            mind.boredom = max(0,mind.boredom-20)
        } else if !listened && sinceRest < 4 && (sinceListen >= 4 || mode == .sit || (!tired && Bool.random())) {
            sinceListen = 0
            mode = .idle
            reaction = .listen
            remaining = Reaction.listen.duration
        } else {
            mode = .sit
            sinceRest = 0
            remaining = Double.random(in:4...10)+(tired ? 5 : 0)
        }
    }

    mutating func selectCharacter(femme enabled: Bool, changed:Bool = false) {
        guard changed || enabled != femme else { return }
        cancelChase()
        release()
        resetPlan()
        femme = enabled
        outing = Excursion()
        intro = false
        mode = .idle
        remaining = 1.2
    }
    var chairTransition: (BodyAction,Int)? {
        guard mode == .sit, reaction == nil, !following else { return nil }
        if !outing.active && actionTime < 0.64 {
            return (.sitDown,Int(actionTime/0.64*Double(animationFrameCount)))
        }
        let left = outing.step == .ground ? outing.secondsLeft : remaining
        if left >= 0 && left < 0.56 && !settling && !(released && mind.grabs >= 3) {
            return (.rise,min(animationFrameCount-1,Int((1-left/0.56)*Double(animationFrameCount))))
        }
        return nil
    }
    var preferredRate: Int {
        if chairTransition != nil { return 60 }
        if outing.active { return outing.rate }
        if reaction != nil { return 60 }
        switch mode {
        case .grabbed: return 120
        case .sleep: return 12
        case .idle, .sit: return following ? 60 : 20
        default: return 60
        }
    }
    var x = 0.0, y = 0.0
    var direction = 1.0, phase = 0.0, time = 0.0
    var remaining = 1.2
    var actionTime = 0.0
    var speed = 125.0
    var destination: CGPoint?
    var following = false
    var previousCursor: CGPoint?

    var widthRatio = 1.0
    private var handX: Double { 0.5 + (femme ? 0.20 : 0.23)*widthRatio }
    private var handY: Double { femme ? 0.525 : 0.36 }
    private var expectedCursor: CGPoint?
    private var startPoint = CGPoint.zero
    private var pickup = CGPoint.zero
    private var escape = CGPoint.zero
    var chasing: Bool { expectedCursor != nil }
    var cursorTarget: CGPoint? { mode == .carry ? expectedCursor : nil }

    mutating func cancelChase() {
        guard expectedCursor != nil else { return }
        expectedCursor = nil
        mode = .idle
        remaining = 2
        actionTime = 0
        previousCursor = nil
    }

    mutating func perform(_ id: UInt32, cursor: CGPoint, bounds: CGRect, size: Double) {
        guard mode != .grabbed else { return }
        cancelChase()
        resetPlan()
        manual = true
        intro = false
        switch id {
        case 4: mode = .dance; remaining = 4
        case 5: mode = .drink; remaining = drinkDuration
        case 6:
            mode = .run
            guard bounds.contains(cursor) else { mode = .sit; remaining = 2; return }
            startPoint = CGPoint(x:x,y:y)
            direction = cursor.x < bounds.midX ? 1 : -1
            let hand = direction > 0 ? handX : 1-handX
            pickup = CGPoint(x:min(bounds.maxX-size,max(bounds.minX,cursor.x-size*hand)),
                             y:min(bounds.maxY-size,max(bounds.minY,cursor.y-size*handY)))
            escape = CGPoint(x:direction > 0 ? bounds.maxX-size : bounds.minX,
                             y:cursor.y < bounds.midY ? bounds.minY+bounds.height*0.60-size/2 :
                                                       bounds.minY+bounds.height*0.40-size/2)
            expectedCursor = cursor
        case 7: mode = .sleep; remaining = 10
        case 8: mode = .sit; remaining = 6
        case 9: mode = .run; following = true; destination = cursor; remaining = 8
        default: mode = .angry; remaining = 3
        }
    }

    private var anchor = CGPoint.zero
    private(set) var tilt = 0.0

    mutating func grab(at point: CGPoint) {
        cancelChase()
        resetPlan()
        mind.contact()
        dragVelocity = .zero; travel = 0; swing = 0
        anchor = point
        intro = false
        previousCursor = nil
        mode = .grabbed
    }

    mutating func release(allowThrow:Bool = false) {
        guard mode == .grabbed else { return }
        tilt = 0
        justDropped = true
        released = true
        if allowThrow && travel > 0.22 && hypot(dragVelocity.x,dragVelocity.y) > 660 {
            outing.launch(dragVelocity)
            mode = .idle
            released = false
            justDropped = false
            actionTime = 0
            return
        }
        longHold = actionTime > 2
        let tap = actionTime < 0.32 && travel < 0.18
        mode = tap ? .idle : .sit
        remaining = tap ? 0.22 : longHold ? Double.random(in:2.8...4.2) : Double.random(in:1.3...2.1)
        actionTime = 0
    }

    private var intro = false

    mutating func introduceWinter() {
        cancelChase()
        resetPlan()
        manual = true
        intro = true
        mode = .dance
        remaining = 4
    }

    mutating func rest() {
        resetPlan()
        if mind.tired {
            settling = true
            mode = .sit
            remaining = 3
            return
        }
        if hasExtras, let extra = mind.extra(roll:Double.random(in:0..<1),choice:Double.random(in:0..<1)) {
            mode = extra
            remaining = 3
            return
        }
        if mind.boredom >= 55 {
            mind.boredom = 5
            mode = mind.mood > 72 && mind.energy > 50 ? .dance : .drink
            remaining = mode == .dance ? 4 : drinkDuration
        } else if mind.energy < 65 && mind.boredom > 28 && Bool.random() {
            mode = .drink
            remaining = drinkDuration
        } else {
            mode = Double.random(in:0..<1) < (120-mind.energy)/100 ? .sit : .idle
            remaining = (Double.random(in:2.2...4.5)+(100-mind.energy)*0.045)/mind.profile.activity
        }
    }

    mutating func advance(_ dt: Double, bounds: CGRect, size: Double, cursor: CGPoint) {
        let left = bounds.minX, right = max(left,bounds.maxX-size)
        let bottom = bounds.minY, top = max(bottom,bounds.maxY-size)
        if !outing.active {
            x = min(right,max(left,x))
            y = min(top,max(bottom,y))
        }
        time += dt
        actionTime += dt
        let dxMouse = cursor.x-x-size/2, dyMouse = cursor.y-y-size/2
        let distanceNow = hypot(dxMouse,dyMouse)
        let moved = previousCursor.map { hypot(cursor.x-$0.x,cursor.y-$0.y) > 2 } ?? false
        mind.update(dt,mode:mode,moved:moved,near:distanceNow < 1.6*size && mode != .grabbed)
        if let expected = expectedCursor {
            guard actionTime < 2.4, hypot(cursor.x-expected.x,cursor.y-expected.y) <= 2 else {
                cancelChase()
                return
            }
            let carrying = actionTime >= 0.9
            let a = carrying ? pickup : startPoint
            let b = carrying ? escape : pickup
            if abs(b.x-a.x) > 1 { direction = b.x > a.x ? 1 : -1 }
            let u = carrying ? (actionTime-0.9)/1.5 : actionTime/0.9
            let k = u*u*(3-2*u)
            x = min(right,max(left,a.x+(b.x-a.x)*k))
            y = min(top,max(bottom,a.y+(b.y-a.y)*k+(carrying ? size*0.25*sin(2 * .pi*u) : 0)))
            phase += dt*22
            if carrying {
                mode = .carry
                expectedCursor = CGPoint(x:x+size*(direction > 0 ? handX : 1-handX),
                                         y:y+size*(handY+0.035*abs(sin(phase))))
            }
            return
        }
        if mode == .grabbed {
            let nextX = min(right,max(left,cursor.x-anchor.x))
            let nextY = min(top,max(bottom,cursor.y-anchor.y))
            if dt > 0 {
                // Desktop coordinates increase downwards. Filter the vector, not its magnitude.
                let dx = nextX-x, dy = y-nextY
                let distance = hypot(dx,dy)
                travel += distance/size
                let k = min(1/dt,2100/max(0.001,distance))
                let weight = 1-exp(-dt*23)
                dragVelocity.x += (dx*k-dragVelocity.x)*weight
                dragVelocity.y += (dy*k-dragVelocity.y)*weight
                let target = max(-0.23,min(0.23,-dragVelocity.x/2800))
                let n = max(1,Int(ceil(dt*120)))
                for _ in 0..<n {
                    let h = dt/Double(n)
                    swing += ((target-tilt)*420-26*swing)*h
                    tilt = max(-0.23,min(0.23,tilt+swing*h))
                }
            }
            x = nextX
            y = nextY
            return
        }
        if let cue {
            if cue == .music {
                remaining -= dt
                if mode == .sit { mind.energy = min(100,mind.energy+dt*1.4) }
                if remaining <= 0 { musicStep() }
            } else if cue == .writing {
                if quietLeft == nil { quietLeft = cursor.x >= bounds.midX }
                let dx = (quietLeft == true ? left : right)-x, dy = bottom-y
                let distance = hypot(dx,dy)
                if distance > 1 {
                    mode = .run
                    direction = dx < 0 ? -1 : 1
                    let step = stride(dt,distance:distance,limit:speed)
                    phase += step/size*12
                    x += dx/distance*step
                    y += dy/distance*step
                } else if mode != .sit { mode = .sit; actionTime = 0 }
            } else if reaction == .joy && actionTime >= Reaction.joy.duration {
                reaction = nil
                actionTime = 0
                mode = .dance
            }
            return
        }
        if desktop != nil || outing.active {
            let world = desktop ?? Desktop(areas:[Desktop.flip(bounds)],windows:[])
            var point = CGPoint(x:x,y:-y-size)
            let available = !manual && !released && !settling && reaction == nil && !following &&
                !mind.tired && (mode == .run || mode == .idle || mode == .sit)
            let wasActive = outing.active
            let result = outing.update(dt,world:world,area:Desktop.flip(bounds),size:size,
                position:&point,direction:&direction,canStart:available,dropped:justDropped,speed:speed,femme:femme,widthRatio:widthRatio,keepVisible:alwaysOnTop)
            justDropped = false
            if let result {
                if !wasActive {
                    released = false
                    destination = nil
                    following = false
                    reaction = nil
                    manual = false
                    mind.boredom = max(0,mind.boredom-20)
                }
                mode = result
                dangling = outing.step == .perch
                if dangling { time = Double(outing.frame)*2 * .pi/(3*Double(animationFrameCount)) }
                if mode == .run {
                    let distance = hypot(point.x-x,point.y+y+size)
                    phase += min(distance/size*12,dt*21)
                }
                x = point.x
                y = -point.y-size
                previousCursor = cursor
                remaining = 1
                return
            }
        }
        remaining -= dt
        let previous = previousCursor
        previousCursor = cursor
        if reaction == nil || reaction == .inspect, !manual && !released && !settling && mind.scareDelay <= 0 && dt > 0,
           mode == .idle || mode == .run || mode == .sit,
           let previous, bounds.contains(cursor), distanceNow < size*1.15,
           hypot(previous.x-x-size/2,previous.y-y-size/2)-distanceNow > max(7,dt*850) {
            direction = dxMouse > 0 ? -1 : 1
            if x+direction*size*0.5 < left || x+direction*size*0.5 > right { direction *= -1 }
            mind.scareDelay = 8
            mind.socialDelay = 12
            mind.mood = max(0,mind.mood-7)
            react(.startle)
            return
        }
        if let kind = reaction {
            if kind == .startle {
                x = min(right,max(left,recoilStart+direction*size*0.85*reactionPose.x))
            }
            if remaining > 0 { return }
            resetPlan()
            if kind == .joy { mode = .dance; remaining = 4 }
            else { mode = .idle; remaining = 1.5 }
            return
        }
        if remaining <= 0 {
            if intro {
                intro = false
                mode = .drink
                remaining = 8
                actionTime = 0
                return
            }
            manual = false
            if released {
                released = false
                if mind.grabs >= 3 {
                    direction = dxMouse >= 0 ? -1 : 1
                    react(.sulk)
                    return
                }
                if longHold && !mind.tired {
                    direction = dxMouse >= 0 ? 1 : -1
                    react(.inspect)
                    return
                }
                if mind.grabs == 1 && mind.mood > 65 && !mind.tired {
                    react(.joy)
                    return
                }
            }
            if mode == .sleep { react(.stretch); return }
            if settling {
                resetPlan()
                mode = .sleep
                remaining = mind.night ? 16 : 12
                return
            }
            if destination != nil || mind.tired { rest(); return }
            following = bounds.contains(cursor) && mind.interested
            if following {
                mind.approach()
                destination = cursor
                remaining = max(8,distanceNow/(speed*mind.slow)+2)
            } else {
                let route = mind.explore(in:bounds,from:CGPoint(x:x,y:y),cursor:cursor,size:size,desktop:desktop)
                destination = route.0
                edgeTrip = route.1
                remaining = hypot(right-left,top-bottom)/(speed*mind.slow)+2
            }
        }
        guard var goal = destination else { return }
        if following {
            if !bounds.contains(cursor) { rest(); return }
            goal = CGPoint(x:cursor.x-size/2,y:cursor.y-size/2)
        }
        let dx = min(right,max(left,goal.x))-x, dy = min(top,max(bottom,goal.y))-y
        let distance = hypot(dx,dy)
        let stop = following ? size*0.85 : 0
        if distance <= stop + (following && mode == .sit ? 20 : 0.001) {
            pace = 0
            if following {
                mode = .sit
                if !manual && mind.still > 1 {
                    direction = dxMouse >= 0 ? 1 : -1
                    react(.inspect)
                }
            } else if edgeTrip {
                direction = x < bounds.midX ? 1 : -1
                react(.peek)
            } else { rest() }
            return
        }
        mode = .run
        if abs(dx) > 2 { direction = dx > 0 ? 1 : -1 }
        let step = stride(dt,distance:distance-stop,limit:speed*(manual ? 1 : mind.slow)*(following ? 1.25 : 1))
        x = min(right,max(left,x+dx/distance*step))
        y = min(top,max(bottom,y+dy/distance*step))
        phase += step/size*12
    }
}
