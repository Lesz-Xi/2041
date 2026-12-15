// Settings (plan 2026-12-15, Phase 3): the table the Settings page is drawn
// from, and the checks every value from the page passes before it is set.
// Run from the repo root:
// xcrun swiftc -swift-version 5 -parse-as-library \
//   sources/Aurelian/Settings/iTermWorkspaceSettingsModel.swift \
//   tests/aurelian_settings_native.swift -o /tmp/aurelian-settings-test \
//   && /tmp/aurelian-settings-test

import Foundation

@main
struct AurelianSettingsNativeTests {
    static var passes = 0
    static var failures = 0

    static func check(_ condition: @autoclosure () throws -> Bool, _ label: String, line: Int = #line) {
        do {
            if try condition() {
                passes += 1
            } else {
                failures += 1
                print("FAIL \(label) (line \(line))")
            }
        } catch {
            failures += 1
            print("FAIL \(label) (line \(line)): \(error)")
        }
    }

    static func refused(_ result: Result<Any, iTermSettingsRefusal>, _ expected: iTermSettingsRefusal) -> Bool {
        if case .failure(let refusal) = result { return refusal == expected }
        return false
    }

    static func value<T>(_ result: Result<Any, iTermSettingsRefusal>, as: T.Type) -> T? {
        if case .success(let value) = result { return value as? T }
        return nil
    }

    static func main() {
        let looks = iTermSettingsControl.looks([
            iTermSettingsOption(value: "light", title: "Light"),
            iTermSettingsOption(value: "graphite", title: "Graphite"),
        ])
        let zoom = iTermSettingsControl.slider(min: 80, max: 140, step: 1, unit: "%")
        let text = iTermSettingsControl.text(placeholder: "tws", maxLength: 12)
        let model = iTermWorkspaceSettingsModel.self

        // ── Choices ──
        check(value(model.normalize("graphite", for: looks), as: String.self) == "graphite", "an option is taken")
        check(refused(model.normalize("neon", for: looks), .notAnOption), "anything else is refused")
        check(refused(model.normalize(NSNumber(value: 1), for: looks), .wrongType), "a number is not a choice")
        check(refused(model.normalize(nil, for: looks), .wrongType), "nothing is not a choice")
        check(refused(model.normalize(NSNumber(value: true), for: .choice([iTermSettingsOption(value: "1", title: "1")])), .wrongType),
              "a boolean is not a choice")
        check(value(model.normalize("", for: .swatches([iTermSettingsOption(value: "", title: "None")])), as: String.self) == "",
              "a swatch's none is a value")

        // ── Sliders ──
        check(value(model.normalize(NSNumber(value: 112.4), for: zoom), as: Double.self) == 112, "a slider rounds to its step")
        check(value(model.normalize(NSNumber(value: 140.00001), for: zoom), as: Double.self) == 140, "the end of the range is in it")
        check(refused(model.normalize(NSNumber(value: 141), for: zoom), .outOfRange), "past the end is refused")
        check(refused(model.normalize(NSNumber(value: 20), for: zoom), .outOfRange), "before the start is refused")
        check(refused(model.normalize(NSNumber(value: Double.nan), for: zoom), .wrongType), "not a number is refused")
        check(refused(model.normalize(NSNumber(value: Double.infinity), for: zoom), .wrongType), "infinity is refused")
        check(refused(model.normalize("100", for: zoom), .wrongType), "text is not a number")
        check(refused(model.normalize(NSNumber(value: true), for: zoom), .wrongType), "a boolean is not a number")
        let lines = iTermSettingsControl.slider(min: 1, max: 10, step: 1, unit: " lines")
        check(value(model.normalize(NSNumber(value: 3.6), for: lines), as: Double.self) == 4, "whole lines")

        // ── Switches ──
        check(value(model.normalize(NSNumber(value: true), for: .toggle), as: Bool.self) == true, "a page's true")
        check(value(model.normalize(false, for: .toggle), as: Bool.self) == false, "a Swift false")
        check(refused(model.normalize(NSNumber(value: 1), for: .toggle), .wrongType), "1 is not true")
        check(refused(model.normalize("true", for: .toggle), .wrongType), "\"true\" is not true")

        // ── Text ──
        check(value(model.normalize("  claude --model opus ", for: .text(placeholder: "", maxLength: 40)), as: String.self) == "claude --model opus",
              "trimmed")
        check(value(model.normalize("", for: text), as: String.self) == "", "empty means the default")
        check(refused(model.normalize("tws\nrm -rf ~", for: text), .notOneLine), "a second line is refused")
        check(refused(model.normalize("tws\u{7}", for: text), .notOneLine), "a control character is refused")
        check(refused(model.normalize("a\tb", for: text), .notOneLine), "a tab is refused")
        check(refused(model.normalize(String(repeating: "x", count: 13), for: text), .tooLong(12)), "too long is refused")
        check(model.normalize(String(repeating: "é", count: 12), for: text).isSuccess, "length counts characters")
        check(refused(model.normalize(NSNumber(value: 3), for: text), .wrongType), "a number is not text")

        // ── What can't be set ──
        for control in [iTermSettingsControl.action("Reveal"), .info, .link("terminal")] {
            check(refused(model.normalize("x", for: control), .notSettable), "\(control.kind) is not settable")
        }

        // ── Apply and perform through the table ──
        var stored: Any?
        var performed = 0
        let rows = [
            iTermSettingsRow(key: "appearance.zoom", page: "appearance", title: "App zoom", control: zoom,
                             value: 100.0, set: { stored = $0 }),
            iTermSettingsRow(key: "rooms.reveal", page: "rooms", title: "Rooms", control: .action("Reveal"),
                             perform: { performed += 1 }),
            iTermSettingsRow(key: "create.limit", page: "create", title: "Limit", control: .info, value: "50 MB"),
        ]
        check(model.apply(NSNumber(value: 120), key: "appearance.zoom", in: rows) == nil && (stored as? Double) == 120, "applied")
        stored = nil
        check(model.apply(NSNumber(value: 400), key: "appearance.zoom", in: rows) == .outOfRange && stored == nil,
              "a refused value never reaches the owner")
        check(model.apply("x", key: "appearance.nope", in: rows) == .unknownKey, "an unknown key is refused")
        check(model.apply("x", key: "create.limit", in: rows) == .notSettable, "a fact is not set")
        check(model.apply("x", key: "rooms.reveal", in: rows) == .notSettable, "an action is not set")
        check(model.perform(key: "rooms.reveal", in: rows) == nil && performed == 1, "an action is done")
        check(model.perform(key: "appearance.zoom", in: rows) == .notSettable && performed == 1, "a slider is not an action")
        check(model.perform(key: "gone", in: rows) == .unknownKey, "an unknown action is refused")

        // ── What the page receives ──
        let encoded = model.encode(rows[0])
        check(encoded["control"] as? String == "slider" && encoded["min"] as? Double == 80 && encoded["unit"] as? String == "%",
              "a slider says its range")
        check(encoded["value"] as? Double == 100, "and its value")
        check(encoded["set"] == nil, "never its setter")
        let toggleRow = iTermSettingsRow(key: "k", page: "p", title: "t", control: .toggle, value: true)
        check(model.encode(toggleRow)["value"] as? Bool == true, "a switch's value stays a boolean")
        let choiceRow = iTermSettingsRow(key: "k", page: "p", title: "t", control: looks, value: "light")
        let options = model.encode(choiceRow)["options"] as? [[String: String]]
        check(options?.map { $0["value"] ?? "" } == ["light", "graphite"], "choices go with their titles")
        check(model.encode(iTermSettingsRow(key: "k", page: "p", title: "t", control: .info, value: Double.nan))["value"] == nil,
              "a value the page can't draw is left out")
        check(model.encode(iTermSettingsPage(id: "rooms", group: "Work", title: "Rooms", detail: "d", glyph: "door"))["group"] as? String == "Work",
              "a page says its group")
        check(model.groups == ["You", "Work", "Projects", "More"], "the index's groups")

        // ── Shortcuts, as the menus write them ──
        check(model.shortcut(key: "N", control: false, option: false, shift: false, command: true) == "⇧⌘N", "an upper-case key is shifted")
        check(model.shortcut(key: ",", control: false, option: false, shift: false, command: true) == "⌘,", "⌘,")
        check(model.shortcut(key: ",", control: false, option: false, shift: true, command: true) == "⇧⌘,", "⇧⌘,")
        check(model.shortcut(key: "b", control: true, option: true, shift: false, command: true) == "⌃⌥⌘B", "in the menus' order")
        check(model.shortcut(key: "", control: false, option: false, shift: false, command: true) == "", "no key, no shortcut")

        print("\(passes) passed, \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }
}

extension Result {
    var isSuccess: Bool {
        if case .success = self { return true }
        return false
    }
}
