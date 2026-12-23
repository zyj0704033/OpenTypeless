import AppKit
import Carbon.HIToolbox

/// Puts text at the cursor of the front app by pasting, then restores the clipboard.
@MainActor
enum TextInserter {
    static func copy(_ text: String) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(text, forType: .string)
    }

    static func insert(_ text: String) {
        let board = NSPasteboard.general
        let saved: [NSPasteboardItem] = (board.pasteboardItems ?? []).map { old in
            let item = NSPasteboardItem()
            for type in old.types { if let data = old.data(forType: type) { item.setData(data, forType: type) } }
            return item
        }
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        // Asks clipboard managers not to record this temporary entry.
        item.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        board.clearContents()
        board.writeObjects([item])
        let mine = board.changeCount

        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: down)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }

        // Apps read the clipboard a little after the key press; slow ones need this long.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            guard board.changeCount == mine else { return }  // the user copied something meanwhile
            board.clearContents()
            if !saved.isEmpty { board.writeObjects(saved) }
        }
    }
}
