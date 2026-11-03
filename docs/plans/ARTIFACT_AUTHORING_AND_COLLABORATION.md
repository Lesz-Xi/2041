# Artifacts — native text authoring and project-backed collaboration

## Status, scope and approval boundary

**Approved implementation brief; source checkpoint — 2026-11-02.** Baseline: `6ab2186` plus the existing local working checkout. Chief subsequently approved implementation of this plan. The isolated shared-folder primitives, canonical managed text creation and native workflow are now implemented locally; they are not installed-app or actual two-agent acceptance evidence. The original design/acceptance contract below remains the working brief, not a claim that every gate is closed.

**Publication/deployment authorization update — 2026-11-02:** after the source checkpoint and icon-only correction, Chief explicitly requested: “Commit and push. Then, install and relaunch the app.” This supersedes the earlier no-rebuild/no-relaunch restriction for this deployment only. The checkpoint evidence below predates publication and is not proof of a completed installation. Commit only task-owned changes; preserve unrelated work/staging and retain a rollback app. Record the actual commit, remote and installed-process identity separately. No real collaboration activation, other-project instruction edits or personal-material import are authorized by this deployment request.

### Source checkpoint and proof boundary

- Implemented: `ArtifactTextDocument`, `ArtifactShelfLocation`, `ArtifactTextDraftSheet`, `ArtifactProjectFolderAccess`, `ArtifactProjectFolderBindings` and `ArtifactProjectFileTable`; registered the six native sources once. Native text publication shares the managed import transaction rather than adding another writer.
- Native **New Markdown** and **New Text** are icon-only document controls, with distinct light-weight system glyphs, explanatory tooltips, accessible names and at least 32-point targets. Context-menu labels remain text. Creation is UTF-8, create-only and capped at 512 KiB; failure retains the draft. The sheet displays its captured destination and final filename.
- The backing picker offers managed artifacts, explicit Coms setup/selection, clipboard references and metadata-only Remove link. Project files use a bounded native table and read-only previews, including keyboard Return. The project shelf is name-ordered, with explicit Refresh and app-reactivation refresh; no watcher or synchronization was added.
- Passing new fixtures: **43 project-filesystem checks, 21 managed-authoring checks, 34 offscreen native workflow checks**. Two independent native publisher processes plus the parent test reader prove file publication/reading only; they are not model/harness seats, a protocol request/reply round or peer read receipts.
- Passing regressions: **114 importer checks**; existing store/source-set/live-folder/clipboard/AppKit/20 JS-source/real-WebKit/26 retained-record suites; **23 TeX, 46 generated-PDF and 35 native TeX-UI checks**. The TeX runner compiles current view sources with warnings-as-errors targeting macOS 12.4; this is not an oldest-OS runtime test or full app build.
- Reviewed final light/dark/narrow/zoomed offscreen frames, including the icon-only controls and readable native draft. Local temporary evidence: `/tmp/2041-authoring-final-frames.OwQeUu`, `/tmp/2041-authoring-final-tests.log`, `/tmp/2041-authoring-final-regression.log`, `/tmp/2041-authoring-tex-regression.log` and `/tmp/2041-import-regression.log`.
- Still open: actual two-agent sandbox access, activation/read-baseline/request-reply acceptance; installed-app interaction/VoiceOver/pointer acceptance; independent cold review and an exact task-only publication tree. Crash/power-loss recovery and adversarial same-account filesystem mutation are not qualified. A partial setup failure reports retained directory state; deterministic disk-full/partial-setup fault injection has not been exercised.

## 1. Product decision

**Inherited representation:** every folder in Artifacts looks like an ordinary filesystem folder, although its copied path is an app-generated read view. A writable mailbox and a protected artifact collection therefore appear interchangeable.

**Lived transformation:** Chief creates a document without an external-file/import detour, or prepares a shared folder in 2041 and gives two agents one accurate handoff. Neither Chief nor the agents must discover the folder's write contract through a permission failure.

**Real object of design:** a location with an explicit storage authority and a truthful handoff, not a permission toggle on a generated directory.

**Product soul:** one place to create, inspect and share work, while keeping protected copies distinct from files that collaborators can actually change.

**Recommended representation:** retain managed Artifacts and add an explicitly **project-backed shared-folder** location. The app presents that folder; the real project filesystem owns its contents. Keep existing generated views read-only. Add two native authoring actions using the selected location's authority.

**Direction/fidelity:** adaptation of the existing native AppKit shelf, not a new visual identity, dashboard, chat surface or web editor. Preserve existing typography, focus behavior, preview controls, import contracts and no-send prompt behavior. New behavior and proof take priority over decoration.

## 2. Evidence and uncertainty

| Status | Evidence / implication |
| --- | --- |
| Fact | `ArtifactEntry` models managed UUID entries, parent IDs and immutable file payloads; it has no project-backed-folder kind (`sources/Artifacts/ArtifactStore.swift:29`). |
| Fact | Workspace selection uses the active local session's longest matching project root, otherwise its local cwd; no unrelated-project fallback (`sources/TerminalView/PseudoTerminal.m:9313`). |
| Fact | `ArtifactStore.save` owns canonical publication; live-folder state includes authoritative metadata, not a disposable cache (`ArtifactStore.swift:301`, `ArtifactLiveFolders.swift:25`). |
| Fact | Materialized view directories are 0500 and files are independent read-only copies; permission changes would not make external writes canonical (`ArtifactMaterializer.swift:63`). |
| Fact | The existing CLI imports flat file batches through the canonical store. It rejects collisions and does not implement editable folders, directory import or collaboration activation (`tools/ArtifactImportCommand.swift:33`). |
| Fact | The shelf currently offers Import and New folder, uses manual frames, and listens only for in-process store notifications (`iTermArtifactsView.swift:361`, `:458`, `:647`, `:1131`). |
| Fact | The collaboration activation recipe requires a project `ROOT`, `ROOT/Coms/`, project instruction pointers and independent per-seat read baselines. A mailbox path alone is not the root (`/Users/lesz/Developer/companion_collab/agent-collab-architecture/activation-template.md`). |
| Inference | Project-backed folders fit the existing plain-file collaboration protocol with less machinery than adapting every agent and checker to a new managed-message API. |
| Hypothesis | Explicit folder backing plus a root/mailbox handoff will prevent the repeated read-only-path confusion. A real two-agent acceptance test must establish this. |

No claim is made that the example REA project is currently writable from either receiving agent's sandbox. Host access does not prove agent access. The existing importer tests do not verify these proposed features.

## 3. Representation alternatives and tradeoff

The current copied tree is a **homomorphic read projection**: it preserves readable hierarchy/content but hides the write authority when presented as an ordinary path.

| Option | Operations made natural | Preserved / hidden invariants | Cost and search reduction | Decision |
| --- | --- | --- | --- | --- |
| A. Managed collaboration channel with explicit list/post/read commands | Stable UUID addressing, canonical receipts and append-only message publication | Makes app authority explicit; is identity-preserving within its declared API, but is not equivalent to a writable filesystem | Requires new commands, mailbox/checker adapters and agent adoption; eliminates permission guessing only after those adapters exist | Viable alternative if app-owned messages become a requirement; defer |
| B. Explicit project-backed shared folder | Ordinary atomic file publication, existing `Coms/*.md` reads and native text creation | A tagged reference preserves root, mailbox and backing identity for supported operations; the bounded shelf listing remains a projection, not a complete filesystem model | Reuses the existing protocol and removes transport translation; adds mixed backing types and exposes files to normal filesystem edits | **Recommend for this workflow** |
| C. Make the generated view writable | Ordinary writes appear possible until the next generation | Hides split authority and can lose unindexed edits or overwrite them during regeneration | Superficially cheap but increases reconciliation, data-loss and recovery burden | Reject |

The important invariant is **one authority for each location**, not one storage mechanism for every location. Under B, there are no two writers independently maintaining the same managed payload/index. Agents may write project files; only the canonical store writes managed Artifacts.

**Tradeoff:** project-backed documents do not inherit managed-copy immutability, path retention or Undo guarantees. Moving the project can invalidate copied paths; external deletion is real deletion. The UI must disclose this. In return, existing agents communicate through normal files without a daemon, new protocol transport or writable-snapshot illusion.

**Switch trigger:** revisit A only if Chief explicitly wants app-owned collaboration history, mediated writers or revision-level access control. Do not gradually turn B into hidden bidirectional synchronization.

## 4. User-visible contracts

### 4.1 Shared-folder workflow

1. In the current local workspace, choose **Set up shared folder…** from the existing folder/context affordance. Show the resolved project root and proposed `Coms/` path before writing anything. This is a new proposed action, not one of the requested two authoring buttons.
2. Chief confirms creating `ROOT/Coms/` if absent, or linking the exact existing directory. Never overwrite a file named `Coms`, adopt a same-name directory elsewhere, or create `Coms/Coms/`.
3. Show the folder in Artifacts as **Project-backed**. It is a reference to the real directory, not an import, symlink in `objects`, or synchronized managed copy. Do not silently convert the existing managed folder named Coms; offer an explicit new link and preserve the old folder.
4. **Copy collaboration reference** copies the backing kind, project root and mailbox path together. Ordinary **Copy folder path** copies the real mailbox path. Managed folders instead say **Copy read-only view path**, preserving their existing clipboard path semantics.
5. Give the reference to both agents. Each follows the existing collaboration activation/read-wait protocol, verifies its own access and reports readiness; setup does not start the architecture review.
6. Agents exchange complete, uniquely named Markdown messages using the existing atomic-publication and read/reconcile rules. The app does not impersonate a seat or infer that a peer has read a message.
7. Artifacts reads the same real directory on entry, explicit Refresh and app reactivation. Initial delivery makes no continuous-live-refresh promise. A later tightly scoped active-directory watcher needs separate implementation evidence, not a broad filesystem watcher.

Proposed clipboard content, illustrative rather than a command to execute:

```text
2041 collaboration reference v1
Backing: project directory (not an Artifacts snapshot)
Project root: /absolute/work-project
Mailbox: /absolute/work-project/Coms
Use Project root for the collaboration tools' --root argument.
Verify access in this agent session before posting. Prepare setup only; wait for instruction.
```

Copying is not execution, prompt submission, access permission or proof of readiness. Preserve current workspace tokens and clipboard change-count guards. The app must not automatically append to `AGENTS.md`/`CLAUDE.md` simply because a link was created. The receiving agents perform authorized activation under their project instructions. Existing protocol files remain in their canonical installation; do not copy or rewrite the doctrine.

### 4.2 Two native document-creation buttons

Keep **Import**. Add two distinct, accessible buttons:

- **New Markdown** — creates `.md`.
- **New Text** — creates `.txt`.

Each opens one native sheet with a filename, optional initial text, resolved destination, **Create** and **Cancel**. Preserve both buttons at narrow widths using a compact wrapping/two-row creation area rather than squeezing more controls into the current fixed header. Exact layout is an implementation/visual-acceptance task, not an approved mockup in this plan.

Creation rules:

1. Bind the draft to the workspace and location shown when the sheet opens. Revalidate on Create; reject a stale/deleted destination. A later workspace switch must never retarget an accepted operation.
2. Append the selected extension once when absent. Reject a conflicting extension rather than silently creating `note.txt.md`. Show the actual final filename before commit. Apply canonical filename validation; do not hide normalization.
3. Accept UTF-8 plain text, including empty content, with an initial **512 KiB UTF-8 creation limit** matching the existing text-preview ceiling. No HTML interpretation, script execution, model generation or implicit newline/content rewrite.
4. Use create-only publication. Existing file/folder names cause a visible conflict; no overwrite or automatic suffix. Disable repeated submission while pending. A retry after an uncertain result must inspect the destination, not silently overwrite it.
5. For managed folders, publish through `ArtifactStore` and regenerate requested read views in the same commit. For project-backed folders, create the actual project file through a separate confined filesystem operation.
6. Signal success only after publication. Preserve the draft and actionable cause on a caught failure. Cancel before acceptance writes nothing. A workspace change after acceptance may suppress stale UI presentation but must not turn a completed write into a false cancellation claim.
7. Select/open the new file using the existing safe preview behavior. **This first slice is creation, not an in-place managed-document editor.** Editing managed text later requires a separately reviewed immutable-revision/CAS and old-path-retention contract. A text file inside Coms is not automatically a valid protocol message.

Import keeps its existing managed-folder batch contract. Initially disable it inside project-backed folders with an explicit explanation; agents already use ordinary filesystem operations there. Do not quietly replace an atomic managed batch with partial project-directory copies.

## 5. Architecture extension

```text
Native Artifacts shelf + draft sheet + copy actions
                      |
              typed location boundary
                 /                \
      managed folder          project-backed folder
            |                         |
       ArtifactStore          ProjectFolderAccess
            |                         |
   immutable objects +       real ROOT/Coms files
   canonical index +         ordinary filesystem authority
   read-only live views              |
            |                existing agent protocol
    existing import CLI      (activation, atomic posts,
                              separate read baselines)
```

### 5.1 Location and selection types

Introduce an explicit internal location/selection model (proposed `ArtifactShelfLocation`), with managed workspace/parent UUIDs or a project binding ID plus a validated relative location. Do not overload `ArtifactEntry.isFolder`, `storedName`, a writable Boolean or a raw URL with both meanings.

A folder's **backing kind** is durable identity. Its current availability/writeability is a fresh observation, not a saved permission grant. A missing linked directory shows **Unavailable project folder**; it must not look like an empty folder or trigger automatic replacement.

### 5.2 Managed text publication

Add a narrow `ArtifactStore` text-creation operation. Share the existing validation, workspace lease, payload preparation, digest/read-back verification, index publication and rollback logic with file import; do not implement temporary-file import as a second writer or manually edit manifests in the view.

A newly authored file can use the existing ordinary file-entry schema: UUID, parent, stored filename, digest, byte count and timestamp. This is a design inference, not a proven no-migration result; fixtures must show unchanged format/read compatibility when no new manifest fields are introduced. Existing imported/generated identities, source sets, Remove/Undo and exposed file paths must remain unchanged.

### 5.3 Project-folder binding and access

A proposed `ArtifactProjectFolderBindings` component owns only a small versioned binding registry: binding UUID, canonical workspace identity, explicit project root, relative mailbox `Coms`, display label and registry version. Store that registry in a separate private application-support namespace, keyed to the same workspace identity; do not place project-backed children in the managed manifest or materialize them through `folderPlan`.

Registry changes require their own atomic save and compatible-process lease. This is metadata for a view reference, not a second copy of project contents. Older builds may ignore the separate registry without rewriting managed entries. Unlink removes only the binding; it does not delete files or revoke filesystem access already given to agents.

A proposed `ArtifactProjectFolderAccess` component performs bounded local reads and create-only writes inside the confirmed directory. Validate workspace/root identity and parent chain on every operation; use descriptor-relative no-follow checks and atomic **no-replace** publication, not a path-prefix check followed by an overwriting rename. Refuse path traversal, control characters, symlink mailbox/leaf substitution, special files, managed storage and generated-generation destinations. Do not weaken the existing private-store checks to accommodate ordinary project-directory permissions.

Initial native creation is confined to the selected bound folder, with no recursion or arbitrary external path. New files can be owner-writable; existing directories and files retain their permissions. No chmod/chown, privilege escalation or security-setting changes. Separate agents' own access must be verified by those agents; a host-side access check or successful probe is not sufficient.

Creating the real directory and saving a UI binding cross two authorities and are **not one atomic transaction**. If directory creation succeeds but binding persistence fails, report both facts and permit an idempotent relink. Never delete a pre-existing mailbox or newly posted peer files to compensate. No automatic retries conceal this state.

### 5.4 Refresh, previews and host ownership

Retain native host ownership of workspace/session selection and prompt admission. Use the existing worker queue and generation guards for directory reads; never scan on the main thread. Proposed initial listing bounds: one directory level, at most 1024 visible entries, existing bounded text/image preview limits, with an explicit truncated/unavailable state. Do not silently import external changes into `ArtifactStore`.

Reuse safe Markdown/PDF/text preview policies without granting document-provided scripts, images or links new capabilities. Unsupported project-folder actions, including managed-only source sets, TeX publication, destructive removal and cross-authority moves, stay disabled until individually specified. Provide **Remove link**, not the managed **Remove** action, on a project-backed root.

The host does not own Twin-Sparrow/Claude routing, memory, seats or wait scheduling. No new daemon, HTTP service, URL command, broad watcher or plugin is required for the recommended path. The existing `tools/artifacts-import` remains specifically a managed-folder importer; do not reinterpret real project paths as managed destinations.

## 6. Component and repository ownership map

| Path / proposed component | Responsibility / boundary |
| --- | --- |
| `sources/Artifacts/ArtifactStore.swift` | Shared managed text publication; preserve importer and snapshot invariants |
| `sources/Artifacts/iTermArtifactsView.swift` | Typed location routing, two creation actions, copy/reference UI, refresh and lifetime guards |
| Proposed `ArtifactTextDraftSheet.swift` | Native filename/content sheet; no persistence or permission decisions |
| Proposed `ArtifactShelfLocation.swift` | Distinguish backing, identity, selection and supported operations |
| Proposed `ArtifactProjectFolderBindings.swift` | Workspace-scoped link metadata only; no agent state or content index duplication |
| Proposed `ArtifactProjectFolderAccess.swift` | Confined real-directory listing and single-file create-only publication |
| `sources/TerminalView/PseudoTerminal.m` / `iTermRootTerminalView.m` | Reuse current local workspace binding; add a narrow delegate only if necessary, never route to another tab |
| `iTerm2.xcodeproj/project.pbxproj` | Register any new native sources once; preserve unrelated dirty project work |
| `tests/`, `tools/test_artifacts.sh`, focused proposed fixtures | Store, filesystem, AppKit, clipboard, concurrency and real two-seat acceptance |
| `README.md`, `docs/handoffs/2041-artifacts-integration.md` | Final implemented contracts and evidence, after implementation |
| External collaboration installation and REA project | Read-only planning references now; separate authorization for changes/activation |

## 7. Phased implementation and stop gates

1. **Approve the storage decision.** Review project-backed collaboration versus a managed command-mediated channel, the no-silent-conversion rule and creation-only authoring scope. Exit: a selected backing contract; no runtime change yet.
2. **Prove the shared-folder vertical slice in isolation.** Add typed location/binding/access primitives and a disposable root with Coms. Two separate processes publish/read complete messages, collisions preserve originals, and root/mailbox handoff cannot create a nested Coms. Exit: filesystem and protocol-fixture evidence before shelf integration. Rollback: discard the isolated fixture, not a real mailbox.
3. **Add canonical text creation.** Factor the smallest shared payload/commit preparation needed by import and authored bytes; implement create-only `.md`/`.txt` publication. Exit: content hashes, correct parents, empty/Unicode text, failure rollback, reopened persistence and all existing import/live-folder tests pass. No schema expansion unless its explicit compatibility gate is reviewed.
4. **Connect the native workflow.** Add the two buttons and draft sheet, explicit shared-folder setup, tagged folder presentation, distinct copy actions and bounded refresh. Exit: offscreen AppKit/clipboard tests plus reviewed light/dark, narrow/zoomed frames and keyboard/focus/VoiceOver behavior. Unsupported actions must not accidentally call the managed writer with a linked location.
5. **Verify a real two-agent round.** With separate permission, create a disposable project and use the canonical collaboration activation/checker/mailbox recipe with two actual harness seats. Read the peer's full message and recheck each seat's own baseline. Exit: both sessions report verified root/mailbox access and exchange a request/reply, with no architecture review started until instructed. Native refresh is measured separately from message consumption.
6. **Review, publish and deploy separately.** Review only task-owned changes; run relevant focused/full tests against an exact task-only tree. Commit/push and fresh app build/install/launch require their applicable authorization. Preserve a rollback bundle and compare source/staging fingerprints. A passing source fixture is not an installed-app or independent security receipt.

## 8. Acceptance matrix

| Area | Observable acceptance |
| --- | --- |
| Creation | Both buttons create the requested extension, exact UTF-8 content and correct destination; root/nested folders, empty content, spaces, Unicode and 512 KiB boundaries covered |
| Collision and failure | Same-name file/folder, double submit, missing parent, disk/write failure, denied access and cancelled sheet produce truthful outcomes; no overwrite or orphan indexed managed entry |
| Managed storage | New note appears in the current index/view; reopened store and hashes agree; snapshots stay read-only; existing file references, source sets, PDF revisions and Remove/Undo survive |
| Backing distinction | A managed folder named Coms is still managed; only explicit binding creates a project-backed location; no label/path-shape inference or silent conversion |
| Bound filesystem | Wrong workspace, traversal, symlink swaps, special files, replaced/missing directory and storage/generation targets fail closed; no outside-tree writes |
| Publication | Concurrent creates of one name admit at most one native publisher; readers never observe partial native documents; no-delete compensation for binding failures |
| Handoff | Copied project root and mailbox agree; two agents use ROOT for checker/baselines and Coms for messages; no nested mailbox; no automatic send or authority escalation |
| External changes | Peer posts become visible after documented refresh triggers without importing/copying into the managed store; missing and truncated listings are not reported as empty/synchronized |
| UI lifecycle | Workspace change while sheet open cannot retarget Create or clipboard; stale completion cannot replace the new workspace; success appears only after commit |
| Interaction | Both authoring buttons remain accessible at the minimum sidecar width and supported zoom; no overlap; readable errors retain the draft; keyboard and VoiceOver expose purpose/destination |
| Protocol truth | Filesystem change detection is not a read receipt or approval; generic `.md`/`.txt` creation is not a completed collaboration setup; actual message validation/read-wait remains with the existing protocol |
| Rollback | Removing a project link leaves files untouched; older views/imported paths remain readable; disabling the new UI does not delete authored managed documents or downgrade formats |

## 9. Cuts, integrations and operational risks

**Preserve:** canonical managed storage and indexing, protected generated views, native import, existing read-only previews, file/reference identity, current-session prompt safeguards and the external collaboration doctrine.

**Invent:** explicit project-backed location/binding, truthful root/mailbox copy handoff, two native creation actions, one draft sheet, narrow create-only real-directory operation and bounded refresh.

**Cut/defer:** writable generated snapshots, permission workarounds, automatic folder conversion/migration, arbitrary filesystem mounting, bidirectional synchronization, rich editor/history, background agents, automatic collaboration activation, a protocol-specific native message composer, recursive imports and broad watchers. Linked-folder destructive actions and managed-only compile/source-set operations are not smuggled into the first slice.

**Integrate for user burden:** creation removes the external-editor/import round trip; showing a real shared folder removes the need to leave 2041 to find the mailbox; the copy handoff removes project-root-versus-mailbox guessing. None of these merges content storage, agent permissions or message consumption into one vague state.

**Relevant infrastructure primitives:** context remains in actual documents with bounded previews, not prompt stuffing; delegation/read-wait stays with existing agent seats; this document is the reviewable plan. No new categorized-memory system is required by this workflow.

**Production risks:** same-account tools can still alter project files outside the app's guarantees; no mediation claim is made. Binding/path staleness must fail visibly. Plain paths are not revocable capabilities. Project setup is not permission to mutate instruction files, run document contents or start a review. Native atomic publication is not a blanket filesystem/crash-durability guarantee. A later managed-text editing feature must not overwrite immutable payload paths exposed today.

## 10. One next move

**Publish the task-only checkpoint, then perform the newly authorized build/install/relaunch with a separate receipt and rollback.** The implementation and isolated fixtures cover phases 2–4; two process fixtures must not stand in for phase 5's actual agents and their own read baselines. A successful deployment does not close actual two-agent or live interaction/VoiceOver acceptance.
