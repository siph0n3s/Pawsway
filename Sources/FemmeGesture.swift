import Foundation

// Each performance is sampled once per action, independently of display rate.
enum FemmeAction: String, CaseIterable {
    case startle = "Startle", sulk = "Sulk", listen = "Listen"
    case climb = "Climb", jump = "Jump", fall = "Fall", land = "Land"
    case stretch = "Stretch", wave = "Wave", sitDown = "SitDown", rise = "Rise"
}

extension Motion {
    var performance: (FemmeAction,Int)? {
        switch outing.step {
        case .climb, .cling: return (.climb,outing.frame)
        case .jump: return (.jump,outing.frame)
        case .fall: return (.fall,outing.frame)
        case .ground where outing.landing: return (.land,outing.landingFrame)
        default: break
        }
        if let transition = chairTransition { return transition }
        guard let reaction else { return nil }
        let frame = min(animationFrameCount-1,Int(actionTime/reaction.duration*Double(animationFrameCount)))
        switch reaction {
        case .stretch: return (.stretch,frame)
        case .inspect: return (.wave,frame)
        case .joy: return (.jump,frame)
        case .startle: return (.startle,frame)
        case .sulk: return (.sulk,frame)
        case .listen: return (.listen,frame)
        default: return nil
        }
    }
}

// All joint coordinates are in the original drawing's coordinate system.
// The arms rotate around the elbows so raising a hand never shortens the sleeve.
struct FemmeGesture {
    let action: FemmeAction
    let u: Double
    var bend = 0.0, lean = 0.0, nod = 0.0, trail = 0.0
    var sit = 0.0, sleepy = 0.0, reach = 0.0, tuck = 0.0
    var closed = false, wink = false

    // Stand at both ends of the ledge sequence so the next action starts
    // with the feet on the sill. The desktop offset follows this same weight.
    static func perch(_ frame:Int) -> Double {
        let t = Double(frame)/Double(animationFrameCount-1)
        return ease(min(t,1-t),0,0.12)
    }

    private static func ease(_ t:Double, _ start:Double, _ end:Double) -> Double {
        let v = max(0,min(1,(t-start)/(end-start)))
        return v*v*(3-2*v)
    }

    init(_ action:FemmeAction, _ frame:Int) {
        self.action = action
        u = Double(frame)/Double(animationFrameCount-1)
        let t = u
        func ramp(_ a:Double,_ b:Double) -> Double { Self.ease(t,a,b) }
        let arc = sin(.pi*t)
        switch action {
        case .startle:
            reach = ramp(0,0.19)*(1-ramp(0.54,1))
            tuck = 0.72*ramp(0.1,0.42)*(1-ramp(0.47,0.83))
            bend = 13*ramp(0.53,0.76)*(1-ramp(0.76,1))
            lean = -0.16*reach+0.06*bend/13
            nod = -0.19*reach+0.15*bend/13
            trail = 0.38*sin(2 * .pi*t)*arc
            closed = t > 0.06 && t < 0.26
        case .sulk:
            reach = ramp(0,0.21)*(1-ramp(0.8,1))
            bend = 6*reach
            lean = -0.09*reach
            nod = reach*(-0.22+0.05*sin(4 * .pi*t))
            closed = t > 0.22 && t < 0.67
            trail = reach*(0.24*sin(6 * .pi*t)-0.17)
        case .listen:
            reach = ramp(0,0.22)*(1-ramp(0.74,1))
            let beat = 6 * Double.pi*t
            bend = reach*(3-3*cos(beat))
            nod = reach*(0.13+0.11*sin(beat-0.6))
            lean = 0.065*arc*sin(beat/2)
            trail = 0.22*arc*sin(beat/2-0.7)
            closed = t > 0.28 && t < 0.72
        case .sitDown:
            sit = ramp(0.07,0.9)
            lean = 0.12*arc
            bend = 35*sit+4*pow(sin(.pi*ramp(0.52,1)),2)
            nod = -0.18*sit+0.08*arc
            trail = -0.56*ramp(0.12,1)
        case .rise:
            sit = 1-ramp(0.14,0.88)
            lean = 0.19*pow(sin(.pi*ramp(0,0.86)),2)
            bend = 35*sit+3*sin(2 * .pi*t)*arc
            nod = -0.18*sit+0.12*arc
            trail = -0.56*(1-ramp(0.24,1))
        case .wave:
            reach = ramp(0,0.28)*(1-ramp(0.72,1))
            nod = 0.17*arc+0.05*reach*sin(4 * .pi*t)
            lean = -0.06*arc
            wink = t > 0.46 && t < 0.56
            trail = 0.16*arc*sin(2 * .pi*t-0.8)
        case .stretch:
            sleepy = 1-ramp(0,0.36)
            reach = ramp(0.12,0.5)*(1-ramp(0.63,1))
            bend = 66*sleepy-5*reach
            nod = 0.33*sleepy-0.19*reach
            lean = 0.08*arc*sin(2 * .pi*t)
            trail = -0.56*sleepy+0.18*reach
            closed = t < 0.69
        case .climb:
            reach = ramp(0,0.18)*(1-ramp(0.78,1))
            let pull = sin(4 * .pi*t)
            bend = reach*(5+4*pull)
            lean = reach*(0.16+0.06*pull)
            nod = -0.16*reach
            trail = -0.24*reach+0.12*arc*sin(4 * .pi*t-0.75)
        case .jump:
            tuck = pow(arc,1.6)
            reach = ramp(0,0.36)*(1-ramp(0.57,1))
            bend = 12*pow(sin(2 * .pi*t),8)-3*tuck
            lean = 0.14*sin(2 * .pi*t)
            nod = -0.14*sin(2 * .pi*t)
            trail = -0.31*arc*sin(2 * .pi*t-0.7)
        case .fall:
            reach = ramp(0,0.45)
            tuck = 0.65*ramp(0,0.65)
            nod = 0.15*reach
            trail = -0.32*reach
        case .land:
            reach = 1-ramp(0,0.37)
            tuck = 0.65*(1-ramp(0,0.2))
            sit = ramp(0.18,0.94)
            let impact = ramp(0,0.21)*(1-ramp(0.21,0.56))
            bend = 35*sit+26*impact
            nod = 0.15*reach+0.23*impact-0.18*sit
            lean = 0.13*impact
            trail = -0.32*reach-0.56*sit+0.22*impact
            closed = t > 0.12 && t < 0.32
        }
    }

    func leg(_ s:Double) -> (CGPoint,CGPoint,Double) {
        let step = action == .climb ? reach*(0.5+0.5*s*sin(4 * .pi*u-0.5)) : 0
        let fold = tuck*(s > 0 ? 1 : 0.56)
        let knee = CGPoint(x:83+s*10+21*step+15*fold+(11-s*2)*sit+(12-s)*sleepy,
                           y:201-19*step-11*fold-0.55*bend+(-4+2*s)*sit+(10+2*s)*sleepy)
        let ankle = CGPoint(x:83+s*11+22*step-19*fold+(13-s*19)*sit+(25-s*2)*sleepy,
                            y:273-bend-41*step-48*fold+(-9+s*5)*sit+sleepy*(1+s*2))
        return (knee,ankle,-s*0.08*(1-sit-sleepy)+0.32*step+0.42*fold-0.21*sit-0.34*sleepy)
    }

    func arm(_ s:Double) -> (CGPoint,CGPoint) {
        var elbow = CGPoint(x:83+s*26,y:106)
        var angle = Double.pi/4
        switch action {
        case .startle:
            elbow.x += s*15*reach
            elbow.y -= 20*reach
            angle -= 2.38*reach
        case .sulk:
            elbow.x += s*4*reach
            elbow.y += 4*reach
            angle += (s > 0 ? 2.33 : 2.67)*reach
        case .listen:
            if s < 0 {
                elbow.x -= 14*reach
                elbow.y -= 12*reach
                angle += 3.51*reach
            } else {
                elbow.x += 6*reach
                angle -= reach*(0.35+0.25*sin(6 * .pi*u))
            }
        case .wave:
            if s > 0 {
                elbow.x += 24*reach
                elbow.y -= 30*reach
                angle -= reach*(2.08+0.44*sin(6 * .pi*u))
            }
        case .stretch:
            elbow.x += s*9*reach
            elbow.y -= 65*reach
            angle -= 2.1*reach
        case .climb:
            let pull = 0.5+0.5*s*sin(4 * .pi*u)
            // Reach up the near side while the other elbow folds in.
            elbow.x += (s > 0 ? 15 : 8)*reach
            elbow.y -= (14+37*pull)*reach
            angle -= (s > 0 ? 0.96+0.97*pull : 0.42+0.46*pull)*reach
        case .sitDown, .rise: break
        case .jump, .fall, .land:
            elbow.x += s*22*reach
            elbow.y -= 32*reach
            angle -= reach*(action == .jump ? 1.03 : 1.34)
        }
        var hand = CGPoint(x:elbow.x+s*46.67*cos(angle),y:elbow.y+46.67*sin(angle))
        if action == .climb && s > 0 {
            hand.x += reach*(158-lean*(144-hand.y)-hand.x)
        }
        if sleepy > 0 || sit > 0 {
            let w = sleepy+sit
            let cheek = sit > 0 && s < 0
            let goal = cheek ? CGPoint(x:41,y:101) : CGPoint(x:83+s*25,y:107)
            let fingers = cheek ? CGPoint(x:60,y:54) : CGPoint(x:87+s*9,y:137)
            elbow.x += w*(goal.x-elbow.x)
            elbow.y += w*(goal.y-elbow.y)
            if cheek {
                // Keep the wrist outside the sleeve while bringing it to the cheek.
                let turn = Double.pi-angle
                let theta = turn+(2 * .pi+atan2(-47.0,19.0)-turn)*w
                let length = 46.67+4.03*w
                hand = CGPoint(x:elbow.x+length*cos(theta),y:elbow.y+length*sin(theta))
            } else {
                hand.x += w*(fingers.x-hand.x)
                hand.y += w*(fingers.y-hand.y)
            }
        }
        return (elbow,hand)
    }
}
