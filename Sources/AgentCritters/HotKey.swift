import Carbon.HIToolbox
import Foundation

/// A global shortcut through Carbon's `RegisterEventHotKey`, which needs no Accessibility permission.
@MainActor
final class HotKey {
    struct Combo: Equatable {
        var key: UInt32
        var modifiers: UInt32
    }

    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private(set) var combo: Combo?
    private let action: () -> Void
    private static let signature: OSType = 0x4143_5654

    init(action: @escaping () -> Void) {
        self.action = action
    }

    /// Registers `spec` such as "ctrl+opt+v", replacing any earlier one; nil or a bad spec unregisters.
    func set(_ spec: String?) {
        let next = spec.flatMap(Self.parse)
        guard next != combo else { return }
        unregister()
        guard let next else { return }
        if handler == nil {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let me = Unmanaged.passUnretained(self).toOpaque()
            InstallEventHandler(GetApplicationEventTarget(), { _, _, data in
                guard let data else { return noErr }
                let hotKey = Unmanaged<HotKey>.fromOpaque(data).takeUnretainedValue()
                MainActor.assumeIsolated { hotKey.action() }
                return noErr
            }, 1, &type, me, &handler)
        }
        let id = EventHotKeyID(signature: Self.signature, id: 1)
        if RegisterEventHotKey(next.key, next.modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr {
            combo = next
        } else {
            NSLog("AgentCritters: couldn't register the village shortcut")
        }
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        combo = nil
    }

    nonisolated private static let modifierNames: [String: Int] = [
        "ctrl": controlKey, "control": controlKey, "opt": optionKey, "option": optionKey, "alt": optionKey,
        "cmd": cmdKey, "command": cmdKey, "shift": shiftKey,
    ]

    nonisolated private static let keyCodes: [String: Int] = [
        "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E, "f": kVK_ANSI_F, "g": kVK_ANSI_G,
        "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J, "k": kVK_ANSI_K, "l": kVK_ANSI_L, "m": kVK_ANSI_M, "n": kVK_ANSI_N,
        "o": kVK_ANSI_O, "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R, "s": kVK_ANSI_S, "t": kVK_ANSI_T, "u": kVK_ANSI_U,
        "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X, "y": kVK_ANSI_Y, "z": kVK_ANSI_Z,
        "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4, "5": kVK_ANSI_5, "6": kVK_ANSI_6,
        "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9, "space": kVK_Space, "f13": kVK_F13, "f14": kVK_F14, "f15": kVK_F15,
    ]

    /// "ctrl+opt+v" as a key code and Carbon modifiers; it needs one key and at least one of ctrl, opt or cmd.
    nonisolated static func parse(_ spec: String) -> Combo? {
        let parts = spec.lowercased().split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let last = parts.last, let key = keyCodes[last] else { return nil }
        var modifiers = 0
        for name in parts.dropLast() {
            guard let flag = modifierNames[name] else { return nil }
            modifiers |= flag
        }
        guard modifiers & (controlKey | optionKey | cmdKey) != 0 || last.hasPrefix("f") && last.count > 1 else { return nil }
        return Combo(key: UInt32(key), modifiers: UInt32(modifiers))
    }
}
