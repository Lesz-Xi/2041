//
//  ContextWorkIDs.swift
//  iTerm2SharedARC
//
//  Opaque identifiers for Context work records. Cwd, title, model name,
//  and timestamps must never be used as merge keys.
//

import CryptoKit
import Foundation

struct ContextWorkID: Hashable, Codable, RawRepresentable, CustomStringConvertible {
    let rawValue: String
    var description: String { rawValue }

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static func minted(prefix: String) -> ContextWorkID {
        ContextWorkID(rawValue: "\(prefix):\(UUID().uuidString)")
    }

    static func sourceObservation(directory: String) -> ContextWorkID {
        ContextWorkID(rawValue: "sourceobs:\(ContextWorkHash.sha256Hex(directory.utf8Data).prefix(16))")
    }
}

struct ContextRunID: Hashable, Codable, RawRepresentable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
}

struct ContextStepID: Hashable, Codable, RawRepresentable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
}

struct ContextAttemptID: Hashable, Codable, RawRepresentable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
}

struct ContextEventID: Hashable, Codable, RawRepresentable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
}

struct ContextEvidenceID: Hashable, Codable, RawRepresentable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
}

struct ContextSourceID: Hashable, Codable, RawRepresentable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
}

enum ContextWorkHash {
    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

private extension String {
    var utf8Data: Data { Data(utf8) }
}
