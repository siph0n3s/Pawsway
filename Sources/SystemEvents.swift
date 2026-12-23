import AppKit
import CoreAudio
import IOKit.ps

enum SystemCue { case writing, away, welcome, music, tired, download, charging, bedtime, birthday }

struct ActivitySample {
    var idle = 0.0
    var typing = false, music = false, download = false, late = false, birthday = false
    var plugged: Bool?
    var charge: Int?
}

// One sample per second. Brief reactions run once on a change of state.
struct EventPolicy {
    private var away = false, low = false
    private var plugged: Bool?
    private var writing = 0, pause = 0
    private var pulse: SystemCue?
    private var until = 0.0

    mutating func choose(_ input:ActivitySample, now:Double) -> SystemCue? {
        if input.typing {
            writing = min(10,writing+1)
            pause = 0
        } else {
            pause += 1
            if pause >= 4 { writing = 0 }
        }
        let returned = away && input.idle < 300
        away = input.idle >= 300
        let charging = plugged == false && input.plugged == true
        plugged = input.plugged
        let drained = input.plugged == false && (input.charge ?? 100) <= 20
        let warn = drained && !low
        if drained || input.plugged == true || (input.charge ?? 0) > 23 { low = drained }
        if away { pulse = nil; return input.late ? .bedtime : .away }
        if now >= until { pulse = nil }
        if input.birthday {
            pulse = .birthday; until = now+9
        } else if pulse != .birthday {
            if returned || charging {
                pulse = returned ? .welcome : .charging
                until = now+5
            } else if warn {
                pulse = .tired; until = now+7
            }
        }
        if let pulse { return pulse }
        if input.late { return .bedtime }
        if writing >= 10 { return .writing }
        if input.download { return .download }
        if input.music { return .music }
        return nil
    }
}

enum EventOption: String, CaseIterable {
    case typing, absence, music, power, downloads, night, games, fullscreen
    var label: String {
        switch self {
        case .typing: return "Не мешать при печати"
        case .absence: return "Уход и возвращение"
        case .music: return "Музыка"
        case .power: return "Батарея и зарядка"
        case .downloads: return "Загрузки файлов"
        case .night: return "Ночной сон"
        case .games: return "Скрывать в полноэкранных играх"
        case .fullscreen: return "Скрывать в любом полном экране"
        }
    }
    var key: String { "events."+rawValue }
    var enabled: Bool {
        UserDefaults.standard.object(forKey:key) as? Bool ?? (self != .downloads && self != .fullscreen)
    }
}

struct SleepHours {
    let start, end: Int
    func contains(_ minute:Int) -> Bool {
        start < end ? minute >= start && minute < end : start > end && (minute >= start || minute < end)
    }
    static var saved: SleepHours {
        let d = UserDefaults.standard
        return SleepHours(start:d.object(forKey:"sleepStart") as? Int ?? 1380,end:d.object(forKey:"sleepEnd") as? Int ?? 360)
    }
    static func time(_ n:Int) -> String { String(format:"%02d:%02d",n/60,n%60) }
    static func parse(_ text:String) -> Int? {
        let parts = text.components(separatedBy:":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]),
              (0..<24).contains(h), (0..<60).contains(m) else { return nil }
        return h*60+m
    }
}

final class SystemEvents {
    private(set) var sleepTime = false
    private var policy = EventPolicy()
    private var keys: UInt32?
    private var downloading = false, reading = false
    private var generation = 0
    private var nextRead = 0.0
    private var players = [String:Bool]()
    private var observers = [NSObjectProtocol]()
    private let defaults = UserDefaults.standard
    private let center = DistributedNotificationCenter.default()
    private let sources = ["com.apple.Music":"com.apple.Music.playerInfo",
                           "com.spotify.client":"com.spotify.client.PlaybackStateChanged"]

    func reset() {
        for token in observers { center.removeObserver(token) }
        observers.removeAll()
        players.removeAll()
        generation += 1
        policy = EventPolicy()
        keys = nil
        downloading = false
        nextRead = 0
    }
    func start() {
        reset()
        if EventOption.music.enabled {
            for (id,name) in sources {
                observers.append(center.addObserver(forName:Notification.Name(name),object:nil,queue:.main) { [weak self] note in
                    if let state = note.userInfo?["Player State"] as? String {
                        self?.players[id] = state == "Playing"
                    }
                })
            }
        }
    }

    private func playing() -> Bool {
        for id in sources.keys {
            let apps = NSRunningApplication.runningApplications(withBundleIdentifier:id)
            if apps.isEmpty { players[id] = nil; continue }
            if let value = players[id] {
                if value { return true }
                continue
            }
            if #available(macOS 14.2, *) {
                for app in apps {
                    var pid = app.processIdentifier
                    var process: AudioObjectID = 0, running: UInt32 = 0, size: UInt32 = 4
                    var address = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyTranslatePIDToProcessObject,
                        mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
                    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),&address,4,&pid,&size,&process) == noErr,
                          process != 0 else { continue }
                    address.mSelector = kAudioProcessPropertyIsRunningOutput
                    if AudioObjectGetPropertyData(process,&address,0,nil,&size,&running) == noErr && running != 0 { return true }
                }
            }
        }
        return false
    }

    private func power(_ sample:inout ActivitySample) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for source in sources {
            guard let row = IOPSGetPowerSourceDescription(info,source)?.takeUnretainedValue() as? [String:Any],
                  row[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let capacity = row[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = row[kIOPSMaxCapacityKey] as? Int, maximum > 0,
                  let state = row[kIOPSPowerSourceStateKey] as? String else { continue }
            sample.charge = capacity*100/maximum
            sample.plugged = state == kIOPSACPowerValue
            return
        }
    }

    private func checkDownloads(_ now:Double) {
        guard !reading, now >= nextRead else { return }
        reading = true
        let token = generation
        nextRead = now+2
        DispatchQueue.global(qos:.utility).async {
            let fm = FileManager.default
            let files = fm.urls(for:.downloadsDirectory,in:.userDomainMask).first.flatMap {
                try? fm.contentsOfDirectory(at:$0,includingPropertiesForKeys:nil)
            } ?? []
            let busy = files.contains { url in
                guard ["download","part","crdownload","opdownload"].contains(url.pathExtension.lowercased()),
                      let date = try? url.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate else { return false }
                return date.timeIntervalSinceNow > -120
            }
            DispatchQueue.main.async { [weak self] in
                self?.reading = false
                if token == self?.generation { self?.downloading = busy }
            }
        }
    }

    func shouldHide() -> Bool {
        let any = EventOption.fullscreen.enabled
        guard any || EventOption.games.enabled, let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != getpid(), app.bundleIdentifier != "com.apple.finder" else { return false }
        if !any {
            let path = app.bundleURL?.path.lowercased() ?? ""
            let category = app.bundleURL.flatMap { Bundle(url:$0) }?.object(forInfoDictionaryKey:"LSApplicationCategoryType") as? String ?? ""
            guard category.contains("games") || path.contains("/steamapps/") || path.contains("/epic games/") else { return false }
        }
        let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        guard let main = NSScreen.screens.first else { return false }
        return rows.contains { row in
            guard row[kCGWindowOwnerPID as String] as? Int32 == app.processIdentifier,
                  row[kCGWindowLayer as String] as? Int == 0,
                  let box = row[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation:box) else { return false }
            return NSScreen.screens.contains { screen in
                frame.contains(Desktop.flip(screen.frame).offsetBy(dx:0,dy:main.frame.maxY).insetBy(dx:2,dy:2))
            }
        }
    }

    func sample() -> SystemCue? {
        let now = ProcessInfo.processInfo.systemUptime
        var input = ActivitySample()
        let date = Calendar.current.dateComponents([.year,.month,.day,.hour,.minute],from:Date())
        let hour = date.hour ?? 12
        sleepTime = EventOption.night.enabled && SleepHours.saved.contains(hour*60+(date.minute ?? 0))
        input.late = sleepTime
        if EventOption.absence.enabled {
            let events: [CGEventType] = [.keyDown,.flagsChanged,.mouseMoved,.leftMouseDown,.rightMouseDown,.scrollWheel,.leftMouseDragged,.rightMouseDragged,.otherMouseDown]
            input.idle = events.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:$0) }.min() ?? 0
        }
        if EventOption.typing.enabled {
            let count = CGEventSource.counterForEventType(.combinedSessionState,eventType:.keyDown)
            if let keys { input.typing = count != keys }
            keys = count
        }
        if EventOption.music.enabled { input.music = playing() }
        if EventOption.power.enabled { power(&input) }
        if EventOption.downloads.enabled { checkDownloads(now); input.download = downloading }
        input.birthday = defaults.integer(forKey:"birthday") == (date.month ?? 0)*100+(date.day ?? 0) &&
            defaults.integer(forKey:"greeted") != date.year
        return policy.choose(input,now:now)
    }
}

extension Companion {
    func eventsMenu() -> NSMenu {
        let sub = NSMenu()
        sub.autoenablesItems = false
        for option in EventOption.allCases {
            let item = sub.addItem(withTitle:option.label,action:#selector(toggleEvent(_:)),keyEquivalent:"")
            item.target = self
            let suspended = alwaysOnTop && (option == .games || option == .fullscreen)
            item.isEnabled = !suspended
            item.state = !suspended && option.enabled ? .on : .off
            if suspended { item.toolTip = "Отключите «Всегда поверх окон» в главном меню" }
            item.representedObject = option.rawValue
        }
        sub.addItem(.separator())
        sub.addItem(withTitle:"Расписание сна…",action:#selector(editSleep),keyEquivalent:"").target = self
        let item = sub.addItem(withTitle:"День рождения…",action:#selector(editBirthday),keyEquivalent:"")
        item.target = self
        return sub
    }

    @objc private func toggleEvent(_ sender:NSMenuItem) {
        guard let key = sender.representedObject as? String, let option = EventOption(rawValue:key) else { return }
        defaults.set(!option.enabled,forKey:option.key)
        sender.state = option.enabled ? .on : .off
        if eventTimer != nil { events.start(); pollEvents() }
    }

    @objc private func editSleep() {
        let hours = SleepHours.saved
        let alert = NSAlert()
        alert.messageText = "Расписание сна"
        alert.informativeText = "Начало и конец сна по местному времени (ЧЧ:ММ). Включается в меню «Ночной сон»."
        let start = NSTextField(string:SleepHours.time(hours.start))
        let end = NSTextField(string:SleepHours.time(hours.end))
        let row = NSStackView(views:[start,NSTextField(labelWithString:"—"),end])
        row.frame = NSRect(x:0,y:0,width:240,height:26)
        row.distribution = .fillEqually
        alert.accessoryView = row
        alert.addButton(withTitle:"Сохранить")
        alert.addButton(withTitle:"Отмена")
        NSApp.activate(ignoringOtherApps:true)
        while alert.runModal() == .alertFirstButtonReturn {
            if let a = SleepHours.parse(start.stringValue), let b = SleepHours.parse(end.stringValue), a != b {
                defaults.set(a,forKey:"sleepStart")
                defaults.set(b,forKey:"sleepEnd")
                if eventTimer != nil { pollEvents() }
                return
            }
            alert.informativeText = "Укажите два разных времени, например 23:30 и 07:15."
        }
    }

    @objc private func editBirthday() {
        let alert = NSAlert()
        alert.messageText = "День рождения"
        alert.informativeText = "День и месяц в формате ДД.ММ. Оставьте поле пустым, чтобы отключить поздравление."
        let value = defaults.integer(forKey:"birthday")
        let field = NSTextField(frame:NSRect(x:0,y:0,width:200,height:24))
        if value != 0 { field.stringValue = String(format:"%02d.%02d",value%100,value/100) }
        alert.accessoryView = field
        alert.addButton(withTitle:"Сохранить")
        alert.addButton(withTitle:"Отмена")
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps:true)
        while alert.runModal() == .alertFirstButtonReturn {
            let text = field.stringValue.trimmingCharacters(in:.whitespaces)
            if text.isEmpty { defaults.removeObject(forKey:"birthday"); return }
            let parts = text.components(separatedBy:".")
            if parts.count == 2, let day = Int(parts[0]), let month = Int(parts[1]),
               (1...12).contains(month), day > 0, day <= [31,29,31,30,31,30,31,31,30,31,30,31][month-1] {
                defaults.set(month*100+day,forKey:"birthday")
                return
            }
            alert.informativeText = "Введите существующую дату, например 21.05."
        }
    }
}
