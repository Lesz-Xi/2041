// Text creation is bounded data, not an editor, import of a directory, or document execution.
import Foundation
import CryptoKit
import Darwin

enum ArtifactTextKind: String {
    case markdown, text
    var fileExtension: String { self == .markdown ? "md" : "txt" }
    var title: String { self == .markdown ? "New Markdown" : "New Text" }
}

struct ArtifactTextDocument {
    static let maximumBytes = 512 * 1024
    let name: String
    let data: Data
    var digest: String { ArtifactFileBytes.digest(data) }

    static func filename(_ raw: String, kind: ArtifactTextKind) throws -> String {
        let canonical = raw.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard raw.utf8.elementsEqual(canonical.utf8), !raw.isEmpty, !raw.hasSuffix("."),
              raw != ".", raw != "..", !raw.contains("/"), !raw.contains(":"),
              !raw.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw ArtifactStoreError(message: "Choose a filename without traversal, slashes, control characters or hidden normalization.")
        }
        let ext = (raw as NSString).pathExtension
        guard ext.isEmpty || ext.lowercased() == kind.fileExtension else {
            throw ArtifactStoreError(message: "This action creates .\(kind.fileExtension) files. Use the matching action for .\(ext).")
        }
        let name = ext.isEmpty ? raw + "." + kind.fileExtension : raw
        guard name.utf8.count <= 240 else { throw ArtifactStoreError(message: "The final filename must fit in 240 UTF-8 bytes.") }
        return name
    }
    init(name: String, kind: ArtifactTextKind, content: String) throws {
        self.name = try Self.filename(name, kind: kind)
        guard content.utf8.count <= Self.maximumBytes else {
            throw ArtifactStoreError(message: "Create at most 512 KiB of UTF-8 text. The draft was not saved.")
        }
        data = Data(content.utf8)
    }
}

/// Writes and verifies bytes on a caller-owned new descriptor. Does not choose a destination or commit metadata.
/// Publication and permissions remain with the managed/project authority, respectively.
enum ArtifactFileBytes {
    static func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    static func writeAll(_ raw: UnsafeRawBufferPointer, to descriptor: Int32) throws {
        var offset = 0
        while offset < raw.count {
            guard let base = raw.baseAddress else { throw ArtifactStoreError(message: "Payload buffer unavailable.") }
            let count = Darwin.write(descriptor, base.advanced(by: offset), raw.count - offset)
            if count < 0 && errno == EINTR { continue }
            guard count > 0 else { throw ArtifactStoreError(message: "Could not write the new file. Check available disk space.") }
            offset += count
        }
    }
    static func writeVerified(_ data: Data, to descriptor: Int32) throws {
        try data.withUnsafeBytes { try writeAll($0, to: descriptor) }
        guard fsync(descriptor) == 0, lseek(descriptor, 0, SEEK_SET) == 0 else {
            throw ArtifactStoreError(message: "Could not flush or verify the new file.")
        }
        var readBack = Data(), buffer = [UInt8](repeating: 0, count: min(65_536, max(1, data.count + 1)))
        while readBack.count <= data.count {
            let count = Darwin.read(descriptor, &buffer, min(buffer.count, data.count + 1 - readBack.count))
            if count < 0 && errno == EINTR { continue }
            guard count >= 0 else { throw ArtifactStoreError(message: "Could not verify the new file.") }
            if count == 0 { break }
            readBack.append(contentsOf: buffer.prefix(count))
        }
        guard readBack == data else { throw ArtifactStoreError(message: "The new file failed byte verification. Nothing was published.") }
    }
}
