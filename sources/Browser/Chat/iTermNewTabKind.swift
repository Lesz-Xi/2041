//
//  iTermNewTabKind.swift
//  iTerm2
//
//  What ⌘T opens (docs/plans/2026-12-15-chat-mode.md, Phase 5a): a chat, with
//  ⇧⌘T for a terminal, or, set back in Settings › General, a terminal, with
//  ⇧⌘T reopening a closed tab (Undo Close). The Shell menu's items keep their
//  identifiers; only their key equivalents move.
//
//  The app's menu won't let two items share a key: an item given a key that
//  another item already has keeps the modifiers and loses the key. So every
//  item here gives up its key before any takes one (Chief chose ⇧⌘T for the
//  terminal over Undo Close, 2026-12-16).
//

import AppKit

@objc(iTermNewTabKind)
final class iTermNewTabKind: NSObject {
    static let defaultsKey = "AurelianNewTabsOpenAs"
    /// Posted on the main queue when the setting changes.
    @objc static let didChangeNotification = Notification.Name("iTermNewTabKindDidChange")

    /// One menu item's key equivalent; an empty key means none.
    struct Shortcut: Equatable {
        var key: String
        var modifiers: NSEvent.ModifierFlags

        static let unbound = Shortcut(key: "", modifiers: [])
    }

    /// Chat unless set back to terminals.
    @objc static var opensChats: Bool {
        return iTermUserDefaults.userDefaults().string(forKey: defaultsKey) != "terminal"
    }

    @objc static func setOpensChats(_ chats: Bool) {
        iTermUserDefaults.userDefaults().set(chats ? "chat" : "terminal", forKey: defaultsKey)
        apply(to: NSApp.mainMenu)
        NotificationCenter.default.post(name: didChangeNotification, object: nil)
    }

    /// The Shell menu's new-tab items, by identifier, and their keys.
    static func shortcuts(opensChats: Bool) -> [String: Shortcut] {
        let command: NSEvent.ModifierFlags = [.command]
        let shift: NSEvent.ModifierFlags = [.command, .shift]
        // MainMenu.xib gives ⇧⌘T to both New Tab with Current Profile and Undo
        // Close; only one can have it, and Undo Close is the one that did.
        if opensChats {
            return [
                "New Chat": Shortcut(key: "t", modifiers: command),
                "New Tab": Shortcut(key: "t", modifiers: shift),
                // The alternate stays one modifier from New Tab, as it was.
                "New Tab Next to Current Tab": Shortcut(key: "t", modifiers: [.command, .shift, .option]),
                "New Tab with Current Profile": .unbound,
                "Undo Close": .unbound,
            ]
        }
        return [
            "New Chat": .unbound,
            "New Tab": Shortcut(key: "t", modifiers: command),
            "New Tab Next to Current Tab": Shortcut(key: "t", modifiers: [.command, .option]),
            "New Tab with Current Profile": .unbound,
            "Undo Close": Shortcut(key: "t", modifiers: shift),
        ]
    }

    /// Gives the Shell menu's items the keys the setting says.
    @objc(applyToMenu:)
    static func apply(to menu: NSMenu?) {
        guard let menu else {
            return
        }
        let wanted = shortcuts(opensChats: opensChats)
        var items: [(NSMenuItem, Shortcut)] = []
        func walk(_ menu: NSMenu) {
            for item in menu.items {
                if let id = item.identifier?.rawValue, let shortcut = wanted[id] {
                    items.append((item, shortcut))
                }
                if let submenu = item.submenu {
                    walk(submenu)
                }
            }
        }
        walk(menu)
        // Every key goes first, so none is taken while another still holds it.
        for (item, _) in items {
            item.keyEquivalent = ""
        }
        for (item, shortcut) in items {
            item.keyEquivalentModifierMask = shortcut.modifiers
            item.keyEquivalent = shortcut.key
        }
    }

    /// The agent a new chat starts with: the last one chosen if this build
    /// can still run it, else the first it can (Twin-Sparrow).
    @objc static func agentForNewChat() -> String {
        let available = iTermChatStore.availableAgents()
        if let last = iTermUserDefaults.userDefaults().string(forKey: "NoSyncAurelianChatLastAgent"), available.contains(last) {
            return last
        }
        return available.first ?? "twin-sparrow"
    }
}
