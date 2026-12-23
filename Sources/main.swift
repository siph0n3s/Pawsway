import AppKit

final class PetView: NSView {
    var motion = Motion()
    var look = PetLook()
    var palette = Palette.all[0]
    var sheet: SkinSheet?
    private func render(_ c: CGContext) {
        let pose = motion.reactionPose
        c.saveGState()
        defer { c.restoreGState() }
        if let mask = motion.outing.mask {
            let s = bounds.height/120
            c.addRect(CGRect(x:0,y:0,width:120,height:120))
            c.addRect(CGRect(x:(mask.minX-motion.x+(bounds.width-bounds.height)/2)/(s*look.ratio),y:(-mask.maxY-motion.y)/s,
                             width:mask.width/(s*look.ratio),height:mask.height/s))
            c.clip(using:.evenOdd)
        }
        let articulated = motion.performance.map { sheet?.supports($0.0) ?? true } ?? false
        if motion.outing.rotation != 0 && (!articulated || motion.outing.step == .ground) {
            c.translateBy(x:60,y:60)
            c.rotate(by:motion.outing.rotation)
            c.translateBy(x:-60,y:-60)
        }
        if motion.outing.lean != 0 {
            c.translateBy(x:60,y:10)
            c.rotate(by:motion.outing.lean)
            c.translateBy(x:-60,y:-10)
        }
        let shift = motion.reaction == .peek ? pose.x*120*motion.direction : 0
        c.translateBy(x:60+shift,y:10)
        if !articulated {
            c.rotate(by:pose.angle*motion.direction)
            c.scaleBy(x:1/sqrt(pose.scale),y:pose.scale)
        }
        c.translateBy(x:-60,y:-10)
        if let sheet { sheet.draw(motion,in:c) }
        else { drawCharacter(motion.bodyPose(),palette,in:c) }
        switch motion.cue {
        case .bedtime:
            if motion.direction < 0 { c.translateBy(x:120,y:0); c.scaleBy(x:-1,y:1) }
            (palette.isFemme ? EventArt.smallCap : .cap).draw(in:c)
        case .birthday: EventArt.greeting.draw(in:c)
        case .tired: EventArt.battery.draw(in:c)
        default: break
        }
    }
    var onGrab: (() -> Void)?
    private let sample = CGContext(data:nil,width:1,height:1,bitsPerComponent:8,
        bytesPerRow:4,space:CGColorSpaceCreateDeviceRGB(),
        bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        var point = event.locationInWindow
        point.x -= (bounds.width-bounds.height)/2
        motion.grab(at:point)
        onGrab?()
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard motion.mode == .grabbed, let screen = NSScreen.screens.first(where:{ $0.frame.contains(NSEvent.mouseLocation) }) ?? window?.screen else { return }
        motion.advance(0,bounds:screen.visibleFrame,size:bounds.height,cursor:NSEvent.mouseLocation)
        motion.release(allowThrow:true)
    }

    // Sample one pixel so empty corners of the overlay remain click-through.
    func containsCharacter(_ point: CGPoint) -> Bool {
        guard bounds.contains(point), let c = sample else { return false }
        c.saveGState()
        defer { c.restoreGState() }
        c.clear(CGRect(x:0,y:0,width:1,height:1))
        c.translateBy(x:0.5-point.x,y:0.5-point.y)
        c.scaleBy(x:bounds.width/120,y:bounds.height/120)
        render(c)
        return (c.data?.load(fromByteOffset:3,as:UInt8.self) ?? 0) > 55
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.clear(bounds)
        c.saveGState()
        let effect = look.effect != 0 && look.intensity > 0
        if effect {
            let white = look.effect == 2
            c.setShadow(offset:CGSize(width:0,height:white ? 0 : -2),blur:white ? 4 : 5,
                        color:CGColor(gray:white ? 1 : 0,alpha:Double(look.intensity)/100))
            c.beginTransparencyLayer(auxiliaryInfo:nil)
        }
        defer {
            if effect { c.endTransparencyLayer() }
            c.restoreGState()
        }
        c.scaleBy(x:bounds.width/120,y:bounds.height/120)
        render(c)
    }

}

final class Companion: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let pet = PetView()
    let panel = NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    let defaults = UserDefaults.standard
    var status: NSStatusItem!
    var size = 120.0
    var editor: LookPanel?
    var last = ProcessInfo.processInfo.systemUptime
    private var timer: Timer?
    private var screenClock: AnyObject?
    private var frameRate = 0
    let keys = HotKeys()
    let events = SystemEvents()
    var eventTimer: Timer?
    private var autoHidden = false
    private var menuOpen = false
    var alwaysOnTop: Bool { pet.motion.alwaysOnTop }

    private func updateLevel() {
        // Keep the system pointer and Pawsway's own controls accessible.
        let high = alwaysOnTop && !menuOpen && editor?.isKeyWindow != true && NSApp.modalWindow == nil
        let level = high ? NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.cursorWindow))-1) : .floating
        if panel.level != level { panel.level = level }
    }

    func menuWillOpen(_ menu:NSMenu) { menuOpen = true; updateLevel() }
    func menuDidClose(_ menu:NSMenu) { menuOpen = false; updateLevel() }

    @objc func togglePriority(_ sender:NSMenuItem) {
        pet.motion.alwaysOnTop.toggle()
        defaults.set(alwaysOnTop,forKey:"alwaysOnTop")
        sender.state = alwaysOnTop ? .on : .off
        sender.menu?.item(withTitle:"Реакции")?.submenu = eventsMenu()
        updateLevel()
        if eventTimer != nil { _ = updateVisibility() }
    }
    var nextWindowRead = 0.0
    private var useWindows: Bool { !defaults.bool(forKey:"ignoreWindows") }
    private var nextClockCheck = 0.0
    private var stateMenu = NSMenu()

    private var bondKey: String?
    private func saveBond() {
        if let bondKey { defaults.set(pet.motion.mind.bond,forKey:bondKey) }
    }

    private func loadPersonality() {
        let name = pet.sheet?.url.lastPathComponent
        let key = "bond."+(name.map { "custom."+$0 } ?? "builtin."+pet.palette.name)
        pet.motion.hasExtras = pet.sheet?.hasExtras ?? true
        guard key != bondKey else { return }
        saveBond()
        let legacy = bondKey == nil ? defaults.object(forKey:"bond") as? Double : nil
        bondKey = key
        pet.motion.selectCharacter(femme:pet.palette.isFemme,changed:true)
        var state = Temperament()
        state.profile = name.map(Profile.custom) ?? Profile.all[Palette.all.firstIndex { $0.name == pet.palette.name } ?? 0]
        state.bond = min(100,max(0,defaults.object(forKey:key) as? Double ?? legacy ?? 45))
        pet.motion.mind = state
        if legacy != nil { saveBond(); defaults.removeObject(forKey:"bond") }
    }

    func applicationWillTerminate(_ notification:Notification) {
        saveBond()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        pet.motion.alwaysOnTop = defaults.bool(forKey:"alwaysOnTop")
        updateLevel()
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.contentView = pet
        pet.onGrab = { [weak self] in
            guard let self else { return }
            self.nextWindowRead = 0
            self.last = ProcessInfo.processInfo.systemUptime
            self.schedule(120)
        }
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName:"pawprint.fill",accessibilityDescription:"Pawsway")
        status.button?.toolTip = "Pawsway"
        if let name = defaults.string(forKey:"sheet"),
           let url = SkinSheet.files().first(where:{ $0.lastPathComponent == name }) {
            pet.sheet = SkinSheet(url)
        }
        configure()
        guard let screen = NSScreen.main?.visibleFrame else { return }
        pet.motion.x = screen.midX-size/2
        pet.motion.y = screen.minY
        keys.action = { [weak self] id in
            switch id {
            case 1: self?.start()
            case 2: self?.stop()
            case 3: self?.pet.motion.cancelChase(); self?.status.menu?.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil)
            case 11...13:
                guard let self else { return }
                let files = SkinSheet.files()
                let builtins = Palette.all.count
                let count = builtins + files.count
                let current = files.firstIndex { $0 == self.pet.sheet?.url }.map { builtins + $0 }
                    ?? Palette.all.firstIndex { $0.name == self.pet.palette.name } ?? 0
                if id == 13 {
                    self.applyOption("color",Palette.all.firstIndex { $0.isFemme } ?? 0)
                } else {
                    for step in 1...count {
                        let i = (current + (id == 11 ? -step : step) + count) % count
                        if i < builtins { self.applyOption("color",i); break }
                        if let sheet = SkinSheet(files[i-builtins]) { self.choose(sheet); break }
                    }
                }
                self.start()
            default:
                guard let self, let screen = self.panel.screen ?? NSScreen.main else { return }
                self.start()
                self.pet.motion.perform(id,cursor:NSEvent.mouseLocation,bounds:screen.visibleFrame,size:self.size)
            }
        }
        start()
        if !keys.register() {
            let alert = NSAlert()
            alert.messageText = "Не все сочетания Pawsway доступны. Используйте меню с лапкой."
            alert.runModal()
        }
    }

    @objc func stop() {
        eventTimer?.invalidate()
        eventTimer = nil
        events.reset()
        autoHidden = false
        pet.motion.respond(nil)
        hidePanel()
    }

    private func hidePanel() {
        pet.motion.cancelChase()
        pet.motion.release()
        schedule(0)
        panel.orderOut(nil)
    }

    @objc func start() {
        if eventTimer == nil {
            events.start()
            let t = Timer(timeInterval:1,repeats:true) { [weak self] _ in self?.pollEvents() }
            t.tolerance = 0.15
            eventTimer = t
            RunLoop.main.add(t,forMode:.common)
        }
        guard frameRate == 0, !autoHidden else { return }
        showPanel()
    }

    private func updateVisibility() -> Bool {
        guard eventTimer != nil else { return false }
        if !alwaysOnTop && pet.motion.mode != .grabbed && events.shouldHide() {
            if !autoHidden { autoHidden = true; hidePanel() }
            return false
        }
        updateLevel()
        if autoHidden { autoHidden = false; showPanel() }
        return true
    }

    func pollEvents() {
        guard updateVisibility() else { return }
        pet.motion.respond(events.sample())
        pet.motion.mind.night = events.sleepTime
        if pet.motion.cue == .birthday {
            let year = Calendar.current.component(.year,from:Date())
            if defaults.integer(forKey:"greeted") != year { defaults.set(year,forKey:"greeted") }
        }
    }

    private func showPanel() {
        last = ProcessInfo.processInfo.systemUptime
        pet.motion.previousCursor = nil
        nextClockCheck = 0
        nextWindowRead = 0
        updateLevel()
        panel.orderFrontRegardless()
        tick()
    }

    // Resting poses use a low-frequency timer. Only active movement needs vsync.
    private func schedule(_ rate: Int) {
        guard rate != frameRate else { return }
        frameRate = rate
        timer?.invalidate()
        timer = nil
        if #available(macOS 14.0, *) {
            (screenClock as? CADisplayLink)?.invalidate()
            screenClock = nil
            if rate >= 60 {
                let link = panel.displayLink(target:self,selector:#selector(displayFrame))
                let maximum = Float(min(rate,max(1,panel.screen?.maximumFramesPerSecond ?? 60)))
                link.preferredFrameRateRange = CAFrameRateRange(minimum:min(60,maximum),maximum:maximum,preferred:maximum)
                link.add(to:.main,forMode:.common)
                screenClock = link
                return
            }
        }
        guard rate > 0 else { return }
        let hz = min(rate,panel.screen?.maximumFramesPerSecond ?? 60)
        let loop = Timer(timeInterval:1/Double(max(1,hz)),repeats:true) { [weak self] _ in self?.tick() }
        timer = loop
        RunLoop.main.add(loop,forMode:.common)
    }

    @available(macOS 14.0, *)
    @objc private func displayFrame(_ link: CADisplayLink) {
        if screenClock === link { tick() }
    }

    func configure() {
        let menu = NSMenu()
        func item(_ title: String, _ action: Selector?, in parent: NSMenu) -> NSMenuItem {
            let entry = parent.addItem(withTitle:title,action:action,keyEquivalent:"")
            entry.target = self
            return entry
        }
        func choice(_ key: String, _ title: String, _ labels: [String], _ initial: Int) -> Int {
            let value = defaults.object(forKey:key) as? Int ?? initial
            let selected = labels.indices.contains(value) ? value : initial
            let sub = NSMenu()
            item(title,nil,in:menu).submenu = sub
            for (index,label) in labels.enumerated() {
                let option = item(label,#selector(selectOption(_:)),in:sub)
                option.representedObject = key
                option.tag = index
                option.state = index == selected ? .on : .off
            }
            return selected
        }
        menu.delegate = self
        let color = defaults.integer(forKey:"color")
        pet.palette = Palette.all[pet.sheet == nil && Palette.all.indices.contains(color) ? color : 0]
        menu.addItem(.separator())
        _ = item("Открыть папку Skins…",#selector(openSkins),in:menu)
        menu.addItem(.separator())
        item("Всегда поверх окон",#selector(togglePriority(_:)),in:menu).state = alwaysOnTop ? .on : .off
        item("Играть с окнами",#selector(toggleWindows),in:menu).state = useWindows ? .on : .off
        if useWindows { _ = item("Прогуляться по окнам сейчас",#selector(visit),in:menu) }
        item("Реакции",nil,in:menu).submenu = eventsMenu()
        stateMenu = NSMenu()
        item("Состояние",nil,in:menu).submenu = stateMenu
        loadPersonality()
        _ = item("Внешний вид…",#selector(editLook),in:menu)
        loadLook()
        pet.motion.speed = [70.0,140,240][choice("speed","Скорость",["Медленно","Обычно","Быстро"],1)]
        menu.addItem(.separator())
        _ = item("Запустить    ⌃⌥1",#selector(start),in:menu)
        _ = item("Выключить    ⌃⌥2",#selector(stop),in:menu)
        _ = item("Выйти из Pawsway",#selector(quit),in:menu)
        status.menu = menu

    }
    // Rebuild only the preview rows when the menu opens. Retain no inactive sheets.
    func menuNeedsUpdate(_ menu: NSMenu) {
        let mind = pet.motion.mind
        stateMenu.removeAllItems()
        stateMenu.addItem(withTitle:mind.profile.name,action:nil,keyEquivalent:"")
        for (label,value) in [("Энергия",mind.energy),("Настроение",mind.mood),("Любопытство",mind.curiosity),
                              ("Скука",mind.boredom),("Привязанность",mind.bond)] {
            stateMenu.addItem(withTitle:"\(label)    \(Int(value.rounded()))%",action:nil,keyEquivalent:"")
        }
        while let first = menu.items.first, !first.isSeparatorItem { menu.removeItem(at:0) }
        var row = 0
        func card(_ title:String, _ palette:Palette?, _ sheet:SkinSheet?, _ url:URL? = nil) {
            let entry = menu.insertItem(withTitle:title,action:#selector(selectSkin(_:)),keyEquivalent:"",at:row)
            entry.target = self
            entry.tag = row
            row += 1
            entry.representedObject = url
            guard palette != nil || sheet != nil else {
                entry.action = nil
                entry.title += "  ·  неверный PNG"
                return
            }
            let c = CGContext(data:nil,width:120,height:120,bitsPerComponent:8,bytesPerRow:0,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            if let palette { drawCharacter(Motion(),palette,in:c) }
            else { sheet?.draw(Motion(),in:c) }
            if let image = c.makeImage() { entry.image = NSImage(cgImage:image,size:NSSize(width:54,height:54)) }
            entry.state = pet.sheet?.url == url && (url != nil || palette?.name == pet.palette.name) ? .on : .off
        }
        for palette in Palette.all { card(palette.name,palette,nil) }
        for url in SkinSheet.files() {
            autoreleasepool { card(url.hasDirectoryPath ? url.lastPathComponent : url.deletingPathExtension().lastPathComponent,nil,SkinSheet(url),url) }
        }
    }

    @objc func openSkins() {
        do {
            try FileManager.default.createDirectory(at:SkinSheet.folder,withIntermediateDirectories:true)
            NSWorkspace.shared.open(SkinSheet.folder)
        } catch { NSAlert(error:error).runModal() }
    }

    private func choose(_ sheet: SkinSheet) {
        pet.motion.cancelChase()
        pet.motion.release()
        pet.sheet = sheet
        defaults.set(sheet.url.lastPathComponent,forKey:"sheet")
        configure()
        pet.needsDisplay = true
    }

    @objc func selectSkin(_ sender:NSMenuItem) {
        if let url = sender.representedObject as? URL {
            guard let sheet = SkinSheet(url) else { return }
            choose(sheet)
        } else { applyOption("color",sender.tag) }
        start()
    }

    @objc func selectOption(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        applyOption(key,sender.tag)
    }

    private func applyOption(_ key:String,_ index:Int) {
        pet.motion.cancelChase()
        pet.motion.release()
        if key == "color" {
            pet.sheet = nil
            defaults.removeObject(forKey:"sheet")
            pet.needsDisplay = true
        }
        defaults.set(index,forKey:key)
        configure()
        if key == "color" && index == 3 { pet.motion.introduceWinter() }
    }
    @objc func toggleWindows() {
        defaults.set(useWindows,forKey:"ignoreWindows")
        pet.motion.outing.cancel()
        pet.motion.dangling = false
        pet.motion.desktop = nil
        nextWindowRead = 0
        configure()
    }

    @objc func visit() {
        pet.motion.visitWindows()
        nextWindowRead = 0
        start()
    }

    @objc func quit() { NSApp.terminate(nil) }

    func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now-last
        let dt = min(elapsed,0.1)
        last = now
        let cursor = NSEvent.mouseLocation
        let center = CGPoint(x:pet.motion.x+size/2,y:pet.motion.y+size/2)
        let location = pet.motion.mode == .grabbed ? cursor : center
        guard let screen = NSScreen.screens.first(where:{ $0.frame.contains(location) }) ?? panel.screen ?? NSScreen.main else { return }
        if pet.motion.outing.tracking && nextWindowRead-now > 0.05 { nextWindowRead = now }
        if useWindows && pet.motion.cue == nil && now >= nextWindowRead {
            pet.motion.desktop = Desktop.read(size:size)
            let tracking = pet.motion.outing.tracking || pet.motion.mode == .grabbed
            nextWindowRead = now+(tracking ? 0.05 : 1.0)
        }
        if pet.motion.chasing && (NSEvent.pressedMouseButtons != 0 || CGEventSource.keyState(.combinedSessionState,key:53) || elapsed > 0.2) {
            pet.motion.cancelChase()
        }
        if now >= nextClockCheck {
            saveBond()
            nextClockCheck = now+60
        }
        if elapsed > 0.2 { pet.motion.previousCursor = nil }
        pet.motion.advance(dt,bounds:screen.visibleFrame,size:size,cursor:NSEvent.mouseLocation)
        if let target = pet.motion.cursorTarget, let main = NSScreen.screens.first {
            let point = CGPoint(x:target.x,y:main.frame.maxY-target.y)
            if CGWarpMouseCursorPosition(point) != .success { pet.motion.cancelChase() }
        }
        if pet.motion.mode == .grabbed && NSEvent.pressedMouseButtons & 1 == 0 {
            pet.motion.release(allowThrow:true)
        }
        let lifted = pet.motion.y+size*pet.motion.reactionPose.y
        let origin = CGPoint(x:pet.motion.x+(size-pet.bounds.width)/2,y:pet.motion.outing.active ? lifted : min(screen.visibleFrame.maxY-size,lifted))
        let scale = screen.backingScaleFactor
        let snapped = CGPoint(x:(origin.x*scale).rounded()/scale,y:(origin.y*scale).rounded()/scale)
        if snapped != panel.frame.origin { panel.setFrameOrigin(snapped) }
        let ignore = pet.motion.cue == .writing || pet.motion.mode != .grabbed && !pet.containsCharacter(panel.mouseLocationOutsideOfEventStream)
        if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
        pet.needsDisplay = true
        schedule(pet.motion.preferredRate)

    }
}

if CommandLine.arguments.contains("--export") {
    try exportFrames()
} else if CommandLine.arguments.contains("--test") {
    runChecks()
} else {
    guard !NSScreen.screens.isEmpty else {
        fputs("Pawsway requires a macOS desktop session with a display.\n", stderr)
        exit(1)
    }
    let app = NSApplication.shared
    let companion = Companion()
    app.delegate = companion
    withExtendedLifetime(companion) { app.run() }
}
