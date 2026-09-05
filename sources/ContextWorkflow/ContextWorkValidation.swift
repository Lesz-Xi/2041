//
//  ContextWorkValidation.swift
//  iTerm2SharedARC
//
//  Size limits, redaction, and path-scope checks. Imported bytes are untrusted.
//

import Foundation

enum ContextWorkLimits {
    static let maxEventBytes = 256 * 1024
    static let maxReportBytes = 5 * 1024 * 1024
}

enum ContextWorkRedaction {
    private static let secretKeyFragments = [
        "prompt", "argument", "reasoning", "secret", "api_key", "apikey",
        "token", "password", "plaintext", "private_key", "authorization"
    ]

    static func shouldRedact(key: String) -> Bool {
        let lowered = key.lowercased()
        if lowered == "content" || lowered == "contents" || lowered == "payload" {
            return true
        }
        return secretKeyFragments.contains { lowered.contains($0) }
    }

    /// Returns a copy with secret-shaped keys replaced by a redaction marker.
    static func redactJSONObject(_ object: Any) -> Any {
        switch object {
        case let dict as [String: Any]:
            var out: [String: Any] = [:]
            out.reserveCapacity(dict.count)
            for (key, value) in dict {
                if shouldRedact(key: key) {
                    out[key] = "<redacted>"
                } else {
                    out[key] = redactJSONObject(value)
                }
            }
            return out
        case let array as [Any]:
            return array.map { redactJSONObject($0) }
        default:
            return object
        }
    }
}

enum ContextWorkPathScope {
    /// Resolve symlinks and require the path to remain inside one of `allowedRoots`.
    static func validateAccess(path: String, allowedRoots: [String]) throws -> String {
        guard !path.isEmpty else {
            throw ContextIngestError(code: .rejectedPath, message: "Empty path")
        }
        if path.hasPrefix("http://") || path.hasPrefix("https://") || path.hasPrefix("file:") {
            throw ContextIngestError(code: .rejectedPath, message: "Network and file URLs are not followed")
        }
        let expanded = (path as NSString).expandingTildeInPath
        let resolved = URL(fileURLWithPath: expanded).resolvingSymlinksInPath().path
        let fm = FileManager.default
        var isDir: ObjCBool = false
        if !fm.fileExists(atPath: resolved, isDirectory: &isDir) {
            throw ContextIngestError(code: .unreadable, message: "Path is missing: \(resolved)")
        }
        let allowed = allowedRoots.map { root -> String in
            let r = URL(fileURLWithPath: (root as NSString).expandingTildeInPath)
                .resolvingSymlinksInPath().path
            return r.hasSuffix("/") ? r : r + "/"
        }
        let candidate = resolved.hasSuffix("/") || isDir.boolValue ? resolved + (resolved.hasSuffix("/") ? "" : "/") : resolved
        let ok = allowed.contains { root in
            candidate == String(root.dropLast()) || candidate.hasPrefix(root) || resolved == String(root.dropLast())
        }
        if !ok {
            throw ContextIngestError(code: .rejectedPath, message: "Path is outside the granted import scope")
        }
        return resolved
    }
}

enum ContextWorkJSON {
    static func parseObject(data: Data, limit: Int, label: String) throws -> [String: Any] {
        if data.count > limit {
            throw ContextIngestError(
                code: .oversized,
                message: "\(label) exceeds \(limit) bytes")
        }
        if data.isEmpty {
            throw ContextIngestError(code: .empty, message: "\(label) is empty")
        }
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch {
            throw ContextIngestError(code: .malformed, message: "\(label) is not valid JSON")
        }
        guard let dict = object as? [String: Any] else {
            throw ContextIngestError(code: .malformed, message: "\(label) is not a JSON object")
        }
        return ContextWorkRedaction.redactJSONObject(dict) as? [String: Any] ?? dict
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data, limit: Int, label: String) throws -> T {
        if data.count > limit {
            throw ContextIngestError(code: .oversized, message: "\(label) exceeds \(limit) bytes")
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            if let date = ContextWorkJSON.parseISO8601(string) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Bad date")
        }
        do {
            return try decoder.decode(T.self, from: data)
        } catch let ingest as ContextIngestError {
            throw ingest
        } catch {
            throw ContextIngestError(code: .malformed, message: "\(label) failed typed decode")
        }
    }

    static func parseISO8601(_ string: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: string) {
            return date
        }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: string)
    }

    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(value)
    }
}
