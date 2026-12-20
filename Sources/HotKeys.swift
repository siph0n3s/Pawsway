import Carbon
import AppKit

final class HotKeys {
    var refs: [EventHotKeyRef] = []
    var handler: EventHandlerRef?
    var action: (UInt32) -> Void = { _ in }

    func register() -> Bool {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, data in
            guard let data, let event else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event,EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&id)
            guard status == noErr, id.signature == 0x4D494E54 else { return OSStatus(eventNotHandledErr) }
            let keys = Unmanaged<HotKeys>.fromOpaque(data).takeUnretainedValue()
            DispatchQueue.main.async { [id] in keys.action(id.id) }
            return noErr
        },1,&type,context,&handler)
        guard result == noErr else { return false }
        let codes = [kVK_ANSI_1,kVK_ANSI_2,kVK_ANSI_3,kVK_ANSI_4,kVK_ANSI_5,kVK_ANSI_6,kVK_ANSI_7,kVK_ANSI_8,kVK_ANSI_9,kVK_ANSI_0,
                     kVK_LeftArrow,kVK_RightArrow,kVK_ANSI_F]
        for (index,key) in codes.enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature:0x4D494E54,id:UInt32(index+1))
            if RegisterEventHotKey(UInt32(key),UInt32(controlKey | optionKey),id,
                                   GetApplicationEventTarget(),0,&ref) == noErr, let ref {
                refs.append(ref)
            }
        }
        return refs.count == codes.count
    }
    deinit {
        for ref in refs { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}
