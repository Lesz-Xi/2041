//
//  iTermSumiTiming.swift
//  iTerm2
//
//  Phase 0 of the Electron decision (docs/plans/2026-12-16-sumi-electron.md):
//  marks on the way from asking for a chat to a chat that can be typed in.
//
//  Off unless this launch's arguments carry `-SumiTimingLog <absolute path>`.
//  Then each mark is one line in that file (wall-clock milliseconds, name,
//  detail), and `notifyutil -p sumi.timing.<pid>.newchat` asks for a chat as
//  ⌘T does, through the menu's action, without the app having the keyboard.
//  `…closetab` closes the current window's current tab as ⌘W does: closing
//  from a debugger leaves what it autoreleased in a pool that never drains,
//  which looks like a leak (Phase 0's follow-ups found this). `…reusechat`
//  makes a new chat and loads it into the current tab's web view, whose web
//  content process is already running: what a chat costs in a page that
//  exists, for the one-page-per-window decision (§5).
//

import AppKit
import notify

@objc(iTermSumiTiming)
final class iTermSumiTiming: NSObject {
    /// From the arguments only, so it is never saved and never on by accident.
    private static let logPath: String? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let i = arguments.firstIndex(of: "-SumiTimingLog"),
              i + 1 < arguments.count,
              arguments[i + 1].hasPrefix("/") else {
            return nil
        }
        return arguments[i + 1]
    }()

    private static var handle: FileHandle?
    private static var token: Int32 = 0
    private static var closeToken: Int32 = 0
    private static var reuseToken: Int32 = 0

    @objc static var enabled: Bool {
        logPath != nil
    }

    /// Once the app has finished launching.
    @objc static func start() {
        guard let logPath else {
            return
        }
        if !FileManager.default.fileExists(atPath: logPath) {
            FileManager.default.createFile(atPath: logPath, contents: nil)
        }
        handle = FileHandle(forWritingAtPath: logPath)
        handle?.seekToEndOfFile()
        mark("app.launched", detail: String(getpid()))
        notify_register_dispatch("sumi.timing.\(getpid()).newchat", &token, DispatchQueue.main) { _ in
            mark("chat.asked")
            // The menu's own path: the responder chain, then the app's delegate.
            NSApp.sendAction(Selector(("newChat:")), to: nil, from: nil)
        }
        notify_register_dispatch("sumi.timing.\(getpid()).closetab", &closeToken, DispatchQueue.main) { _ in
            mark("tab.close")
            iTermController.sharedInstance()?.currentTerminal?.closeCurrentTab(nil)
        }
        notify_register_dispatch("sumi.timing.\(getpid()).reusechat", &reuseToken, DispatchQueue.main) { _ in
            mark("chat.asked", detail: "reuse")
            guard let terminal = iTermController.sharedInstance()?.currentTerminal,
                  let browser = terminal.currentSession()?.view?.browserViewController,
                  let chatID = iTermChatStore.createChat(inDirectory: terminal.directoryForNewChat(),
                                                         agent: iTermNewTabKind.agentForNewChat()),
                  let url = iTermSumiPages.chatURLString(forID: chatID) else {
                mark("chat.reuse-failed")
                return
            }
            browser.loadURL(url)
        }
    }

    @objc static func mark(_ name: String, detail: String = "") {
        guard enabled, let handle else {
            return
        }
        let ms = Date().timeIntervalSince1970 * 1000
        let line = String(format: "%.3f\t%@\t%@\n", ms, name, detail)
        handle.write(Data(line.utf8))
    }
}
