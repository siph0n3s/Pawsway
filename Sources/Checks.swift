import AppKit

func runChecks() {
    for (old,height) in [84.0,120,168].enumerated() {
        precondition(PetLook(legacy:old).height == height)
    }
    let preset = PetLook([130,110,1,70])
    precondition(preset.height == 156 && preset.ratio == 1.1 && PetLook(preset.values) == preset)
    precondition(PetLook([900,50,9,-1]).values == [220,85,0,0])
    precondition(PetLook([1,2]) == PetLook())
    checkEvents()
    checkBodyActions()
    checkDesktop()
    checkPhysics()
    checkBehavior()
    var m = Motion()
    let bounds = CGRect(x:-800,y:40,width:800,height:600)
    m.x = -600
    m.y = 100
    let cursor = CGPoint(x:-250,y:400)
    func tick() { m.advance(1/60,bounds:bounds,size:120,cursor:cursor) }
    m.perform(9,cursor:cursor,bounds:bounds,size:120)
    m.remaining = 6
    for _ in 0..<200 { tick() }
    precondition(m.mode == .sit && abs(hypot(m.x+310,m.y-340)-102)<0.01)
    m.advance(1/60,bounds:bounds,size:120,cursor:CGPoint(x:-700,y:500))
    precondition(m.mode == .run && m.direction == -1)
    m.remaining = 0
    tick()
    precondition(!m.following && m.destination == nil)
    let pos = CGPoint(x:m.x,y:m.y)
    for _ in 0..<60 { tick() }
    precondition(pos == CGPoint(x:m.x,y:m.y))
    for _ in 0..<18000 {
        tick()
        precondition((-800 ... -120).contains(m.x) && (40 ... 520).contains(m.y))
    }
    m.introduceWinter()
    for _ in 0..<239 { tick() }
    precondition(m.mode == .dance)
    for _ in 0..<480 { tick() }
    precondition(m.mode == .drink)
    for _ in 0..<5 { tick() }
    precondition(m.destination != nil || m.mode != .drink)
    for state in [Motion.Mode.run,.dance,.drink,.sit,.sleep] {
        m.introduceWinter()
        m.mode = state
        m.grab(at:CGPoint(x:28,y:36))
        for _ in 0..<420 { tick() }
        precondition(m.mode == .grabbed && m.x == -278 && m.y == 364)
        precondition(m.destination == nil && !m.following)
        m.advance(1/60,bounds:bounds,size:120,cursor:CGPoint(x:-900,y:800))
        precondition(m.x == -800 && m.y == 520 && m.tilt > 0)
        m.release(allowThrow:true)
        precondition(m.x == -800 && m.y == 520 && m.tilt == 0)
        for _ in 0..<8 { tick() }
        precondition(m.outing.step == .fall || m.mode == .sit)
    }
    m.perform(6,cursor:cursor,bounds:bounds,size:120)
    for _ in 0..<56 { m.advance(1/60,bounds:bounds,size:120,cursor:m.cursorTarget ?? cursor) }
    precondition(m.mode == .carry && m.cursorTarget != nil)
    m.advance(1/60,bounds:bounds,size:120,cursor:.zero)
    precondition(!m.chasing)
    m.perform(6,cursor:cursor,bounds:bounds,size:120)
    for _ in 0..<150 { m.advance(1/60,bounds:bounds,size:120,cursor:m.cursorTarget ?? cursor) }
    precondition(!m.chasing && m.x < -750)
    for (i,state) in [Motion.Mode.dance,.drink,.run,.sleep,.sit,.run,.angry].enumerated() {
        m.perform(UInt32(i+4),cursor:cursor,bounds:bounds,size:120)
        precondition(m.mode == state && m.chasing == (i == 2))
    }
    // The grab must stay pinned to the same point at different display rates.
    for hz in [60, 90, 120, 144] {
        var drag = Motion()
        drag.grab(at:CGPoint(x:35,y:65))
        precondition(drag.preferredRate == 120)
        for frame in 1...hz {
            let t = Double(frame)/Double(hz)
            let mouse = CGPoint(x:-380+250*sin(t*4 * .pi),y:300+100*cos(t*2 * .pi))
            drag.advance(1/Double(hz),bounds:bounds,size:120,cursor:mouse)
            precondition(abs(drag.x+35-mouse.x)<0.001 && abs(drag.y+65-mouse.y)<0.001)
            precondition(abs(drag.tilt)<=0.231)
        }
        precondition(abs(drag.actionTime-1)<0.00001)
        drag.release()
        precondition(drag.preferredRate == 60 && drag.chairTransition?.0 == .sitDown)
        drag.mode = .sleep
        precondition(drag.preferredRate == 12)
    }
    let root = URL(fileURLWithPath:"Windows/Skins",isDirectory:true)
    let folders = SkinSheet.files(in:root)
    precondition(skinFolders == Palette.all.map { $0.name.replacingOccurrences(of:" ",with:"") })
    precondition(clipFiles.count == animationClips.count)
    for (i,name) in skinFolders.enumerated() {
        let folder = folders.first { $0.lastPathComponent == name }!
        autoreleasepool {
            let names = clipFiles + ["Dangle"] + BodyAction.allCases.map { $0.rawValue }
            for file in names {
                let url = folder.appendingPathComponent(file+".png")
                precondition(SkinSheet.read(url,columns:sheetColumns,count:animationFrameCount) != nil, url.path)
            }
            guard let sheet = SkinSheet(folder) else { preconditionFailure(name) }
            precondition(sheet.hasExtras && BodyAction.allCases.allSatisfy(sheet.supports))
            let canvas = CGContext(data:nil,width:120,height:120,bitsPerComponent:8,bytesPerRow:480,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            var actor = Motion()
            actor.selectCharacter(femme:Palette.all[i].isFemme)
            func checkFrame() {
                canvas.clear(CGRect(x:0,y:0,width:120,height:120))
                sheet.draw(actor,in:canvas)
                let pixels = canvas.data!.assumingMemoryBound(to:UInt8.self)
                precondition((0..<14400).contains { pixels[$0*4+3] > 80 },name)
            }
            for mode in animationClips {
                actor.mode = mode
                actor.actionTime = 1.5
                checkFrame()
            }
            actor.mode = .idle
            for kind in [Reaction.startle,.sulk,.listen,.joy,.stretch,.inspect] {
                actor.reaction = kind
                actor.actionTime = kind.duration/2
                precondition(actor.bodyPose().gesture != nil)
                checkFrame()
            }
        }
    }
    precondition(SkinSheet(URL(fileURLWithPath:"README.md")) == nil)
    var slot = 0
    for clip in SkinSheet.clips {
        let count = legacyCounts[clip]!
        for frame in 0..<count {
            var pose = sampleMotion(clip,frame:frame,count:count)
            // The last sitting tile is drawn at a special time, but plays in the last slot.
            if clip == .sit { pose.time = pose.phase/3 }
            precondition(SkinSheet.slot(pose) == slot)
            slot += 1
        }
    }
    precondition(slot == 540)
    precondition(animationFrameCount == 144)
    for clip in animationClips {
        for index in 0..<animationFrameCount {
            var sample = sampleMotion(clip,frame:index)
            sample.remaining = 4
            if clip == .sit { sample.actionTime += 1 }
            let pose = sample.bodyPose()
            precondition(abs(sample.phase-pose.phase)<0.00001)
        }
    }
    var character = Motion()
    character.selectCharacter(femme:true)
    character.perform(5,cursor:cursor,bounds:bounds,size:120)
    precondition(character.mode == .drink && character.remaining == Motion.shotDuration)
    var shy = Temperament(), bold = Temperament()
    shy.mood = 30
    precondition(shy.extra(roll:0,choice:0.3) == .extraB)
    precondition(bold.extra(roll:0,choice:0.3) == .extraA)
    precondition(bold.extra(roll:0,choice:0.3) == nil)
    character.selectCharacter(femme:false)
    precondition(character.mode == .idle)
    character.hasExtras = false
    for _ in 0..<100 {
        character.rest()
        precondition(character.mode != .extraA && character.mode != .extraB)
    }
    func height(_ index:Int) -> Int {
        let context = CGContext(data:nil,width:120,height:120,bitsPerComponent:8,bytesPerRow:480,
                                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        drawCharacter(Motion(),Palette.all[index],in:context)
        let pixels = context.data!.assumingMemoryBound(to:UInt8.self)
        let rows = (0..<120).filter { y in
            (0..<120).contains { x in pixels[(y*120+x)*4+3] > 80 }
        }
        return rows.isEmpty ? 0 : rows.last! - rows.first! + 1
    }
    let catHeight = height(0), femmeHeight = height(4)
    print("Idle heights: cat \(catHeight), Femme Soule \(femmeHeight)")
    precondition(femmeHeight > 90 && abs(femmeHeight-catHeight) <= 6)
    let c = CGContext(data:nil,width:900,height:300,bitsPerComponent:8,bytesPerRow:0,
                      space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x:2.5,y:2.5)
    for (i,mode) in [Motion.Mode.idle,.run,.sleep].enumerated() {
        m.mode = mode
        m.time = 1
        m.phase = 1
        m.direction = 1
        drawKitten(m,Palette.all[i],in:c)
        c.translateBy(x:120,y:0)
    }
    let png = NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.png,properties:[:])!
    try! png.write(to:URL(fileURLWithPath:".build/preview.png"))
    print("Motion checks passed. Rendered .build/preview.png")
}

private func checkBehavior() {
    let area = CGRect(x:0,y:0,width:1000,height:700)
    let mouse = CGPoint(x:620,y:340)
    func advance(_ m:inout Motion,_ frames:Int,_ point:CGPoint) {
        for _ in 0..<frames { m.advance(1/60,bounds:area,size:120,cursor:point) }
    }
    var pet = Motion()
    pet.x = 300
    pet.y = 280
    advance(&pet,150,mouse)
    precondition(pet.reaction == .inspect && pet.direction > 0 && !pet.chasing)
    let clock = pet.mind
    precondition(clock.curiosity < 50 && clock.bond > 45)
    pet.perform(8,cursor:mouse,bounds:area,size:120)
    advance(&pet,1,CGPoint(x:pet.x+60,y:pet.y+60))
    precondition(pet.reaction == nil && pet.mode == .sit)

    var startled = Motion()
    startled.x = 300
    startled.y = 280
    advance(&startled,1,mouse)
    advance(&startled,1,CGPoint(x:405,y:340))
    precondition(startled.reaction == .startle && startled.direction < 0)
    advance(&startled,40,mouse)
    precondition(startled.x < 210 && startled.mind.scareDelay > 0)
    advance(&startled,1,CGPoint(x:295,y:340))
    precondition(startled.reaction == nil)

    var carried = Motion()
    carried.grab(at:.zero)
    for i in 1...12 {
        carried.advance(1/60,bounds:area,size:120,cursor:CGPoint(x:20*i,y:200))
    }
    let parked = CGPoint(x:240,y:200)
    advance(&carried,145,parked)
    carried.release()
    precondition(carried.mode == .sit && (2.8...4.2).contains(carried.remaining))
    advance(&carried,260,parked)
    precondition(carried.reaction == .inspect)

    var happy = Motion()
    happy.grab(at:.zero)
    happy.release()
    advance(&happy,20,mouse)
    precondition(happy.reaction == .joy && happy.reactionPose.y > 0)
    advance(&happy,45,mouse)
    precondition(happy.mode == .dance)
    for _ in 0..<2 { happy.grab(at:.zero); happy.release() }
    advance(&happy,20,mouse)
    precondition(happy.reaction == .sulk && happy.direction < 0)
    advance(&happy,750,mouse)
    precondition(happy.mind.grabs == 0 && happy.reaction != .sulk)

    var tired = Motion()
    tired.mind.energy = 20
    tired.remaining = 0
    advance(&tired,1,mouse)
    precondition(tired.mode == .sit && tired.mind.slow < 0.75)
    advance(&tired,186,mouse)
    precondition(tired.mode == .sleep && tired.preferredRate == 12)
    advance(&tired,720,mouse)
    precondition(tired.reaction == .stretch && tired.mind.energy > 55)
    var day = Temperament(), night = Temperament()
    night.night = true
    for _ in 0..<600 {
        day.update(0.1,mode:.run,moved:false,near:false)
        night.update(0.1,mode:.run,moved:false,near:false)
    }
    precondition(night.tired && !day.tired && night.energy < day.energy)
    var bored = Motion()
    bored.mind.boredom = 80
    bored.rest()
    precondition([Motion.Mode.dance,.extraA,.extraB].contains(bored.mode) && bored.mind.boredom < 80)
    var attached = Temperament()
    attached.bond = 95
    precondition(attached.interested && !Temperament().interested)
    var social = Temperament(), quiet = Temperament()
    social.profile = Profile.all[1]
    quiet.profile = Profile.all[2]
    precondition(social.interested && !quiet.interested)
    var explorer = Motion()
    var seen = Set<Int>()
    for _ in 0..<36000 {
        explorer.advance(0.05,bounds:area,size:120,cursor:mouse)
        if let r = explorer.reaction { seen.insert(r.rawValue) }
        let state = explorer.mind
        for value in [state.bond,state.energy,state.curiosity,state.mood,state.boredom] {
            precondition((0...100).contains(value))
        }
        precondition(!explorer.chasing && (0...880).contains(explorer.x) && (0...580).contains(explorer.y))
    }
    precondition(explorer.mind.visits >= 6 && seen.contains(Reaction.peek.rawValue) && seen.contains(Reaction.stretch.rawValue))
    let data = try! Data(contentsOf:URL(fileURLWithPath:"Windows/Reactions.bin"))
    var offset = 0
    for kind in Reaction.allCases {
        for i in 0..<animationFrameCount {
            let pose = kind.pose(i)
            for value in [kind.duration,pose.x,pose.y,pose.angle,pose.scale] {
                let bits = data.withUnsafeBytes { $0.load(fromByteOffset:offset,as:UInt32.self) }
                precondition(bits == Float(value).bitPattern.littleEndian)
                offset += 4
            }
        }
    }
    precondition(data.count == offset)
    print("Behavior checks passed, including 30 simulated minutes and all Windows reaction samples.")
}

private func checkDesktop() {
    let main = CGRect(x:0,y:0,width:1300,height:900)
    let other = CGRect(x:-1100,y:-120,width:1100,height:850)
    let a = CGRect(x:175,y:260,width:420,height:450)
    let b = CGRect(x:750,y:340,width:410,height:340)
    let front = CGRect(x:150,y:100,width:340,height:450)
    let screens = [main,other]
    let covered = Ledge.visible([(3,front),(1,a),(2,b)],areas:screens,size:120)
    precondition(covered.map { $0.id } == [2])
    var world = Desktop(areas:screens,windows:Ledge.visible([(1,a),(2,b)],areas:screens,size:120))
    var trip = Excursion(), p = CGPoint(x:50,y:740), facing = 1.0
    var pinned = false
    func tick(_ drop:Bool = false) {
        let current = other.contains(CGPoint(x:p.x+60,y:p.y+60)) ? other : main
        _ = trip.update(1/60,world:world,area:current,size:120,position:&p,direction:&facing,
                        canStart:true,dropped:drop,speed:140,keepVisible:pinned)
        precondition(p.x.isFinite && p.y.isFinite && (0..<animationFrameCount).contains(trip.frame))
    }
    trip.requested = true
    var seen = Set<Excursion.Step>()
    var hidden = false
    for _ in 0..<2000 {
        tick()
        if let step = trip.step { seen.insert(step) }
        hidden = hidden || (trip.mask != nil && p.y >= b.minY)
    }
    precondition(seen.isSuperset(of:[.approach,.climb,.walk,.perch,.runup,.jump,.hide,.fall,.ground]) && hidden)
    for switchMidHide in [false,true] {
        trip.cancel()
        p = CGPoint(x:245,y:a.minY-112)
        pinned = !switchMidHide
        tick(true)
        for _ in 0..<360 {
            tick()
            if pinned { precondition(trip.mask == nil && trip.step != .hide) }
            if trip.mask != nil { pinned = true }
        }
        precondition(pinned && trip.step == .ground)
    }
    pinned = false
    trip.cancel()
    p = CGPoint(x:245,y:a.minY-112)
    tick(true)
    precondition(trip.step == .perch)
    let before = p
    world.windows = Ledge.visible([(1,a.offsetBy(dx:45,dy:-30))],areas:screens,size:120)
    tick()
    precondition(abs(p.x-before.x-45)<0.001 && abs(p.y-before.y+30)<0.001)
    world.windows = []
    tick()
    precondition(trip.step == .fall)
    for _ in 0..<90 { tick() }
    precondition(trip.step == .ground && abs(p.y-780)<0.01)
    var clung = false, crossed = false
    for _ in 0..<8000 {
        tick()
        if trip.step == .cling { clung = true }
        if trip.step == .ground && other.contains(p) { crossed = true }
    }
    precondition(clung && crossed)
    var pet = Motion()
    pet.desktop = world
    pet.visitWindows()
    pet.advance(0.05,bounds:Desktop.flip(main),size:120,cursor:.zero)
    precondition(pet.outing.active)
    pet.grab(at:.zero)
    precondition(!pet.outing.active && pet.mode == .grabbed)
    for folder in skinFolders {
        autoreleasepool {
            let url = URL(fileURLWithPath:"Windows/Skins/"+folder+"/Dangle.png")
            precondition(SkinSheet.read(url,columns:sheetColumns,count:animationFrameCount) != nil)
        }
    }
    print("Desktop checks passed: two displays, occlusion, traversal, moving and minimized windows.")
}

private func checkBodyActions() {
    for action in BodyAction.allCases {
        for i in 0..<animationFrameCount {
            let pose = BodyGesture(action,i)
            for side in [-1.0,1.0] {
                let (elbow,hand) = pose.arm(side)
                let (knee,ankle,_) = pose.leg(side)
                for joint in [elbow,hand,knee,ankle] {
                    precondition(joint.x.isFinite && joint.y.isFinite)
                }
            }
        }
    }
    let impact = BodyGesture(.fall,animationFrameCount-1)
    let landing = BodyGesture(.land,0)
    for s in [-1.0,1.0] {
        precondition(impact.arm(s) == landing.arm(s))
        precondition(impact.leg(s) == landing.leg(s))
    }
    for palette in Palette.all { checkPlayback(palette) }
}

private func checkPlayback(_ palette:Palette) {
    let area = CGRect(x:0,y:20,width:960,height:520)
    let work = Desktop.flip(area)
    let surfaces = Ledge.visible([(1,CGRect(x:258,y:-310,width:268,height:244)),
                                  (2,CGRect(x:625,y:-358,width:265,height:236))],areas:[work],size:150)
    var m = Motion()
    m.selectCharacter(femme:palette.isFemme)
    m.x = 36
    m.y = 20
    let cursor = CGPoint(x:235,y:110)
    m.perform(7,cursor:cursor,bounds:area,size:150)
    m.remaining = 0.65
    var seen = Set<BodyAction>()
    for i in 0..<1800 {
        if i == 402 {
            m.desktop = Desktop(areas:[work],windows:surfaces)
            m.visitWindows()
        }
        m.advance(1/60,bounds:area,size:150,cursor:cursor)
        if let (action,index) = m.performance {
            seen.insert(action)
            precondition((0..<animationFrameCount).contains(index))
            let sample = m.bodyPose()
            precondition(sample.gesture?.action == action && sample.direction == m.direction)
            precondition(m.preferredRate >= 60)
        }
    }
    m.perform(8,cursor:cursor,bounds:area,size:150)
    for _ in 0..<360 {
        m.advance(1/60,bounds:area,size:150,cursor:cursor)
        if let (action,_) = m.performance { seen.insert(action) }
        else if m.mode == .sit { precondition(m.preferredRate == 20) }
    }
    for r in [Reaction.startle,.sulk,.listen] {
        m.reaction = r
        m.actionTime = r.duration/2
        if let (action,index) = m.performance {
            precondition(index == animationFrameCount/2)
            seen.insert(action)
        }
    }
    precondition(seen == Set(BodyAction.allCases), "Missing actions \(Set(BodyAction.allCases).subtracting(seen))")
    print("\(palette.name) playback checks passed for all \(BodyAction.allCases.count) actions.")
}

private func checkEvents() {
    let hours = SleepHours(start:1380,end:360)
    precondition(hours.contains(1380) && hours.contains(359) && !hours.contains(360) && !hours.contains(1379))
    precondition(SleepHours(start:600,end:660).contains(630) && SleepHours.parse("24:00") == nil)
    var policy = EventPolicy()
    var input = ActivitySample()
    input.music = true
    precondition(policy.choose(input,now:0) == .music)
    input.typing = true
    for i in 1...9 { precondition(policy.choose(input,now:Double(i)) == .music) }
    precondition(policy.choose(input,now:10) == .writing)
    input.typing = false
    for i in 11...13 { precondition(policy.choose(input,now:Double(i)) == .writing) }
    input.download = true
    precondition(policy.choose(input,now:14) == .download)
    input.download = false
    precondition(policy.choose(input,now:15) == .music)
    input.music = false
    precondition(policy.choose(input,now:16) == nil)
    input.idle = 300
    precondition(policy.choose(input,now:316) == .away)
    input.idle = 0
    precondition(policy.choose(input,now:317) == .welcome)
    precondition(policy.choose(input,now:322) == nil)
    input.plugged = false
    input.charge = 20
    precondition(policy.choose(input,now:323) == .tired)
    precondition(policy.choose(input,now:330) == nil)
    input.plugged = true
    precondition(policy.choose(input,now:331) == .charging)
    input.late = true
    precondition(policy.choose(input,now:336) == .bedtime)
    input.birthday = true
    precondition(policy.choose(input,now:337) == .birthday)
    input.birthday = false
    precondition(policy.choose(input,now:345) == .birthday)
    precondition(policy.choose(input,now:346) == .bedtime)
    var pet = Motion()
    pet.selectCharacter(femme:true)
    let area = CGRect(x:0,y:0,width:1000,height:600)
    let cursor = CGPoint(x:50,y:300)
    pet.respond(.writing)
    for _ in 0..<600 { pet.advance(1/60,bounds:area,size:120,cursor:cursor) }
    precondition(pet.x>878 && pet.mode == .sit && pet.preferredRate == 20)
    pet.respond(.away)
    precondition(pet.mode == .sleep && pet.preferredRate == 12)
    pet.respond(.welcome)
    precondition(pet.reaction == .joy)
    for _ in 0..<60 { pet.advance(1/60,bounds:area,size:120,cursor:cursor) }
    precondition(pet.mode == .dance && pet.reaction == nil)
    pet.respond(.music)
    var danced = false, listened = false, rested = false
    for _ in 0..<1200 {
        pet.advance(0.05,bounds:area,size:120,cursor:cursor)
        pet.respond(.music)
        danced = danced || pet.mode == .dance
        rested = rested || pet.mode == .sit
        listened = listened || pet.reaction == .listen
    }
    precondition(danced && rested && listened)
    pet.respond(nil)
    precondition(pet.mode == .idle)
    pet.perform(7,cursor:cursor,bounds:area,size:120)
    pet.respond(.music)
    precondition(pet.cue == nil && pet.mode == .sleep)
    pet.grab(at:.zero)
    pet.respond(.bedtime)
    precondition(pet.mode == .grabbed)
    print("System reaction checks passed.")
}

private func checkPhysics() {
    let area = CGRect(x:0,y:0,width:1800,height:1000)
    let free = Desktop(areas:[area],windows:[])
    for hz in [30,60,120,144] {
        let dt = 1/Double(hz)
        var pet = Motion()
        pet.x = 200; pet.y = 400
        pet.grab(at:.zero)
        for f in 1...hz/3 {
            pet.advance(dt,bounds:area,size:120,cursor:CGPoint(x:200+900*Double(f)*dt,y:400))
        }
        var stopped = pet
        let hold = CGPoint(x:pet.x,y:pet.y)
        for _ in 0..<hz/4 { stopped.advance(dt,bounds:area,size:120,cursor:hold) }
        stopped.release(allowThrow:true)
        precondition(!stopped.outing.active && stopped.mode == .sit)
        pet.release(allowThrow:true)
        precondition(pet.outing.step == .fall && pet.outing.userTrip)
        for _ in 0..<hz { pet.advance(dt,bounds:area,size:120,cursor:hold) }
        precondition(pet.outing.step == .ground && pet.y == 0 && abs(pet.x-hold.x-694)<12)
        pet.grab(at:.zero)
        precondition(!pet.outing.active)
    }
    var runner = Motion()
    runner.perform(9,cursor:CGPoint(x:700,y:60),bounds:area,size:120)
    var speeds = [Double]()
    for _ in 0..<360 {
        let prev = runner.x
        runner.advance(1/60,bounds:area,size:120,cursor:CGPoint(x:700,y:60))
        if runner.x > prev { speeds.append((runner.x-prev)*60) }
    }
    precondition(speeds.count > 30 && speeds[0]<speeds[20] && speeds.last!<speeds[20]*0.5)
    var direction = 1.0
    func land(_ height:Double) -> Double {
        var trip = Excursion(), p = CGPoint(x:200,y:880-height)
        trip.launch(CGPoint(x:350,y:0))
        for _ in 0..<120 where trip.step == .fall {
            _ = trip.update(1/60,world:free,area:area,size:120,position:&p,direction:&direction,canStart:false,dropped:false,speed:140)
        }
        let x = p.x
        for _ in 0..<25 {
            _ = trip.update(1/60,world:free,area:area,size:120,position:&p,direction:&direction,canStart:false,dropped:false,speed:140)
        }
        precondition(trip.step == .ground && p.x > x+25)
        return trip.impact
    }
    precondition(land(700) > land(45)*2)
    for size in [72.0,120,264] {
        for ratio in [0.85,1.0,1.2] {
            let box = CGRect(x:600,y:500,width:700,height:350)
            var world = Desktop(areas:[area],windows:Ledge.visible([(1,box)],areas:[area],size:size))
            var trip = Excursion()
            var p = CGPoint(x:600-size*0.65,y:20)
            func tick(_ drop:Bool = false) {
                _ = trip.update(1/60,world:world,area:area,size:size,position:&p,direction:&direction,canStart:false,
                                dropped:drop,speed:140,femme:true,widthRatio:ratio)
            }
            trip.launch(.zero)
            for _ in 0..<100 where trip.step == .fall { tick() }
            precondition(trip.step == .climb && abs(p.x+size*(0.5+0.225*ratio)-600)<0.001)
            for _ in 0..<100 where trip.step == .climb { tick() }
            precondition(trip.step == .walk && abs(p.y+size*0.95-500)<0.001)
            tick()
            world.windows[0] = Ledge.visible([(1,box.offsetBy(dx:size*0.52,dy:0))],areas:[area],size:size)[0]
            tick()
            precondition(abs(trip.lean)>0.1)
            world.windows[0] = Ledge.visible([(1,box.offsetBy(dx:-size,dy:0))],areas:[area],size:size)[0]
            tick()
            precondition(trip.step == .fall)
        }
    }
    print("Physics checks passed at four frame rates, three sizes and three widths.")
}
