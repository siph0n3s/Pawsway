import AppKit

final class PetView: NSView {
    var motion = Motion()
    var palette = Palette.all[0]
    var onGrab: (() -> Void)?
    private let sample = CGContext(data:nil,width:1,height:1,bitsPerComponent:8,
        bytesPerRow:4,space:CGColorSpaceCreateDeviceRGB(),
        bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        motion.grab(at:event.locationInWindow)
        onGrab?()
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard motion.mode == .grabbed, let screen = window?.screen else { return }
        motion.advance(0,bounds:screen.visibleFrame,size:bounds.width,cursor:NSEvent.mouseLocation)
        motion.release()
    }

    // Sample one pixel so empty corners of the overlay remain click-through.
    func containsCharacter(_ point: CGPoint) -> Bool {
        guard bounds.contains(point), let c = sample else { return false }
        c.saveGState()
        defer { c.restoreGState() }
        c.clear(CGRect(x:0,y:0,width:1,height:1))
        c.translateBy(x:0.5-point.x,y:0.5-point.y)
        c.scaleBy(x:bounds.width/120,y:bounds.height/120)
        drawCharacter(motion,palette,in:c)
        return (c.data?.load(fromByteOffset:3,as:UInt8.self) ?? 0) > 55
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.clear(bounds)
        c.scaleBy(x:bounds.width/120,y:bounds.height/120)
        drawCharacter(motion,palette,in:c)
    }

}

final class Companion: NSObject, NSApplicationDelegate {
    let pet = PetView()
    let panel = NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    let defaults = UserDefaults.standard
    var status: NSStatusItem!
    var size = 120.0
    var last = ProcessInfo.processInfo.systemUptime
    private var timer: Timer?
    private var screenClock: AnyObject?
    private var frameRate = 0
    let keys = HotKeys()

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.contentView = pet
        pet.onGrab = { [weak self] in
            guard let self else { return }
            self.last = ProcessInfo.processInfo.systemUptime
            self.schedule(120)
        }
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName:"pawprint.fill",accessibilityDescription:"Mintu")
        status.button?.toolTip = "Mintu"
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
                let skins = Palette.all
                let current = skins.firstIndex { $0.name == self.pet.palette.name } ?? 0
                let index = id == 13 ? skins.firstIndex { $0.isFemme } ?? current :
                    (current + (id == 11 ? -1 : 1) + skins.count) % skins.count
                self.applyOption("color",index)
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
            alert.messageText = "Не все сочетания Mintu доступны. Используйте меню с лапкой."
            alert.runModal()
        }
    }

    @objc func stop() {
        pet.motion.cancelChase()
        pet.motion.release()
        schedule(0)
        panel.orderOut(nil)
    }

    @objc func start() {
        guard frameRate == 0 else { return }
        last = ProcessInfo.processInfo.systemUptime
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
        pet.palette = Palette.all[choice("color","Персонаж",Palette.all.map { $0.name },0)]
        pet.motion.selectCharacter(femme:pet.palette.isFemme)
        size = [84.0,120,168][choice("size","Размер",["Маленький","Средний","Большой"],1)]
        pet.motion.speed = [70.0,140,240][choice("speed","Скорость",["Медленно","Обычно","Быстро"],1)]
        panel.setContentSize(NSSize(width:size,height:size))
        menu.addItem(.separator())
        _ = item("Запустить    ⌃⌥1",#selector(start),in:menu)
        _ = item("Выключить    ⌃⌥2",#selector(stop),in:menu)
        _ = item("Выйти из Mintu",#selector(quit),in:menu)
        status.menu = menu

    }
    @objc func selectOption(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        applyOption(key,sender.tag)
    }

    private func applyOption(_ key:String,_ index:Int) {
        pet.motion.cancelChase()
        pet.motion.release()
        defaults.set(index,forKey:key)
        configure()
        if key == "color" && index == 3 { pet.motion.introduceWinter() }
    }
    @objc func quit() { NSApp.terminate(nil) }

    func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now-last
        let dt = min(elapsed,0.1)
        last = now
        guard let screen = panel.screen ?? NSScreen.main else { return }
        if pet.motion.chasing && (NSEvent.pressedMouseButtons != 0 || CGEventSource.keyState(.combinedSessionState,key:53) || elapsed > 0.2) {
            pet.motion.cancelChase()
        }
        pet.motion.advance(dt,bounds:screen.visibleFrame,size:size,cursor:NSEvent.mouseLocation)
        if let target = pet.motion.cursorTarget, let main = NSScreen.screens.first {
            let point = CGPoint(x:target.x,y:main.frame.maxY-target.y)
            if CGWarpMouseCursorPosition(point) != .success { pet.motion.cancelChase() }
        }
        if pet.motion.mode == .grabbed && NSEvent.pressedMouseButtons & 1 == 0 {
            pet.motion.release()
        }
        let origin = CGPoint(x:pet.motion.x,y:pet.motion.y)
        let scale = panel.backingScaleFactor
        let snapped = CGPoint(x:(origin.x*scale).rounded()/scale,y:(origin.y*scale).rounded()/scale)
        if snapped != panel.frame.origin { panel.setFrameOrigin(snapped) }
        let ignore = pet.motion.mode != .grabbed && !pet.containsCharacter(panel.mouseLocationOutsideOfEventStream)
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
        fputs("Mintu requires a macOS desktop session with a display.\n", stderr)
        exit(1)
    }
    let app = NSApplication.shared
    let companion = Companion()
    app.delegate = companion
    withExtendedLifetime(companion) { app.run() }
}
