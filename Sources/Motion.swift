import Foundation

struct Motion {
    enum Mode { case idle, run, sleep, sit, dance, drink, grabbed, carry, angry, extraA, extraB }
    var mode = Mode.idle
    private var femme = false
    static let shotDuration = 4.8
    private var drinkDuration: Double { femme ? Self.shotDuration : 8 }
    private var rests = 0
    private var nextExtra = Mode.extraA

    mutating func selectCharacter(femme enabled: Bool) {
        guard enabled != femme else { return }
        cancelChase()
        release()
        femme = enabled
        rests = 0
        nextExtra = Bool.random() ? .extraA : .extraB
        destination = nil
        following = false
        intro = false
        mode = .idle
        remaining = 1.2
        actionTime = 0
    }
    var preferredRate: Int {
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
    var recentMovement = 0.0

    private var handX: Double { femme ? 0.70 : 0.73 }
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
        intro = false
        destination = nil
        following = false
        actionTime = 0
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
        anchor = point
        destination = nil
        following = false
        intro = false
        previousCursor = nil
        recentMovement = 0
        actionTime = 0
        mode = .grabbed
    }

    mutating func release() {
        guard mode == .grabbed else { return }
        tilt = 0
        mode = .sit
        actionTime = 0
        remaining = 3
    }

    private var intro = false

    mutating func introduceWinter() {
        cancelChase()
        destination = nil
        following = false
        intro = true
        mode = .dance
        remaining = 4
        actionTime = 0
    }

    mutating func rest() {
        destination = nil
        following = false
        actionTime = 0
        if femme {
            if rests == 0 {
                mode = nextExtra
                nextExtra = nextExtra == .extraA ? .extraB : .extraA
                remaining = 3
                rests = Int.random(in:1...3)
                return
            }
            rests -= 1
        }
        switch Int.random(in: 0..<12) {
        case 8...9: mode = .dance; remaining = 4
        case 10...11: mode = .drink; remaining = drinkDuration
        case 0: mode = .sleep; remaining = .random(in: 8...15)
        case 1...6: mode = .sit; remaining = .random(in: 4...10)
        default: mode = .idle; remaining = .random(in: 2...5)
        }
    }

    mutating func advance(_ dt: Double, bounds: CGRect, size: Double, cursor: CGPoint) {
        let left = bounds.minX, right = max(left,bounds.maxX-size)
        let bottom = bounds.minY, top = max(bottom,bounds.maxY-size)
        x = min(right,max(left,x))
        y = min(top,max(bottom,y))
        time += dt
        actionTime += dt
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
            let target = max(-0.23,min(0.23,(x-nextX)/max(dt,0.001)/2400))
            tilt += (target-tilt)*(1-exp(-14*dt))
            x = nextX
            y = min(top,max(bottom,cursor.y-anchor.y))
            return
        }
        remaining -= dt
        recentMovement -= dt
        if let last = previousCursor, hypot(cursor.x-last.x,cursor.y-last.y) > 2 {
            recentMovement = 3
        }
        previousCursor = cursor
        if remaining <= 0 {
            if intro {
                intro = false
                mode = .drink
                remaining = 8
                actionTime = 0
                return
            }
            if destination != nil { rest(); return }
            following = recentMovement > 0 && bounds.contains(cursor) && Int.random(in:0..<3) == 0
            destination = CGPoint(x:Double.random(in:left...right),y:Double.random(in:bottom...top))
            remaining = following ? .random(in:4...8) : .random(in:6...12)
        }
        guard var goal = destination else { return }
        if following {
            if !bounds.contains(cursor) { rest(); return }
            goal = CGPoint(x:cursor.x-size/2,y:cursor.y-size/2)
        }
        let dx = min(right,max(left,goal.x))-x, dy = min(top,max(bottom,goal.y))-y
        let distance = hypot(dx,dy)
        let stop = following ? size*0.85 : 0
        if distance <= stop + (following && mode == .sit ? 20 : 0.5) {
            if following { mode = .sit } else { rest() }
            return
        }
        mode = .run
        if abs(dx) > 2 { direction = dx > 0 ? 1 : -1 }
        let step = min(distance-stop,speed*dt*(following ? 1.25 : 1))
        x += dx/distance*step
        y += dy/distance*step
        phase += step/size*12
    }
}
