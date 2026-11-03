import Foundation

/// Backing is identity, not a writable flag on a managed entry. Only one directory level is exposed.
enum ArtifactShelfLocation: Equatable {
    case managed(parent: UUID?)
    case project(ArtifactProjectFolderBinding)
    var isManaged: Bool { if case .managed = self { return true }; return false }
}
