import Foundation

// Short-term feelings reset on launch. Only the long-term bond is saved.
struct Temperament {
    var energy = 75.0, mood = 85.0, curiosity = 62.0, boredom = 25.0, bond = 45.0
    var still = 0.0, socialDelay = 0.0, scareDelay = 0.0, grabWindow = 0.0
    var grabs = 0, visits = 0
    var night = false
    var slow: Double { 0.48 + 0.52 * min(1,energy/55) }
    var tired: Bool { energy < (night ? 42 : 24) }
    var interested: Bool { socialDelay <= 0 && curiosity + bond*0.5 >= (still >= 1 ? 70 : 88) }

    mutating func update(_ dt:Double, mode:Motion.Mode, moved:Bool, near:Bool) {
        still = moved ? 0 : still+dt
        socialDelay -= dt
        scareDelay -= dt
        grabWindow -= dt
        let sleeping = mode == .sleep
        let active = mode == .run || mode == .dance || mode == .grabbed || mode == .carry
        let drain = (active ? 0.43 : 0.09) * (night ? 1.8 : 1)
        energy = min(100,max(0,energy + dt*(sleeping ? 3.4 : -drain)))
        mood += ((night ? 68 : 82)-mood)*dt/55
        curiosity = min(100,curiosity+dt*(moved ? 2.6 : 0.8))
        boredom = min(100,max(0,boredom + dt*(sleeping ? -3 : active ? 0.55 : 1.6)))
        if near && !sleeping && grabs < 3 { bond = min(100,bond+dt*0.014) }
        if grabWindow <= 0 { grabs = 0 }
    }

    mutating func contact() {
        grabs += 1
        grabWindow = 12
        scareDelay = 5
        boredom = 0
        if grabs == 1 {
            mood = min(100,mood+9)
            bond = min(100,bond+0.6)
        } else {
            mood = max(0,mood-14)
            socialDelay = 15
        }
    }

    mutating func approach() {
        curiosity = max(0,curiosity-30)
        socialDelay = 38-0.31*bond
        boredom = max(0,boredom-12)
    }

    // Traverse six regions in a non-adjacent order. Every third trip ends at an edge.
    mutating func explore() -> (Double,Double,Bool) {
        let i = visits % 6
        visits += 1
        let x = [0.18,0.56,1.0,0.82,0.44,0.0][i]
        let y = (i%2 == 0 ? 0.28 : 0.72) + 0.16*sin(Double(visits)*2.4)
        return (x,y,i%3 == 2)
    }
}

enum Reaction: Int, CaseIterable {
    case inspect, startle, joy, sulk, peek, stretch, glide, leap, cover, drop
    var duration: Double { [2.4,0.55,0.72,3.6,3.2,1.9,1,1.3,2.8,1][rawValue] }

    // Normalized translation, tilt in radians and vertical scale. A shared
    // track works with every character, including user-supplied artwork.
    func pose(_ frame:Int) -> (x:Double,y:Double,angle:Double,scale:Double) {
        let t = Double(frame)/Double(animationFrameCount-1)
        let wave = sin(.pi*t), ease = wave*wave
        switch self {
        case .glide: return (t*t*(3-2*t),1.48*min(1,5*min(t,1-t)),0,1)
        case .leap: return (t,0.85*4*t*(1-t),0.26*sin(2 * .pi*t),1)
        case .cover: return (0,0.14*(1-t)+1.02*min(1,1.6*ease),0,1)
        case .drop: return (0,t*t,-0.21*wave,1)
        case .inspect: return (0,0,(-0.13+0.09*sin(4 * .pi*t))*ease,1-0.035*ease)
        case .startle: return (t*t*(3-2*t),0.23*4*t*(1-t),0.18*wave,1-0.07*sin(2 * .pi*t))
        case .joy: return (0,0.29*4*t*(1-t),0.1*sin(2 * .pi*t),1-0.06*sin(2 * .pi*t))
        case .sulk: return (0,0,0.1*ease,1-0.09*ease)
        case .peek:
            let hide = min(1,4*min(t,1-t))
            return (-hide*hide*(3-2*hide)*(0.51+0.14*cos(4 * .pi*t)),0,-0.18*ease,1)
        case .stretch: return (0,0,-0.12*sin(2 * .pi*t)*wave,1+0.095*ease-0.11*sin(2 * .pi*t)*wave)
        }
    }
}

extension Motion {
    var reactionPose: (x:Double,y:Double,angle:Double,scale:Double) {
        guard let reaction else { return (0,0,0,1) }
        return reaction.pose(min(animationFrameCount-1,Int(actionTime/reaction.duration*Double(animationFrameCount))))
    }
}
