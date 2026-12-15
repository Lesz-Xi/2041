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

    /// True for every page Sumi serves as its own (today, documents).
    @objc(isSumiPageURLString:)
    static func isSumiPageURLString(_ urlString: String?) -> Bool {
        return isDocumentURLString(urlString)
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
