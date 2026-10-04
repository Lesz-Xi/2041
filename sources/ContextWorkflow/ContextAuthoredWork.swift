// Native authorship foundations. Not a producer event, executor, or Web API.
import Foundation

struct AuthoredWorkKey: Codable, Hashable {
    let projectID: UUID
    let workID: ContextWorkID

    static func minted(projectID: UUID) -> Self {
        Self(projectID: projectID, workID: .minted(prefix: "authored"))
    }

    var storageKey: String { projectID.uuidString + "/" + workID.rawValue }
}

struct AuthoredWorkVersion: Codable, Equatable {
    let value: UInt64
    init(_ value: UInt64) { self.value = value }
    init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let value = UInt64(text), String(value) == text else { throw AuthoredWorkError.invalidVersion }
        self.value = value
    }
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(String(value))
    }
    func advanced() throws -> Self {
        guard value < UInt64.max else { throw AuthoredWorkError.invalidVersion }
        return Self(value + 1)
    }
}

enum AuthoredWorkError: String, Error, Codable {
    case invalidVersion, invalidContent, wrongProject, missingTarget, conflict
    case idempotencyConflict, deletedTarget, unsupportedSchema, corruptStore, storageUnavailable
    case observationUnavailable, ambiguousObservation, staleContext, dirtyEditor
}

// Native admission holds its source snapshot stable through publication/lookup. Implementations
// must never call back into the authored store while holding their lock (store -> admission order).
// A decoded alias, producer label, or human choice alone is not an admission proof.
protocol AuthoredObservationAdmissionChecking: AnyObject {
    func withAdmittedObservation<T>(_ alias: AuthoredObservationAlias,
                                   _ operation: () throws -> T) throws -> T
    func discardValidatedReadReuse()
}
extension AuthoredObservationAdmissionChecking {
    // In-memory admission catalogs are authoritative fixture data, not a discardable read cache.
    func discardValidatedReadReuse() {}
}

enum AuthoredRecordKind: String, Codable { case mandate, continuity, comparison }
enum AuthoredContinuityKind: String, Codable { case decision, correction; case openQuestion = "open_question" }
enum AuthoredComparisonResult: String, Codable { case concluded, inconclusive; case notComparable = "not_comparable" }
enum AuthoredDispositionDecision: String, Codable {
    case acceptedIntent = "accepted_intent"
    case acceptedComparison = "accepted_comparison"
    case rejected, deferred, withdrawn
    func permits(_ kind: AuthoredRecordKind) -> Bool {
        switch self {
        case .acceptedIntent: return kind == .mandate
        case .acceptedComparison: return kind == .comparison
        case .rejected, .deferred, .withdrawn: return kind != .continuity
        }
    }
}

struct AuthoredObservationAlias: Codable, Hashable {
    let projectID: UUID
    let nativeAssociationID: UUID
    let sourceNamespace: String
    let externalWorkID: String
    // Qualified by native association, not a caller's producer label or cwd.
    var storageKey: String {
        let values = [projectID.uuidString, nativeAssociationID.uuidString, sourceNamespace, externalWorkID]
        return values.map { "\($0.utf8.count):\($0)" }.joined()
    }
    func validate() throws {
        try AuthoredWorkCodec.text(sourceNamespace, maximum: 1024, required: true)
        try AuthoredWorkCodec.text(externalWorkID, maximum: 1024, required: true)
    }
    static func decodeStorageKey(_ key: String) throws -> Self {
        guard key.utf8.count <= 2200 else { throw AuthoredWorkError.corruptStore }
        let bytes = Array(key.utf8)
        var cursor = 0
        var fields: [String] = []
        for _ in 0..<4 {
            let start = cursor
            while cursor < bytes.count && bytes[cursor] >= 48 && bytes[cursor] <= 57 { cursor += 1 }
            guard cursor > start, cursor - start <= 4, cursor < bytes.count, bytes[cursor] == 58,
                  let text = String(bytes: bytes[start..<cursor], encoding: .utf8),
                  let count = Int(text), String(count) == text else { throw AuthoredWorkError.corruptStore }
            cursor += 1
            guard count <= bytes.count - cursor,
                  let field = String(bytes: bytes[cursor..<(cursor + count)], encoding: .utf8) else {
                throw AuthoredWorkError.corruptStore
            }
            fields.append(field)
            cursor += count
        }
        guard cursor == bytes.count, let project = UUID(uuidString: fields[0]),
              let association = UUID(uuidString: fields[1]) else { throw AuthoredWorkError.corruptStore }
        let alias = Self(projectID: project, nativeAssociationID: association,
                         sourceNamespace: fields[2], externalWorkID: fields[3])
        do { try alias.validate() } catch { throw AuthoredWorkError.corruptStore }
        guard alias.storageKey == key else { throw AuthoredWorkError.corruptStore }
        return alias
    }
}

struct AuthoredSupportReference: Codable, Equatable {
    let projectID: UUID
    let nativeSourceID: UUID
    let locator: String
    let digest: String?
    let digestScope: String?
}

struct AuthoredRevisionReference: Codable, Equatable {
    let work: AuthoredWorkKey
    let recordID: UUID
    let revisionID: UUID
    let kind: AuthoredRecordKind
    let digest: String
}

struct AuthoredMandate: Codable, Equatable {
    let purpose: String
    var inScope: [String] = []
    var exclusions: [String] = []
    var acceptanceEvidence: [String] = []
    var reviewExpectations: [String] = []
    var support: [AuthoredSupportReference] = []
}

struct AuthoredContinuity: Codable, Equatable {
    let kind: AuthoredContinuityKind
    let statement: String
    var support: [AuthoredSupportReference] = []
    var limitations: [String] = []
    var supersedes: AuthoredRevisionReference?
    var resolves: AuthoredRevisionReference?
}

struct AuthoredComparison: Codable, Equatable {
    let question: String
    var baseline: AuthoredSupportReference?
    var variant: AuthoredSupportReference?
    var conditions: [String] = []
    var observedDifferences: [String] = []
    var interpretation: String = ""
    var limitations: [String] = []
    var result: AuthoredComparisonResult?
    var readyForReview: Bool {
        baseline != nil && variant != nil && result != nil && !interpretation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

enum AuthoredContent: Codable, Equatable {
    case mandate(AuthoredMandate)
    case continuity(AuthoredContinuity)
    case comparison(AuthoredComparison)
    var kind: AuthoredRecordKind {
        switch self { case .mandate: return .mandate; case .continuity: return .continuity; case .comparison: return .comparison }
    }
    func validate(projectID: UUID) throws {
        var references: [AuthoredSupportReference] = []
        switch self {
        case .mandate(let value):
            try AuthoredWorkCodec.text(value.purpose, maximum: 8192, required: true)
            for list in [value.inScope, value.exclusions, value.acceptanceEvidence, value.reviewExpectations] { try AuthoredWorkCodec.list(list) }
            references = value.support
        case .continuity(let value):
            try AuthoredWorkCodec.text(value.statement, maximum: 8192, required: true)
            try AuthoredWorkCodec.list(value.limitations)
            guard value.supersedes == nil || value.kind == .correction,
                  value.kind != .correction || value.supersedes != nil,
                  value.supersedes == nil || value.resolves == nil else { throw AuthoredWorkError.invalidContent }
            references = value.support
        case .comparison(let value):
            try AuthoredWorkCodec.text(value.question, maximum: 8192, required: true)
            try AuthoredWorkCodec.text(value.interpretation, maximum: 8192)
            for list in [value.conditions, value.observedDifferences, value.limitations] { try AuthoredWorkCodec.list(list) }
            references = [value.baseline, value.variant].compactMap { $0 }
        }
        guard references.count <= 32 else { throw AuthoredWorkError.invalidContent }
        for reference in references {
            guard reference.projectID == projectID else { throw AuthoredWorkError.wrongProject }
            try AuthoredWorkCodec.text(reference.locator, maximum: 4096, required: true)
            if let digest = reference.digest {
                guard digest.count == 64, digest.allSatisfy({ $0.isHexDigit && !$0.isUppercase }), reference.digestScope != nil else { throw AuthoredWorkError.invalidContent }
            }
            if let scope = reference.digestScope {
                guard ["fileBytes", "workingSetSignature", "redactedPayload"].contains(scope) else { throw AuthoredWorkError.invalidContent }
            }
        }
        guard try AuthoredWorkCodec.encode(self).count <= 131072 else { throw AuthoredWorkError.invalidContent }
    }
}

struct AuthoredRevision: Codable, Equatable {
    let reference: AuthoredRevisionReference
    let body: Data
    let previousRevisionID: UUID?
    let authoredAt: Date
    // Byte identity is not actor authentication or semantic support.
    func decodedContent() throws -> AuthoredContent {
        guard reference.digest == ContextWorkHash.sha256Hex(body), body.count <= 131072 else { throw AuthoredWorkError.corruptStore }
        let content = try JSONDecoder().decode(AuthoredContent.self, from: body)
        guard content.kind == reference.kind else { throw AuthoredWorkError.corruptStore }
        try content.validate(projectID: reference.work.projectID)
        return content
    }
}

struct AuthoredDisposition: Codable, Equatable {
    let id: UUID
    let target: AuthoredRevisionReference
    let decision: AuthoredDispositionDecision
    let recordedAt: Date
}

struct AuthoredWorkState: Codable, Equatable {
    let key: AuthoredWorkKey
    let title: String
    var version = AuthoredWorkVersion(0)
    var revisions: [String: AuthoredRevision] = [:]
    var heads: [String: UUID] = [:]
    var mandateRecordID: UUID?
    var dispositions: [AuthoredDisposition] = []
    var activeContinuity: Set<UUID> = []
    var nextDecision: UUID?
    var deletedRecords: Set<UUID> = []
    var archived = false

    func revision(_ reference: AuthoredRevisionReference) throws -> AuthoredRevision {
        guard reference.work == key else { throw AuthoredWorkError.wrongProject }
        guard !deletedRecords.contains(reference.recordID) else { throw AuthoredWorkError.deletedTarget }
        guard let value = revisions[reference.revisionID.uuidString], value.reference == reference else { throw AuthoredWorkError.missingTarget }
        return value
    }
    func currentDisposition(for reference: AuthoredRevisionReference) -> AuthoredDisposition? {
        guard heads[reference.recordID.uuidString] == reference.revisionID else { return nil }
        return dispositions.last { $0.target == reference }
    }
    func validate() throws {
        try AuthoredWorkCodec.text(title, maximum: 512, required: true)
        for (id, revision) in revisions {
            guard id == revision.reference.revisionID.uuidString, revision.reference.work == key,
                  !deletedRecords.contains(revision.reference.recordID) else { throw AuthoredWorkError.corruptStore }
            _ = try revision.decodedContent()
            if let previous = revision.previousRevisionID {
                guard let prior = revisions[previous.uuidString], prior.reference.recordID == revision.reference.recordID else { throw AuthoredWorkError.corruptStore }
            }
        }
        var complete: Set<UUID> = []
        for revision in revisions.values {
            var cursor: UUID? = revision.reference.revisionID
            var visiting: Set<UUID> = []
            while let id = cursor, !complete.contains(id) {
                guard visiting.insert(id).inserted, let node = revisions[id.uuidString] else { throw AuthoredWorkError.corruptStore }
                cursor = node.previousRevisionID
            }
            complete.formUnion(visiting)
        }
        if let record = mandateRecordID {
            guard let id = heads[record.uuidString], revisions[id.uuidString]?.reference.kind == .mandate else { throw AuthoredWorkError.corruptStore }
        }
        for (record, head) in heads {
            guard let revision = revisions[head.uuidString], revision.reference.recordID.uuidString == record else { throw AuthoredWorkError.corruptStore }
        }
        for id in activeContinuity {
            guard let revision = revisions[id.uuidString], revision.reference.kind == .continuity,
                  heads[revision.reference.recordID.uuidString] == id else { throw AuthoredWorkError.corruptStore }
        }
        if let nextDecision = nextDecision, !activeContinuity.contains(nextDecision) { throw AuthoredWorkError.corruptStore }
        for disposition in dispositions {
            _ = try revision(disposition.target)
            guard disposition.decision.permits(disposition.target.kind) else { throw AuthoredWorkError.corruptStore }
        }
    }
}

enum AuthoredMutation: Codable, Equatable {
    case create(title: String)
    case saveMandate(AuthoredMandate, accept: Bool, expectedHead: AuthoredRevisionReference?)
    case review(AuthoredRevisionReference, AuthoredDispositionDecision)
    case retain(AuthoredContinuity, designateNext: Bool)
    case saveComparison(AuthoredComparison, recordID: UUID?, expectedHead: AuthoredRevisionReference?, review: Bool)
    case designateNext(AuthoredRevisionReference)
    case withdraw(AuthoredRevisionReference)
    case deleteRecord(AuthoredRevisionReference)
    case archive(Bool)
    case associate(AuthoredObservationAlias)
}

struct AuthoredRequest: Codable, Equatable {
    let id: UUID
    let work: AuthoredWorkKey
    let expectedVersion: AuthoredWorkVersion
    let mutation: AuthoredMutation
}

struct AuthoredReceipt: Codable, Equatable {
    let requestID: UUID
    let work: AuthoredWorkKey
    let version: AuthoredWorkVersion
    let references: [AuthoredRevisionReference]
    let committedAt: Date
}

struct AuthoredStoredReceipt: Codable {
    let fingerprint: String
    let receipt: AuthoredReceipt
    var invalidated = false
}

struct AuthoredLedger: Codable {
    let schema: String
    init() { schema = "aurelian.authored-work.checkpoint.v1" }
    var works: [String: AuthoredWorkState] = [:]
    var aliases: [String: AuthoredWorkKey] = [:]
    var receipts: [String: AuthoredStoredReceipt] = [:]
    func validate() throws {
        for (key, work) in works {
            guard key == work.key.storageKey else { throw AuthoredWorkError.corruptStore }
            try work.validate()
        }
        for (aliasKey, work) in aliases {
            let alias = try AuthoredObservationAlias.decodeStorageKey(aliasKey)
            guard alias.projectID == work.projectID, works[work.storageKey]?.key == work else {
                throw AuthoredWorkError.corruptStore
            }
        }
        for (id, stored) in receipts {
            let receipt = stored.receipt
            guard id == receipt.requestID.uuidString,
                  let work = works[receipt.work.storageKey], work.key == receipt.work,
                  receipt.version.value > 0, receipt.version.value <= work.version.value,
                  receipt.references.allSatisfy({ $0.work == receipt.work }) else {
                throw AuthoredWorkError.corruptStore
            }
            // Deleted receipts retain bookkeeping, not access to removed revision bodies.
            if !stored.invalidated {
                for reference in receipt.references { _ = try work.revision(reference) }
            }
        }
    }
}

enum AuthoredWorkCodec {
    static let maximumLedgerBytes = 64 * 1024 * 1024

    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }
    static func decodeLedger(_ data: Data?) throws -> AuthoredLedger {
        var sample = ContextCheckpointReadSample(enabled: false)
        return try decodeLedger(data, sample: &sample)
    }
    static func decodeLedger(_ data: Data?, sample: inout ContextCheckpointReadSample) throws -> AuthoredLedger {
        guard let data = data else { return AuthoredLedger() }
        guard data.count <= maximumLedgerBytes else { throw AuthoredWorkError.corruptStore }
        let ledger = try sample.measure(.decoding) {
            let header = try JSONDecoder().decode(SchemaHeader.self, from: data)
            guard header.schema == "aurelian.authored-work.checkpoint.v1" else { throw AuthoredWorkError.unsupportedSchema }
            return try JSONDecoder().decode(AuthoredLedger.self, from: data)
        }
        try sample.measure(.validation) { try ledger.validate() }
        return ledger
    }
    private struct SchemaHeader: Decodable { let schema: String }
    static func text(_ value: String, maximum: Int, required: Bool = false) throws {
        guard value.utf8.count <= maximum, !value.contains("\0"),
              !required || !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw AuthoredWorkError.invalidContent }
    }
    static func list(_ values: [String]) throws {
        guard values.count <= 16 else { throw AuthoredWorkError.invalidContent }
        for value in values { try text(value, maximum: 1024) }
    }
}

enum AuthoredWorkReducer {
    static func apply(_ request: AuthoredRequest, to ledger: inout AuthoredLedger) throws -> AuthoredReceipt {
        var state: AuthoredWorkState
        if case .create(let title) = request.mutation {
            guard ledger.works[request.work.storageKey] == nil, request.expectedVersion.value == 0,
                  request.work.workID.rawValue.hasPrefix("authored:"),
                  UUID(uuidString: String(request.work.workID.rawValue.dropFirst(9))) != nil else { throw AuthoredWorkError.conflict }
            try AuthoredWorkCodec.text(title, maximum: 512, required: true)
            state = AuthoredWorkState(key: request.work, title: title)
        } else {
            guard let existing = ledger.works[request.work.storageKey], existing.key == request.work else { throw AuthoredWorkError.missingTarget }
            guard existing.version == request.expectedVersion else { throw AuthoredWorkError.conflict }
            state = existing
        }
        var affected: [AuthoredRevisionReference] = []
        var aliases = ledger.aliases
        var receipts = ledger.receipts
        func add(_ content: AuthoredContent, recordID: UUID, expectedHead: AuthoredRevisionReference? = nil) throws -> AuthoredRevisionReference {
            try content.validate(projectID: state.key.projectID)
            guard !state.deletedRecords.contains(recordID), state.heads[recordID.uuidString] == expectedHead?.revisionID else { throw AuthoredWorkError.conflict }
            if let expectedHead = expectedHead { _ = try state.revision(expectedHead); guard expectedHead.recordID == recordID, expectedHead.kind == content.kind else { throw AuthoredWorkError.missingTarget } }
            let bytes = try AuthoredWorkCodec.encode(content)
            let ref = AuthoredRevisionReference(work: state.key, recordID: recordID, revisionID: UUID(), kind: content.kind, digest: ContextWorkHash.sha256Hex(bytes))
            state.revisions[ref.revisionID.uuidString] = AuthoredRevision(reference: ref, body: bytes, previousRevisionID: expectedHead?.revisionID, authoredAt: Date())
            state.heads[recordID.uuidString] = ref.revisionID
            affected.append(ref)
            return ref
        }
        func review(_ ref: AuthoredRevisionReference, decision: AuthoredDispositionDecision) throws {
            let revision = try state.revision(ref)
            guard state.heads[ref.recordID.uuidString] == ref.revisionID else { throw AuthoredWorkError.conflict }
            guard decision.permits(ref.kind) else { throw AuthoredWorkError.invalidContent }
            if decision == .acceptedComparison {
                guard case .comparison(let comparison) = try revision.decodedContent(), comparison.readyForReview else { throw AuthoredWorkError.invalidContent }
            }
            state.dispositions.append(AuthoredDisposition(id: UUID(), target: ref, decision: decision, recordedAt: Date()))
            if !affected.contains(ref) { affected.append(ref) }
        }
        switch request.mutation {
        case .create: break
        case .saveMandate(let content, let accept, let expectedHead):
            let recordID = state.mandateRecordID ?? UUID()
            let ref = try add(.mandate(content), recordID: recordID, expectedHead: expectedHead)
            state.mandateRecordID = recordID
            if accept { try review(ref, decision: .acceptedIntent) }
        case .review(let ref, let decision): try review(ref, decision: decision)
        case .retain(let content, let designateNext):
            try AuthoredContent.continuity(content).validate(projectID: state.key.projectID)
            if let target = content.supersedes ?? content.resolves {
                let prior = try state.revision(target)
                guard state.activeContinuity.contains(target.revisionID) else { throw AuthoredWorkError.conflict }
                guard case .continuity(let old) = try prior.decodedContent(), content.resolves == nil || old.kind == .openQuestion else { throw AuthoredWorkError.invalidContent }
                state.activeContinuity.remove(target.revisionID)
                if state.nextDecision == target.revisionID { state.nextDecision = nil }
            }
            let ref = try add(.continuity(content), recordID: UUID())
            state.activeContinuity.insert(ref.revisionID)
            if designateNext { state.nextDecision = ref.revisionID }
        case .saveComparison(let content, let existingID, let expectedHead, let shouldReview):
            let ref = try add(.comparison(content), recordID: existingID ?? UUID(), expectedHead: expectedHead)
            if shouldReview { try review(ref, decision: .acceptedComparison) }
        case .designateNext(let ref):
            _ = try state.revision(ref)
            guard state.activeContinuity.contains(ref.revisionID) else { throw AuthoredWorkError.missingTarget }
            state.nextDecision = ref.revisionID
        case .withdraw(let ref):
            _ = try state.revision(ref)
            guard ref.kind == .continuity else { throw AuthoredWorkError.invalidContent }
            state.activeContinuity.remove(ref.revisionID)
            if state.nextDecision == ref.revisionID { state.nextDecision = nil }
        case .deleteRecord(let ref):
            _ = try state.revision(ref)
            let removed = Set(state.revisions.values.filter { $0.reference.recordID == ref.recordID }.map { $0.reference.revisionID })
            state.revisions = state.revisions.filter { !removed.contains($0.value.reference.revisionID) }
            state.heads.removeValue(forKey: ref.recordID.uuidString)
            state.activeContinuity.subtract(removed)
            if let next = state.nextDecision, removed.contains(next) { state.nextDecision = nil }
            state.dispositions.removeAll { $0.target.recordID == ref.recordID }
            state.deletedRecords.insert(ref.recordID)
            if state.mandateRecordID == ref.recordID { state.mandateRecordID = nil }
            for (id, stored) in receipts where stored.receipt.references.contains(where: { $0.work == state.key && $0.recordID == ref.recordID }) {
                receipts[id]?.invalidated = true
            }
        case .archive(let value): state.archived = value
        case .associate(let alias):
            try alias.validate()
            guard alias.projectID == state.key.projectID else { throw AuthoredWorkError.wrongProject }
            if let existing = aliases[alias.storageKey], existing != state.key { throw AuthoredWorkError.conflict }
            aliases[alias.storageKey] = state.key
        }
        state.version = try state.version.advanced()
        try state.validate()
        ledger.works[state.key.storageKey] = state
        ledger.aliases = aliases
        ledger.receipts = receipts
        return AuthoredReceipt(requestID: request.id, work: state.key, version: state.version, references: affected, committedAt: Date())
    }
}
