import Foundation

// The kitten and Frost share timing with Femme, but have much shorter limbs.
// Coordinates here are relative to the center of the 120-point drawing.
struct SmallPetPose {
    var head = 0.0, lift = 0.0, tail = 0.0, leaf = 0.0
    var sit = 0.0, sleep = 0.0, tuck = 0.0, step = 0.0
    var left = CGPoint(x:-21,y:32), right = CGPoint(x:21,y:32)
    var closed = false, wink = false, surprised = false, airborne = false

    init?(_ m:Motion,_ palette:Palette) {
        if let g = m.gesture {
            let t = g.u, r = g.reach
            head = -g.nod
            lift = -0.22*(g.bend-35*g.sit-66*g.sleepy)
            sit = g.sit
            sleep = g.sleepy
            tail = g.trail*42
            leaf = g.lean*1.5
            tuck = g.tuck
            closed = g.closed
            wink = g.wink
            switch g.action {
            case .wave:
                right = CGPoint(x:21+r*(19+6*sin(6 * .pi*t)),y:32+33*r)
            case .climb:
                airborne = true
                step = r*sin(4 * .pi*t)
                // The leading paw meets the scaled vertical edge.
                right = CGPoint(x:21+(palette.name == "Frost" ? 28 : 31)*r,y:32+39*r+11*step)
                left = CGPoint(x:-21+38*r,y:32+13*r-10*step)
                tuck = r*0.42
            case .jump,.fall,.land,.startle:
                airborne = g.action != .land
                surprised = g.action == .startle && r > 0.35
                let y = g.action == .startle ? 34.0 : 21.0
                left = CGPoint(x:-21-21*r,y:32+y*r-6*sit)
                right = CGPoint(x:21+21*r,y:left.y)
            case .stretch:
                left = CGPoint(x:-21-20*r,y:32+43*r)
                right = CGPoint(x:21+20*r,y:left.y)
            case .sulk:
                left = CGPoint(x:-21+29*r,y:32+3*r)
                right = CGPoint(x:21-29*r,y:32-5*r)
            case .listen:
                let beat = sin(6 * .pi*t)
                left = CGPoint(x:-21-17*r,y:32+30*r)
                right = CGPoint(x:21+10*r,y:32+8*r*beat)
                leaf += 0.32*beat*r
                tail += 13*beat*r
            case .sitDown,.rise:
                left.y -= 6*sit
                right.y -= 6*sit
            }
        } else if m.mode == .extraA || m.mode == .extraB {
            let t = min(1,m.actionTime/3)
            let weight = pow(sin(.pi*t),2)
            let pulse = sin(6 * .pi*t)
            let first = m.mode == .extraA
            switch palette.name {
            case "Mint": // Sniff the air or investigate the sprout.
                head = weight*(first ? 0.18+0.09*pulse : -0.24)
                leaf = weight*(first ? 0.18 : 0.56)*pulse
                lift = weight*(first ? 2+2*pulse : -3)
                right = CGPoint(x:21+weight*(first ? 6 : 19),y:32+weight*(first ? 9 : 38+7*pulse))
                tail = 13*weight*pulse
            case "Peach": // Nuzzle a paw or knead alternately.
                closed = weight > 0.46
                head = weight*(first ? 0.19+0.08*pulse : 0.06*pulse)
                left = CGPoint(x:-21-6*weight,y:32+weight*(first ? 24+4*pulse : 8*pulse-4))
                right = CGPoint(x:21+6*weight,y:32+weight*(first ? 22 : -8*pulse-4))
                tail = 9*weight
            case "Lilac": // Drowsy nod or a slow tail curl.
                closed = weight > 0.55
                head = weight*(first ? -0.2 : 0.15)
                lift = -weight*(first ? 6 : 2)
                leaf = -0.38*weight
                tail = weight*(first ? -12 : 17*cos(4 * .pi*t))
                left = CGPoint(x:-21-weight*6,y:32+weight*(first ? 18 : 6))
            default: // Frost warms her mittens or conducts with both arms.
                let reach = weight*(first ? -19 : 18)
                left = CGPoint(x:-21-reach,y:32+weight*(first ? 11+3*pulse : 18+16*pulse))
                right = CGPoint(x:21+reach,y:32+weight*(first ? 8-3*pulse : 18-16*pulse))
                head = weight*0.13*pulse
                tail = weight*18*pulse
                closed = first && weight > 0.45
            }
        } else { return nil }
    }

    func hand(_ side:Double) -> CGPoint { side < 0 ? left : right }
    func foot(_ side:Double) -> CGPoint {
        CGPoint(x:side*13+step*8,y:16+tuck*10+max(0,side*step*10))
    }
}
