import AppKit

struct PetLook: Equatable {
    var scale: Int
    var width: Int
    var effect: Int
    var intensity: Int
    var values: [Int] { [scale,width,effect,intensity] }
    var height: Double { Double(scale)*1.2 }
    var ratio: Double { Double(width)/100 }

    init(_ saved: [Int]? = nil, legacy: Int = 1) {
        let fallback = [legacy == 0 ? 70 : legacy == 2 ? 140 : 100,100,0,70]
        let v = saved?.count == 4 ? saved! : fallback
        scale = min(220,max(60,v[0]))
        width = min(120,max(85,v[1]))
        effect = (0...2).contains(v[2]) ? v[2] : 0
        intensity = min(100,max(0,v[3]))
    }
}

extension Companion {
    private var lookKey: String {
        "look." + (pet.sheet.map { "custom."+$0.url.lastPathComponent } ?? "builtin."+pet.palette.name)
    }

    func loadLook() {
        if editor?.key != lookKey { editor?.close(); editor = nil }
        applyLook(PetLook(defaults.array(forKey:lookKey) as? [Int],legacy:defaults.object(forKey:"size") as? Int ?? 1))
    }

    private func applyLook(_ look: PetLook) {
        pet.look = look
        pet.needsDisplay = true
        let dimensions = NSSize(width:look.height*look.ratio,height:look.height)
        guard panel.contentView?.frame.size != dimensions else { return }
        pet.motion.cancelChase()
        pet.motion.release()
        pet.motion.outing.cancel()
        pet.motion.dangling = false
        pet.motion.desktop = nil
        nextWindowRead = 0
        pet.motion.x += (size-look.height)/2
        size = look.height
        pet.motion.widthRatio = look.ratio
        panel.setContentSize(dimensions)
        panel.setFrameOrigin(NSPoint(x:pet.motion.x+(size-dimensions.width)/2,y:pet.motion.y))
    }

    @objc func editLook() {
        if editor == nil {
            let key = lookKey
            editor = LookPanel(key:key,name:pet.sheet?.url.lastPathComponent ?? pet.palette.name,
                               femme:pet.palette.isFemme,look:pet.look) { [weak self] look in
                guard let self, self.lookKey == key else { return }
                self.applyLook(look)
                self.defaults.set(look.values,forKey:key)
            }
        }
        NSApp.activate(ignoringOtherApps:true)
        editor?.makeKeyAndOrderFront(nil)
    }
}

final class LookPanel: NSPanel {
    let key: String
    private let change: (PetLook) -> Void
    private let effects = NSSegmentedControl(labels:["Нет","Тень","Свечение"],trackingMode:.selectOne,target:nil,action:nil)
    private var sliders = [NSSlider]()
    private var steps = [NSStepper]()
    private var labels = [NSTextField]()

    init(key:String,name:String,femme:Bool,look:PetLook,change:@escaping (PetLook)->Void) {
        self.key = key
        self.change = change
        super.init(contentRect:NSRect(x:0,y:0,width:436,height:248),styleMask:[.titled,.closable],backing:.buffered,defer:false)
        title = "Внешний вид · "+name
        isReleasedWhenClosed = false
        level = .floating
        hidesOnDeactivate = false
        let view = contentView!
        for (i,text) in ["Размер","Ширина","Эффект","Сила эффекта"].enumerated() {
            let y = CGFloat(201-i*42)
            let label = NSTextField(labelWithString:text)
            label.frame = NSRect(x:20,y:y,width:108,height:20)
            view.addSubview(label)
            if i == 2 {
                effects.frame = NSRect(x:132,y:y-3,width:282,height:26)
                effects.target = self
                effects.action = #selector(update(_:))
                view.addSubview(effects)
                continue
            }
            let index = sliders.count
            let slider = NSSlider(value:100,minValue:[60,85,0][index],maxValue:[220,120,100][index],target:self,action:#selector(update(_:)))
            slider.frame = NSRect(x:130,y:y-1,width:194,height:24)
            slider.isContinuous = true
            slider.tag = index
            slider.setAccessibilityLabel(text)
            sliders.append(slider)
            view.addSubview(slider)
            let step = NSStepper(frame:NSRect(x:396,y:y-3,width:19,height:27))
            step.minValue = slider.minValue
            step.maxValue = slider.maxValue
            step.valueWraps = false
            step.target = self
            step.tag = index
            step.action = #selector(update(_:))
            step.setAccessibilityLabel(text)
            steps.append(step)
            view.addSubview(step)
            let value = NSTextField(labelWithString:"")
            value.alignment = .right
            value.font = .monospacedDigitSystemFont(ofSize:13,weight:.medium)
            value.frame = NSRect(x:329,y:y,width:59,height:20)
            labels.append(value)
            view.addSubview(value)
        }
        for (i,text) in ["Сбросить","Для Фамм","Готово"].enumerated() {
            if i == 1 && !femme { continue }
            let button = NSButton(title:text,target:self,action:#selector(command(_:)))
            button.tag = i
            button.frame = NSRect(x:[14,131,310][i],y:13,width:112,height:32)
            if i == 2 { button.keyEquivalent = "\r" }
            view.addSubview(button)
        }
        displayLook(look)
        center()
    }

    private func displayLook(_ look:PetLook) {
        effects.selectedSegment = look.effect
        for (i,n) in [look.scale,look.width,look.intensity].enumerated() {
            sliders[i].integerValue = n
            steps[i].integerValue = n
            labels[i].stringValue = "\(n)%"
            steps[i].isEnabled = i != 2 || look.effect != 0
            sliders[i].isEnabled = steps[i].isEnabled
        }
    }

    @objc private func update(_ sender:NSControl) {
        if sender !== effects { sliders[sender.tag].doubleValue = sender.doubleValue.rounded() }
        let look = PetLook([sliders[0].integerValue,sliders[1].integerValue,effects.selectedSegment,sliders[2].integerValue])
        displayLook(look)
        change(look)
    }

    @objc private func command(_ button:NSButton) {
        if button.tag == 2 { close(); return }
        let look = button.tag == 0 ? PetLook() : PetLook([130,110,1,70])
        displayLook(look)
        change(look)
    }
}
