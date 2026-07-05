import AppKit
import ApplicationServices
import os

nonisolated let hotkeyLog = Logger(subsystem: loggingSubsystem, category: "hotkey")

/// Listens for the global dictation hotkey (Right Option) via a listen-only
/// CGEventTap on the main run loop. Requires Accessibility permission.
final class HotkeyMonitor {
    var onPress: () -> Void = {}
    var onRelease: () -> Void = {}

    static let rightOptionKeyCode: Int64 = 61

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isDown = false

    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func promptForAccess() {
        // kAXTrustedCheckOptionPrompt is a global `var` the Swift 6 checker
        // rejects; its value is this stable string.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    /// Returns false if the tap could not be created (usually: no
    /// Accessibility permission).
    func start() -> Bool {
        guard tap == nil else { return true }

        let mask = CGEventMask(1 << CGEventType.flagsChanged.rawValue)
        // .defaultTap (active), not .listenOnly: listen-only keyboard taps
        // are gated on the Input Monitoring permission and silently receive
        // nothing with only Accessibility granted. Active taps run off
        // Accessibility, which is the permission we ask the user for. The
        // callback returns every event unmodified.
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: hotkeyTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            hotkeyLog.error("tapCreate failed — no Accessibility/Input Monitoring permission")
            return false
        }
        hotkeyLog.info("event tap created")

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        runLoopSource = source
        return true
    }

    func handle(type: CGEventType, event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // macOS disables taps it considers slow; just turn ours back on.
            hotkeyLog.warning("tap disabled by system (\(type.rawValue)), re-enabling")
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
        case .flagsChanged:
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            hotkeyLog.debug("flagsChanged keyCode=\(keyCode) flags=\(event.flags.rawValue, format: .hex)")
            guard keyCode == Self.rightOptionKeyCode else { return }
            let pressed = event.flags.contains(.maskAlternate)
            if pressed, !isDown {
                isDown = true
                hotkeyLog.info("right option pressed")
                onPress()
            } else if !pressed, isDown {
                isDown = false
                hotkeyLog.info("right option released")
                onRelease()
            }
        default:
            break
        }
    }
}

/// C-convention trampoline for the event tap. The tap's run loop source is
/// on the main run loop, so events arrive on the main thread and
/// `assumeIsolated` is safe.
private nonisolated func hotkeyTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if let refcon {
        let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
        // CGEvent isn't Sendable, but we're already on the main thread here,
        // so handing it to the MainActor closure doesn't actually cross threads.
        nonisolated(unsafe) let event = event
        MainActor.assumeIsolated {
            monitor.handle(type: type, event: event)
        }
    }
    return Unmanaged.passUnretained(event)
}
