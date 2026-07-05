import AppKit

/// Inserts text into the frontmost app: saves the clipboard, writes the
/// text, simulates Cmd+V, then restores what was there before.
enum Paster {
    enum PasteError: LocalizedError {
        case eventCreationFailed

        var errorDescription: String? {
            "Could not synthesize the paste keystroke."
        }
    }

    static func paste(_ text: String) async throws {
        let pasteboard = NSPasteboard.general
        let saved = snapshot(pasteboard)

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        try await Task.sleep(for: .milliseconds(60))

        try postCommandV()

        // Give the target app time to read the pasteboard before restoring.
        try await Task.sleep(for: .milliseconds(300))
        restore(saved, to: pasteboard)
    }

    private static func snapshot(_ pasteboard: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        (pasteboard.pasteboardItems ?? []).map { item in
            var entry: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                entry[type] = item.data(forType: type)
            }
            return entry
        }
    }

    private static func restore(_ items: [[NSPasteboard.PasteboardType: Data]], to pasteboard: NSPasteboard) {
        guard !items.isEmpty else { return }
        pasteboard.clearContents()
        pasteboard.writeObjects(items.map { entry in
            let item = NSPasteboardItem()
            for (type, data) in entry {
                item.setData(data, forType: type)
            }
            return item
        })
    }

    private static func postCommandV() throws {
        let keyV: CGKeyCode = 9
        guard let source = CGEventSource(stateID: .combinedSessionState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: false)
        else {
            throw PasteError.eventCreationFailed
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}
