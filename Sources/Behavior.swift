import Foundation

struct Profile {
    let name: String
    let social, activity, rhythm: Double
    init(_ name:String,_ social:Double,_ activity:Double,_ rhythm:Double) {
        self.name = name; self.social = social; self.activity = activity; self.rhythm = rhythm
    }
    static let all = [
        Profile("Следопыт",0,1,0.52), Profile("Ласковый",12,0.87,0.44),
        Profile("Мечтатель",-6,0.73,0.32), Profile("Непоседа",4,1.22,0.74),
        Profile("Артистка",7,1.04,0.87)
    ]
    static func custom(_ name:String) -> Profile {
        all[name.utf8.reduce(0) { ($0*31+Int($1)) % all.count }]
    }
}

// Short-term feelings reset on skin changes. Only the long-term bond is saved.
struct Temperament {
    var profile = Profile.all[0]
    private var recent = [CGPoint]()
    private var lastExtra: Motion.Mode?
    private var extraDelay = 0.0
    private var lastEdge = -5
    var energy = 75.0, mood = 85.0, curiosity = 62.0, boredom = 25.0, bond = 45.0
    var still = 0.0, socialDelay = 0.0, scareDelay = 0.0, grabWindow = 0.0
    var grabs = 0, visits = 0
    var night = false
    var slow: Double { 0.48 + 0.52 * min(1,energy/55) }
    var tired: Bool { energy < (night ? 42 : 24) }
    var interested: Bool { socialDelay <= 0 && curiosity + bond*0.5 + profile.social >= (still >= 1 ? 70 : 88) }

    mutating func update(_ dt:Double, mode:Motion.Mode, moved:Bool, near:Bool) {
        still = moved ? 0 : still+dt
        extraDelay -= dt
        socialDelay -= dt
        scareDelay -= dt
        grabWindow -= dt
        let sleeping = mode == .sleep
        let active = mode == .run || mode == .dance || mode == .grabbed || mode == .carry
        let drain = (active ? 0.43 : 0.09) * (night ? 1.8 : 1)
        energy = min(100,max(0,energy + dt*(sleeping ? 3.4 : -drain)))
        mood += ((night ? 68 : 82)-mood)*dt/55
        curiosity = min(100,curiosity+dt*profile.activity*(moved ? 2.6 : 0.8))
        boredom = min(100,max(0,boredom + dt*(sleeping ? -3 : active ? 0.55 : 1.6*profile.activity)))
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
        socialDelay = 38-0.31*bond-profile.social*0.4
        boredom = max(0,boredom-12)
    }

    mutating func extra(roll:Double, choice:Double) -> Motion.Mode? {
        guard extraDelay <= 0, energy > 32,
              roll < 0.18+boredom/190+curiosity/420 else { return nil }
        let playful = (mood-60)/85 + bond/300 + (still > 3 ? 0.15 : 0)
        let bias = lastExtra == .extraA ? -0.26 : lastExtra == .extraB ? 0.26 : 0
        let result: Motion.Mode = choice < min(0.94,max(0.06,playful+bias)) ? .extraA : .extraB
        lastExtra = result
        extraDelay = Double.random(in:9...24)
        boredom = max(0,boredom-25)
        return result
    }

    // Score fresh destinations only when starting a walk. Keep no cursor history.
    mutating func explore(in area:CGRect, from start:CGPoint, cursor:CGPoint, size:Double,
                          desktop:Desktop?) -> (CGPoint,Bool) {
        let w = max(0,area.width-size), h = max(0,area.height-size)
        let length = max(1,hypot(w,h))
        let desired = (0.18+energy*0.004)*profile.activity
        let edge = visits-lastEdge >= 3 && (visits-lastEdge >= 9 || Double.random(in:0..<1) < curiosity/280)
        var best = start, high = -Double.infinity
        for _ in 0..<20 {
            let u = edge ? (Bool.random() ? 0.0 : 1.0) : Double.random(in:0.04...0.96)
            let p = CGPoint(x:area.minX+w*u,y:area.minY+h*Double.random(in:0...1))
            let center = CGPoint(x:p.x+size/2,y:p.y+size/2)
            let d = hypot(p.x-start.x,p.y-start.y)/length
            let fresh = recent.map { hypot(p.x-$0.x,p.y-$0.y)/length }.min() ?? 1
            let mouse = hypot(cursor.x-center.x,cursor.y-center.y)
            var score = 3*min(0.4,fresh)-2*abs(d-desired)+Double.random(in:0...0.24)
            if mouse < size*1.35 { score -= 2 }
            if d < 0.13 { score -= 1 }
            if let desktop {
                let tile = Desktop.flip(CGRect(origin:p,size:CGSize(width:size,height:size)))
                let mid = CGPoint(x:(start.x+center.x)/2,y:-(start.y+center.y)/2)
                if desktop.windows.contains(where:{ $0.frame.intersects(tile) }) { score -= 1.3 }
                if desktop.windows.contains(where:{ $0.frame.contains(mid) }) { score -= 0.45 }
            }
            if score > high { high = score; best = p }
        }
        if edge { lastEdge = visits }
        visits += 1
        recent.append(start)
        if recent.count > 8 { recent.removeFirst() }
        return (best,edge)
    }

}

enum Reaction: Int, CaseIterable {
    case inspect, startle, joy, sulk, peek, stretch, glide, leap, cover, drop, listen
    var duration: Double { [2.4,0.55,0.72,3.6,3.2,1.9,1,1.3,2.8,1,3][rawValue] }

    // Normalized translation, tilt in radians and vertical scale. A shared
    // track works with every character, including user-supplied artwork.
    func pose(_ frame:Int) -> (x:Double,y:Double,angle:Double,scale:Double) {
        let t = Double(frame)/Double(animationFrameCount-1)
        let wave = sin(.pi*t), ease = wave*wave
        switch self {
        case .listen: return (0,0,0.09*wave*sin(6 * .pi*t),1-0.035*ease*(1-cos(6 * .pi*t)))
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
