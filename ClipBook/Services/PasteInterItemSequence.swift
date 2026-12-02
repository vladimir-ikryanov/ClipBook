import AppKit
import Carbon

/// One thing ClipBook does between two items when several items are pasted at
/// once.
enum PasteInterItemStep: Equatable, Hashable {
    /// A key press, stored like a shortcut, for example "shift+return". The
    /// target app decides what it means: Return can start a new line or send a
    /// message, Tab can move to the next field of a form.
    case key(String)
    /// Text typed as is.
    case text(String)

    /// Text with nothing in it, which does nothing and is dropped on save.
    var isEmptyText: Bool {
        if case .text(let text) = self {
            return text.isEmpty
        }
        return false
    }

    /// Spelled out, so the command palette finds the step by its key name, for
    /// example "Shift+Return" or “, ”.
    var title: String {
        switch self {
        case .key(let shortcut):
            let (modifiers, key) = Self.components(of: shortcut)
            return (modifiers.map(\.title) + [Self.keyTitle(for: key)]).joined(separator: "+")
        case .text(let text):
            return "“\(text)”"
        }
    }

    /// The compact form shown in a chip, for example "⇧↩".
    var symbol: String {
        switch self {
        case .key(let shortcut):
            let (modifiers, key) = Self.components(of: shortcut)
            return modifiers.map(\.symbol).joined() + KeyboardShortcutParser.keyDisplayText(for: key)
        case .text(let text):
            return "“\(text)”"
        }
    }

    var systemImageName: String {
        switch self {
        case .key(let shortcut):
            let (modifiers, key) = Self.components(of: shortcut)
            if let modifier = modifiers.first {
                return modifier.systemImageName
            }
            return Self.keySystemImageNames[key] ?? "keyboard"
        case .text:
            return "textformat"
        }
    }

    /// The key code and modifier flags to post, or `nil` for text or for a key
    /// the current keyboard layout cannot type.
    var keyStroke: (keyCode: CGKeyCode, flags: CGEventFlags)? {
        guard case .key(let shortcut) = self,
              let parsed = KeyboardShortcutParser.parse(shortcut) else {
            return nil
        }

        var flags: CGEventFlags = []
        if parsed.modifiers & UInt32(controlKey) != 0 {
            flags.insert(.maskControl)
        }
        if parsed.modifiers & UInt32(optionKey) != 0 {
            flags.insert(.maskAlternate)
        }
        if parsed.modifiers & UInt32(shiftKey) != 0 {
            flags.insert(.maskShift)
        }
        if parsed.modifiers & UInt32(cmdKey) != 0 {
            flags.insert(.maskCommand)
        }
        return (CGKeyCode(parsed.keyCode), flags)
    }

    private enum Modifier: CaseIterable {
        case control
        case option
        case shift
        case command

        var aliases: [String] {
            switch self {
            case .control:
                return ["control", "ctrl"]
            case .option:
                return ["option", "alt"]
            case .shift:
                return ["shift"]
            case .command:
                return ["cmd", "command"]
            }
        }

        var title: String {
            switch self {
            case .control:
                return L10n.string("Control")
            case .option:
                return L10n.string("Option")
            case .shift:
                return L10n.string("Shift")
            case .command:
                return L10n.string("Command")
            }
        }

        var symbol: String {
            switch self {
            case .control:
                return "⌃"
            case .option:
                return "⌥"
            case .shift:
                return "⇧"
            case .command:
                return "⌘"
            }
        }

        var systemImageName: String {
            switch self {
            case .control:
                return "control"
            case .option:
                return "option"
            case .shift:
                return "shift"
            case .command:
                return "command"
            }
        }
    }

    /// The modifiers in the order macOS shows them (⌃⌥⇧⌘) and the key.
    private static func components(of shortcut: String) -> (modifiers: [Modifier], key: String) {
        let parts = shortcut.lowercased().split(separator: "+").map(String.init)
        let key = parts.last ?? ""
        let modifierParts = Set(parts.dropLast())
        let modifiers = Modifier.allCases.filter { modifier in
            modifier.aliases.contains { modifierParts.contains($0) }
        }
        return (modifiers, key)
    }

    private static func keyTitle(for key: String) -> String {
        switch key {
        case "return":
            return L10n.string("Return")
        case "tab":
            return L10n.string("Tab")
        case "space":
            return L10n.string("Space")
        case "up":
            return L10n.string("Up Arrow")
        case "down":
            return L10n.string("Down Arrow")
        case "left":
            return L10n.string("Left Arrow")
        case "right":
            return L10n.string("Right Arrow")
        case "escape":
            return L10n.string("Esc")
        case "delete":
            return L10n.string("Delete")
        case "forwarddelete":
            return L10n.string("Forward Delete")
        case "home":
            return L10n.string("Home")
        case "end":
            return L10n.string("End")
        case "pageup":
            return L10n.string("Page Up")
        case "pagedown":
            return L10n.string("Page Down")
        default:
            return KeyboardShortcutParser.keyDisplayText(for: key)
        }
    }

    private static let keySystemImageNames: [String: String] = [
        "return": "return",
        "tab": "arrow.right.to.line",
        "space": "space",
        "up": "arrow.up",
        "down": "arrow.down",
        "left": "arrow.left",
        "right": "arrow.right",
        "escape": "escape",
        "delete": "delete.left",
        "forwarddelete": "delete.right"
    ]
}

extension PasteInterItemStep: Codable {
    private enum CodingKeys: String, CodingKey {
        case key
        case text
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let key = try container.decodeIfPresent(String.self, forKey: .key) {
            self = .key(key)
        } else {
            self = .text(try container.decode(String.self, forKey: .text))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .key(let key):
            try container.encode(key, forKey: .key)
        case .text(let text):
            try container.encode(text, forKey: .text)
        }
    }
}

/// The keys and text ClipBook inserts between two items when several items are
/// pasted at once. The settings start with the presets below, and the user can
/// change, delete, or add to them.
struct PasteInterItemSequence: Codable, Equatable, Hashable, Identifiable {
    /// The presets keep the names of the keys earlier versions stored, so the
    /// key chosen there stays chosen.
    var id: String
    /// Empty to name the sequence after its steps.
    var name: String
    var steps: [PasteInterItemStep]

    init(id: String = UUID().uuidString, name: String = "", steps: [PasteInterItemStep]) {
        self.id = id
        self.name = name
        self.steps = steps
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        steps = try container.decodeIfPresent([PasteInterItemStep].self, forKey: .steps) ?? []
    }

    static let defaultID = "shiftReturn"

    static let presets: [PasteInterItemSequence] = [
        PasteInterItemSequence(id: "none", steps: []),
        PasteInterItemSequence(id: "returnKey", steps: [.key("return")]),
        PasteInterItemSequence(id: defaultID, steps: [.key("shift+return")]),
        PasteInterItemSequence(id: "keyUp", steps: [.key("up")]),
        PasteInterItemSequence(id: "keyDown", steps: [.key("down")]),
        PasteInterItemSequence(id: "tab", steps: [.key("tab")]),
        PasteInterItemSequence(id: "space", steps: [.key("space")]),
        PasteInterItemSequence(id: "commaSpace", steps: [.text(", ")])
    ]

    /// Used when the user deleted every sequence.
    static let nothing = PasteInterItemSequence(id: "none", steps: [])

    /// The sequence with the given ID, or the first one when it was deleted.
    static func resolved(id: String, in sequences: [PasteInterItemSequence]) -> PasteInterItemSequence {
        sequences.first { $0.id == id } ?? sequences.first ?? nothing
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var title: String {
        trimmedName.isEmpty ? stepsTitle : trimmedName
    }

    /// The title made of the steps, for example "Tab + Tab".
    var stepsTitle: String {
        guard !steps.isEmpty else {
            return L10n.string("Nothing")
        }
        return steps.map(\.title).joined(separator: " + ")
    }

    var systemImageName: String {
        guard let first = steps.first else {
            return "nosign"
        }
        return steps.count == 1 ? first.systemImageName : "keyboard"
    }
}
