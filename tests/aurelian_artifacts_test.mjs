// Source-boundary regressions. Native behavior is exercised by tools/test_artifacts.sh.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
const read = (name) => readFileSync(new URL(`../${name}`, import.meta.url), "utf8");
const project = read("iTerm2.xcodeproj/project.pbxproj");
const host = read("sources/TerminalView/PseudoTerminal.m");
const root = read("sources/TerminalView/iTermRootTerminalView.m");
const view = read("sources/Artifacts/iTermArtifactsView.swift");
const method = (source, start, end) => {
  const a = source.indexOf(start); assert.notEqual(a, -1, start);
  const b = source.indexOf(end, a + start.length); assert.notEqual(b, -1, end);
  return source.slice(a, b);
};

test("Artifacts is built; retired Context and Operations sources are not", () => {
  for (const file of ["ArtifactStore.swift", "ArtifactMaterializer.swift", "ArtifactLiveFolders.swift", "iTermArtifactsView.swift", "ArtifactRenderedPreview.swift"]) {
    assert.equal(project.split(`/* ${file} in Sources */`).length - 1, 2);
  }
  for (const file of ["ArtifactsListPlusLight.pdf", "ArtifactsFolderOpenLight.pdf", "ArtifactsEyeLight.pdf", "ArtifactsCodeLight.pdf", "ArtifactsDownloadLight.pdf", "ArtifactsFilesLight.pdf", "ArtifactPreview"]) {
    assert.equal(project.split(`/* ${file} in Resources */`).length - 1, 2, `${file} has one build entry and one resource-phase entry`);
  }
  for (const file of ["ContextWorkCoordinator.swift", "iTermContextWorkView.swift", "ContextWorkspaceScripts.swift", "RecordWorkflowEventBuiltInFunction.swift"]) {
    assert.ok(!project.includes(`/* ${file} in Sources */`), `${file} is not in production sources`);
  }
  assert.doesNotMatch(read("sources/Language/iTermBuiltInFunctions.m"), /\[iTermRecordWorkflowEventBuiltInFunction registerBuiltInFunction\]/);
  assert.doesNotMatch(root, /iTermContextWorkView|didRequestRunWorkspaceScript|_contextWorkView/);
  assert.doesNotMatch(host, /runWorkspaceScript:|didRequestRunWorkspaceScript|contextWorkCoordinator/);
});

test("Artifacts shares the browser drag ceiling without imposing the browser minimum", () => {
  const sizing=method(root, "- (CGFloat)constrainedWorkspaceSidecarWidthForPreferredWidth:(CGFloat)preferredWidth {", "- (CGFloat)workspaceSidecarRestoredWidth {");
  assert.match(root, /kWorkspaceSidecarMaximumWidth = 1600;/);
  assert.match(root, /kWorkspaceSidecarMaximumWidthAsFractionOfWindow = 0\.82;/);
  const ceiling=method(sizing, "const CGFloat maximumWidth =", "if (maximumWidth <= 0)");
  assert.match(ceiling,/MIN\(kWorkspaceSidecarMaximumWidth/);
  assert.match(ceiling,/NSWidth\(self.bounds\) \* kWorkspaceSidecarMaximumWidthAsFractionOfWindow/);
  assert.doesNotMatch(ceiling,/browserMode|selectedModeIndex/);
  assert.match(sizing,/browserMode \? kWorkspaceBrowserSidecarMinimumWidth : kWorkspaceSidecarMinimumWidth/);
  assert.match(root,/kWorkspaceSidecarMinimumWidth = 240;/);
});

test("path reference binds to the current idle local agent and uses the session paste API", () => {
  const action = method(host, "didRequestReferenceArtifactPaths:(NSArray<NSString *> *)paths {", "- (void)rootTerminalView:(iTermRootTerminalView *)sender\n    didRequestOpenWorkspaceSidecarPath:");
  assert.match(action, /PTYSession \*session = self.currentSession;/);
  assert.match(action, /workspaceBranchKindForTab:self.currentTab/);
  assert.match(action, /iTermWorkspaceBranchStateRunning/);
  assert.match(action, /\[session textViewIsOnLocalhost\]/);
  assert.match(action, /NSCharacterSet.controlCharacterSet/);
  assert.match(action, /\[session pasteString:[\s\S]*flags:0\]/);
  assert.doesNotMatch(action, /\[session\.textview pasteString:|\[session writeTask:|filesTreeIdleAgentSession|append.*@"\\n"/);
});

test("Artifacts follows the matching project, not a stale Context pin or unrelated first project", () => {
  const selection = method(host, "- (NSString *)workspaceArtifactsDirectory {", "- (void)updateWorkspaceSidecarContents {");
  assert.match(selection, /textViewIsOnLocalhost/);
  assert.match(selection, /path.length > matched.length/);
  assert.doesNotMatch(selection, /firstObject|workspaceSidecarSourceDirectory/);
  assert.match(root, /setWorkspaceDirectory:directory/);
});

test("drag initiation only exports a worker-prepared file URL", () => {
  const drag = method(view, "pasteboardWriterForItemAt indexPath:", "    func collectionView(_ collectionView: NSCollectionView, validateDrop");
  assert.match(drag, /dragURLs\[visibleEntries\[indexPath.item\].id\]/);
  assert.doesNotMatch(drag, /fileURL\(for:|referenceURLs\(|copyRegularFile|Data\(contentsOf:/);
  assert.match(view, /setDraggingSourceOperationMask\(.copy/);
});

test("source-set reference is synchronous, workspace-bound, explicit and uses only prepared paths", () => {
  const action = method(view, "@objc private func referenceSourceSet", "@objc private func showSourceSetCheck");
  assert.match(action, /sourceSetTarget\(sender\)/);
  assert.match(action, /current\.companionIDs == snapshot\.main\.companionIDs/);
  assert.match(action, /let urls = snapshot\.urls/);
  assert.match(action, /onReferencePaths\?\(urls\.map\(\\\.path\)\)/);
  assert.doesNotMatch(action, /io\.async|DispatchQueue|fileURL\(for:|Data\(contentsOf:|writeTask|pasteString/);
  const target = method(view, "private func sourceSetTarget", "@objc private func showSourceSetMenu");
  assert.match(target, /target\.generation == generation/);
  assert.match(target, /target\.id == sourceSetMainID/);
});

test("Copy path is clipboard-only, workspace-bound, and does not overwrite a newer clipboard", () => {
  const copy = method(view, "@objc private func copyPath", "@objc private func reveal()");
  assert.match(copy, /target\.generation == generation/);
  assert.match(copy, /liveFolderURL\(for: entry\.id\)/);
  assert.match(copy, /store\.fileURL\(for: entry\.id\)/);
  assert.match(copy, /pasteboard\.changeCount == changeCount/);
  assert.match(copy, /pasteboard\.setString\(url\.path, forType: \.string\)/);
  assert.doesNotMatch(copy, /onReferencePaths|pasteString|writeTask|resolvingSymlinksInPath/);
  assert.match(copy, /older builds cannot open/);
  const live = read("sources/Artifacts/ArtifactLiveFolders.swift");
  assert.match(live, /current\/folders/);
  assert.match(live, /Darwin\.rename/);
  assert.match(live, /generations\/\\\(/);
});

test("PDF chrome work is idempotent and stays outside the page/tile hierarchy", () => {
  const pdf=method(view,"private final class ArtifactPDFView: PDFView {","/// Item widths depend");
  assert.match(pdf,/if oldValue != ink \{ styleScrollers\(in: self\) \}/);
  assert.match(pdf,/return\s*}\s*for child in view.subviews/);
  assert.doesNotMatch(pdf,/scrollWheel|document\s*=|layoutDocumentView|goTo/);
  const thumb=method(view,"private final class ArtifactMicroScroller: NSScroller {","/// PDFKit owns document layout");
  assert.match(thumb,/if oldValue != ink \{ needsDisplay = true \}/);
});

test("the UI does not pretend paths are rich attachments or automatic model admission", () => {
  assert.match(view, /configure\(addButton, action: #selector\(referenceSelection\), label: "Add file paths to the prompt without sending"\)/);
  assert.match(view, /add\("Add paths to prompt", #selector\(referenceSelection\)\)/);
  assert.doesNotMatch(view, /"In prompt"|"Attached"|"Uploaded"/);
  assert.match(view, /read\(upToCount: 524_288\)/);
  assert.match(view, /kCGImageSourceThumbnailMaxPixelSize: 1024/);
  assert.match(view, /view\.cacheDisplay|previewText\.isEditable = false/);
});
