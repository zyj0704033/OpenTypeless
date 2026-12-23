import AppKit
import OpenTypelessCore

/// Watches the trigger key system-wide. Needs the Accessibility permission.
@MainActor
final class HotkeyMonitor {
    var trigger: TriggerKey = .fn
    var onEvent: ((HotkeyStateMachine.Event) -> Void)?
    /// Asked on Escape; return true to keep the key press from reaching the front app.
    var shouldConsumeEscape: (() -> Bool)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var isDown = false

    var isRunning: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    func start() -> Bool {
        if isRunning { return true }
        stop()
        let mask = CGEventMask(1 << CGEventType.flagsChanged.rawValue | 1 << CGEventType.keyDown.rawValue)
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, info in
                let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(info!).takeUnretainedValue()
                // The tap is attached to the main run loop, so this always runs on the main thread.
                let consume = MainActor.assumeIsolated { monitor.handle(type, event) }
                return consume ? nil : Unmanaged.passUnretained(event)
            }, userInfo: me)
        else { return false }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        source = nil
        isDown = false
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            // A release may have been missed meanwhile.
            if isDown, !CGEventSource.flagsState(.combinedSessionState).contains(trigger.generalFlag) {
                isDown = false
                onEvent?(.triggerUp(now))
            }
        case .flagsChanged:
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            if code == trigger.keyCode {
                let down = event.flags.rawValue & trigger.deviceMask != 0
                guard down != isDown else { return false }
                isDown = down
                onEvent?(down ? .triggerDown(now) : .triggerUp(now))
            } else if isDown {
                onEvent?(.otherKeyDown)
            }
        case .keyDown:
            if event.getIntegerValueField(.keyboardEventKeycode) == 53 {
                if shouldConsumeEscape?() == true {
                    onEvent?(.escape)
                    return true
                }
            } else {
                onEvent?(.otherKeyDown)
            }
        default: break
        }
        return false
    }
}

private extension TriggerKey {
    var keyCode: Int64 {
        switch self {
        case .fn: return 63
        case .rightOption: return 61
        case .rightCommand: return 54
        case .rightControl: return 62
        }
    }
    /// Device-specific bits tell the right-hand key from the left one.
    var deviceMask: UInt64 {
        switch self {
        case .fn: return CGEventFlags.maskSecondaryFn.rawValue
        case .rightOption: return 0x40
        case .rightCommand: return 0x10
        case .rightControl: return 0x2000
        }
    }
    var generalFlag: CGEventFlags {
        switch self {
        case .fn: return .maskSecondaryFn
        case .rightOption: return .maskAlternate
        case .rightCommand: return .maskCommand
        case .rightControl: return .maskControl
        }
    }
}
