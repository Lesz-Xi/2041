//
//  iTermWorkspaceSettingsModel.swift
//  2041
//
//  Settings (plan 2026-12-15, Phase 3): the one table the Settings page is
//  drawn from. A row is one setting, listed once: where it lives, what it is
//  called, one line on what it does, its control, and its value now. The page
//  only renders this table and asks; every value it sends back is checked here
//  against its row (a known key, the right type, one of the options, inside
//  the range, one line of text) before the row's owner sets it.
//
//  Foundation only, so it is tested on its own: tests/aurelian_settings_native.swift.
//

import Foundation

/// One choice of a setting: the value stored, and what it is called.
struct iTermSettingsOption: Equatable {
    let value: String
    let title: String
}

/// How a setting is shown, and so what it accepts.
enum iTermSettingsControl: Equatable {
    /// The whole window's looks, as tiles.
    case looks([iTermSettingsOption])
    /// A pop-up of named choices.
    case choice([iTermSettingsOption])
    /// A few short choices side by side.
    case segments([iTermSettingsOption])
    /// Colour swatches; the value "" is none.
    case swatches([iTermSettingsOption])
    /// The chat's papers, each tile drawn in its own grain (papers.css).
    case papers([iTermSettingsOption])
    /// A number in a range, moved in steps; the unit follows the value as shown.
    case slider(min: Double, max: Double, step: Double, unit: String)
    case toggle
    /// One line of text; empty means the owner's default.
    case text(placeholder: String, maxLength: Int)
    /// A button that does one thing; its title.
    case action(String)
    /// A fact, read only.
    case info
    /// Another page; its id.
    case link(String)

    var kind: String {
        switch self {
        case .looks: return "looks"
        case .choice: return "choice"
        case .segments: return "segments"
        case .swatches: return "swatches"
        case .papers: return "papers"
        case .slider: return "slider"
        case .toggle: return "toggle"
        case .text: return "text"
        case .action: return "action"
        case .info: return "info"
        case .link: return "link"
        }
    }

    var options: [iTermSettingsOption] {
        switch self {
        case .looks(let options), .choice(let options), .segments(let options), .swatches(let options), .papers(let options):
            return options
        default:
            return []
        }
    }

    /// A value can be set from the page.
    var isSettable: Bool {
        switch self {
        case .action, .info, .link: return false
        default: return true
        }
    }
}

/// A page of Settings, as the index lists it.
struct iTermSettingsPage: Equatable {
    let id: String
    let group: String
    let title: String
    let detail: String
    let glyph: String
}

/// One setting.
struct iTermSettingsRow {
    let key: String
    let page: String
    /// A heading within the page; "" for none.
    var section = ""
    let title: String
    var detail = ""
    let control: iTermSettingsControl
    /// The value now: a String, a Double or a Bool, as the control takes.
    var value: Any?
    /// A fact shown with the control, in mono: a path, a state, a shortcut.
    var meta = ""
    /// Sets a checked value. Only settable controls have one.
    var set: ((Any) -> Void)?
    /// Does the action. Only actions have one.
    var perform: (() -> Void)?

    init(key: String, page: String, section: String = "", title: String, detail: String = "",
         control: iTermSettingsControl, value: Any? = nil, meta: String = "",
         set: ((Any) -> Void)? = nil, perform: (() -> Void)? = nil) {
        self.key = key
        self.page = page
        self.section = section
        self.title = title
        self.detail = detail
        self.control = control
        self.value = value
        self.meta = meta
        self.set = set
        self.perform = perform
    }
}

/// Why a value from the page was not set.
enum iTermSettingsRefusal: Error, Equatable {
    case unknownKey
    case notSettable
    case wrongType
    case notAnOption
    case outOfRange
    case tooLong(Int)
    case notOneLine

    var message: String {
        switch self {
        case .unknownKey: return "That setting is no longer here."
        case .notSettable: return "That setting can’t be changed here."
        case .wrongType, .notAnOption: return "That isn’t one of this setting’s choices."
        case .outOfRange: return "That is outside this setting’s range."
        case .tooLong(let limit): return "This is \(limit) characters at most."
        case .notOneLine: return "This is one line, without tabs or line breaks."
        }
    }
}

enum iTermWorkspaceSettingsModel {
    /// The index's groups, in order.
    static let groups = ["You", "Work", "Projects", "More"]

    /// `raw` as `control` stores it, or why it is refused. A web page's
    /// booleans and numbers arrive as NSNumber; a boolean is never a number
    /// here, nor a number a boolean.
    static func normalize(_ raw: Any?, for control: iTermSettingsControl) -> Result<Any, iTermSettingsRefusal> {
        guard control.isSettable else {
            return .failure(.notSettable)
        }
        guard let raw else {
            return .failure(.wrongType)
        }
        switch control {
        case .looks(let options), .choice(let options), .segments(let options), .swatches(let options), .papers(let options):
            guard let text = raw as? String, !isBoolean(raw) else {
                return .failure(.wrongType)
            }
            guard options.contains(where: { $0.value == text }) else {
                return .failure(.notAnOption)
            }
            return .success(text)
        case .slider(let min, let max, let step, _):
            guard !isBoolean(raw), let number = (raw as AnyObject) as? NSNumber, !(raw is String) else {
                return .failure(.wrongType)
            }
            let value = number.doubleValue
            guard value.isFinite else {
                return .failure(.wrongType)
            }
            let tolerance = step / 1000
            guard value >= min - tolerance, value <= max + tolerance else {
                return .failure(.outOfRange)
            }
            let stepped = step > 0 ? min + (((value - min) / step).rounded() * step) : value
            return .success(Swift.min(max, Swift.max(min, stepped)))
        case .toggle:
            guard isBoolean(raw), let flag = raw as? Bool else {
                return .failure(.wrongType)
            }
            return .success(flag)
        case .text(_, let maxLength):
            guard let text = raw as? String, !isBoolean(raw) else {
                return .failure(.wrongType)
            }
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            guard trimmed.rangeOfCharacter(from: .controlCharacters) == nil,
                  trimmed.rangeOfCharacter(from: .newlines) == nil else {
                return .failure(.notOneLine)
            }
            guard trimmed.count <= maxLength else {
                return .failure(.tooLong(maxLength))
            }
            return .success(trimmed)
        case .action, .info, .link:
            return .failure(.notSettable)
        }
    }

    /// Checks `raw` against the row named `key` in `rows`, then sets it.
    @discardableResult
    static func apply(_ raw: Any?, key: String, in rows: [iTermSettingsRow]) -> iTermSettingsRefusal? {
        guard let row = rows.first(where: { $0.key == key }) else {
            return .unknownKey
        }
        guard let set = row.set else {
            return .notSettable
        }
        switch normalize(raw, for: row.control) {
        case .success(let value):
            set(value)
            return nil
        case .failure(let refusal):
            return refusal
        }
    }

    /// Does the action named `key` in `rows`.
    @discardableResult
    static func perform(key: String, in rows: [iTermSettingsRow]) -> iTermSettingsRefusal? {
        guard let row = rows.first(where: { $0.key == key }) else {
            return .unknownKey
        }
        guard case .action = row.control, let perform = row.perform else {
            return .notSettable
        }
        perform()
        return nil
    }

    /// A page as the index draws it.
    static func encode(_ page: iTermSettingsPage) -> [String: Any] {
        return ["id": page.id, "group": page.group, "title": page.title, "detail": page.detail, "glyph": page.glyph]
    }

    /// A row as the page draws it. Values the page cannot draw are left out.
    static func encode(_ row: iTermSettingsRow) -> [String: Any] {
        var out: [String: Any] = [
            "key": row.key,
            "page": row.page,
            "section": row.section,
            "title": row.title,
            "detail": row.detail,
            "control": row.control.kind,
            "meta": row.meta,
        ]
        let options = row.control.options
        if !options.isEmpty {
            out["options"] = options.map { ["value": $0.value, "title": $0.title] }
        }
        switch row.control {
        case .slider(let min, let max, let step, let unit):
            out["min"] = min
            out["max"] = max
            out["step"] = step
            out["unit"] = unit
        case .text(let placeholder, let maxLength):
            out["placeholder"] = placeholder
            out["maxLength"] = maxLength
        case .action(let title):
            out["actionTitle"] = title
        case .link(let page):
            out["link"] = page
        default:
            break
        }
        if let value = row.value {
            if let text = value as? String, !isBoolean(value) {
                out["value"] = text
            } else if isBoolean(value), let flag = value as? Bool {
                out["value"] = flag
            } else if let number = (value as AnyObject) as? NSNumber, number.doubleValue.isFinite {
                out["value"] = number.doubleValue
            }
        }
        return out
    }

    /// A shortcut as the menus write it: ⌃⌥⇧⌘ then the key.
    static func shortcut(key: String, control: Bool, option: Bool, shift: Bool, command: Bool) -> String {
        guard !key.isEmpty else {
            return ""
        }
        var out = ""
        if control { out += "⌃" }
        if option { out += "⌥" }
        // An upper-case key equivalent already implies Shift.
        let implied = key.count == 1 && key.uppercased() == key && key.lowercased() != key
        if shift || implied { out += "⇧" }
        if command { out += "⌘" }
        switch key {
        case "\r": out += "↩"
        case "\u{1b}": out += "⎋"
        case "\t": out += "⇥"
        case " ": out += "Space"
        default: out += key.uppercased()
        }
        return out
    }

    private static func isBoolean(_ value: Any) -> Bool {
        return CFGetTypeID(value as AnyObject) == CFBooleanGetTypeID()
    }
}
