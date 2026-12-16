//
//  iTermSumiPages.swift
//  iTerm2
//
//  Sumi's own pages, served by the browser stack under iterm2-about:. A Sumi
//  page isn't browsing: it opens in a tab without the browser's toolbar, needs
//  no browser plugin, and can't navigate anywhere but another Sumi page
//  (docs/plans/2026-12-15-chat-mode.md, Phase 1).
//
//  Foundation only, so tests/aurelian_document_native.swift can compile it alone.
//

import Foundation

@objc(iTermSumiPages)
final class iTermSumiPages: NSObject {
    static let scheme = "iterm2-about"
    static let documentPrefix = "iterm2-about:document?path="
    static let chatPrefix = "iterm2-about:chat?id="
    /// A window's chats in one page (one page per window, sumi-electron.md §7).
    static let chatsPrefix = "iterm2-about:chats?window="

    /// Kept as they are inside the query; everything else is percent-encoded,
    /// so &, =, +, # and spaces in a file name can't change the URL's meaning.
    private static let pathAllowed = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~/")

    private static let markdownExtensions: Set<String> = ["md", "markdown", "mdown", "mkd", "mkdn"]

    /// The page that shows the file at `path` as a document, or nil when the
    /// path isn't one a document can show (relative, or with . or .. parts).
    @objc(documentURLStringForPath:)
    static func documentURLString(forPath path: String) -> String? {
        guard isUsablePath(path),
              let encoded = path.addingPercentEncoding(withAllowedCharacters: pathAllowed) else {
            return nil
        }
        return documentPrefix + encoded
    }

    /// The file a document page shows; nil for anything that isn't exactly a
    /// document page this class could have made. A fragment is ignored.
    @objc(documentPathFromURLString:)
    static func documentPath(fromURLString urlString: String?) -> String? {
        guard let urlString, urlString.hasPrefix(documentPrefix) else {
            return nil
        }
        var encoded = Substring(urlString.dropFirst(documentPrefix.count))
        if let hash = encoded.firstIndex(of: "#") {
            encoded = encoded[..<hash]
        }
        guard !encoded.contains("&"),
              let path = String(encoded).removingPercentEncoding,
              isUsablePath(path) else {
            return nil
        }
        return path
    }

    @objc(isDocumentURLString:)
    static func isDocumentURLString(_ urlString: String?) -> Bool {
        return documentPath(fromURLString: urlString) != nil
    }

    /// The page of the chat with this id (a UUID), or nil for anything else.
    @objc(chatURLStringForID:)
    static func chatURLString(forID id: String) -> String? {
        guard UUID(uuidString: id) != nil else {
            return nil
        }
        return chatPrefix + id.uppercased()
    }

    /// The chat a chat page shows; nil for anything that isn't exactly one.
    @objc(chatIDFromURLString:)
    static func chatID(fromURLString urlString: String?) -> String? {
        guard let urlString, urlString.hasPrefix(chatPrefix) else {
            return nil
        }
        var id = Substring(urlString.dropFirst(chatPrefix.count))
        if let hash = id.firstIndex(of: "#") {
            id = id[..<hash]
        }
        guard let uuid = UUID(uuidString: String(id)), uuid.uuidString == id else {
            return nil
        }
        return uuid.uuidString
    }

    /// The page holding a window's chats, by the window's id (a UUID).
    @objc(chatsURLStringForWindowID:)
    static func chatsURLString(forWindowID id: String) -> String? {
        guard UUID(uuidString: id) != nil else {
            return nil
        }
        return chatsPrefix + id.uppercased()
    }

    /// The window a chats page belongs to; nil for anything that isn't exactly one.
    static func chatsWindowID(fromURLString urlString: String?) -> String? {
        guard let urlString, urlString.hasPrefix(chatsPrefix) else {
            return nil
        }
        let id = String(urlString.dropFirst(chatsPrefix.count))
        guard let uuid = UUID(uuidString: id), uuid.uuidString == id else {
            return nil
        }
        return uuid.uuidString
    }

    /// True for every page Sumi serves as its own: documents, chats and a window's chats.
    @objc(isSumiPageURLString:)
    static func isSumiPageURLString(_ urlString: String?) -> Bool {
        return isDocumentURLString(urlString) || chatID(fromURLString: urlString) != nil
            || chatsWindowID(fromURLString: urlString) != nil
    }

    /// True when a command holds a line break of any kind. "\r\n" is one
    /// Character in Swift, so this looks at scalars, not characters.
    static func spansLines(_ command: String) -> Bool {
        return command.unicodeScalars.contains { CharacterSet.newlines.contains($0) }
    }

    /// A command a chat page asks to have typed into a terminal (Open in
    /// terminal): typed, never run. Nil when it spans lines, since a line
    /// break would run it; otherwise without control characters, which a
    /// shell's line editor would act on, and trimmed.
    static func typeableCommand(_ command: String) -> String? {
        if spansLines(command) {
            return nil
        }
        let kept = command.unicodeScalars.filter { scalar in
            !(scalar.value < 0x20 || scalar.value == 0x7F || (0x80...0x9F).contains(scalar.value))
        }
        let text = String(String.UnicodeScalarView(kept)).trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : text
    }

    /// A file a chat names, as an absolute path. An agent may name one
    /// relative to the chat's folder (Twin-Sparrow's write does, and the
    /// receipt shows it as said) or from home. Nil when it can't be a path.
    static func filePath(_ path: String, inFolder folder: String) -> String? {
        guard !path.isEmpty, path.count <= 4096, !path.contains("\0"), folder.hasPrefix("/") else {
            return nil
        }
        let absolute: String
        if path.hasPrefix("/") {
            absolute = path
        } else if path == "~" || path.hasPrefix("~/") {
            absolute = (path as NSString).expandingTildeInPath
        } else {
            absolute = (folder as NSString).appendingPathComponent(path)
        }
        let standardized = (absolute as NSString).standardizingPath
        return standardized.hasPrefix("/") ? standardized : nil
    }

    /// Files the file tree opens as a Document tab rather than in the sidecar.
    @objc(isMarkdownPath:)
    static func isMarkdownPath(_ path: String) -> Bool {
        return markdownExtensions.contains((path as NSString).pathExtension.lowercased())
    }

    private static func isUsablePath(_ path: String) -> Bool {
        guard path.hasPrefix("/"), path.count > 1, !path.contains("\0") else {
            return false
        }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
        return !parts.contains { $0 == "." || $0 == ".." }
    }
}
