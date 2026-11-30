import Carbon.HIToolbox
import Foundation

public enum HotKeyRegistrationStatus: Equatable, Sendable {
    case registered(HotkeyShortcut)
    case disabled
    case failed(OSStatus)
}

@MainActor
public final class GlobalHotKeyManager {
    public static let shared = GlobalHotKeyManager()

    private static let signature: OSType = 0x4350_5254 // 'CPRT'
    private static let hotKeyIDNumber: UInt32 = 1

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRef: EventHotKeyRef?
    private var onTrigger: (@MainActor () -> Void)?

    private(set) public var status: HotKeyRegistrationStatus = .disabled

    private init() {}

    public func register(
        shortcut: HotkeyShortcut?,
        handler: @escaping @MainActor () -> Void
    ) -> HotKeyRegistrationStatus {
        onTrigger = handler
        unregisterHotKeyOnly()

        guard let shortcut else {
            status = .disabled
            return status
        }

        installCarbonEventHandlerIfNeeded()

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: Self.hotKeyIDNumber)
        var newRef: EventHotKeyRef?
        let osStatus = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &newRef
        )

        if osStatus == noErr, let newRef {
            hotKeyRef = newRef
            status = .registered(shortcut)
        } else {
            status = .failed(osStatus)
        }
        return status
    }

    public func unregister() {
        unregisterHotKeyOnly()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        status = .disabled
    }

    private func unregisterHotKeyOnly() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }

    private func installCarbonEventHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, event, _ -> OSStatus in
            guard let event else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let err = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard err == noErr,
                  hotKeyID.signature == GlobalHotKeyManager.signature,
                  hotKeyID.id == GlobalHotKeyManager.hotKeyIDNumber else {
                return OSStatus(eventNotHandledErr)
            }

            Task { @MainActor in
                GlobalHotKeyManager.shared.handleHotKeyTriggered()
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            nil,
            &eventHandlerRef
        )
    }

    private func handleHotKeyTriggered() {
        onTrigger?()
    }
}
