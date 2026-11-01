import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import test from 'node:test';
const read = p => readFileSync(new URL('../'+p,import.meta.url),'utf8');
const view=read('sources/Artifacts/iTermArtifactsView.swift');
const compiler=read('sources/Artifacts/ArtifactTeXCompiler.swift');
const store=read('sources/Artifacts/ArtifactStore.swift');
const worker=read('sources/Artifacts/ArtifactTeXWorker.c');
const policy=read('sources/Artifacts/Resources/ArtifactTeX.sb');
const project=read('iTerm2.xcodeproj/project.pbxproj');
test('TeX routes to explicit native PDF compilation, Markdown keeps its renderer',()=>{
  assert.match(view,/if format == "tex"[\s\S]*?compileTeXPreview\(\)[\s\S]*?return/);
  assert.match(view,/PDFDocument\(data: output.pdf\)/);
  assert.match(view,/title: "Preview PDF"/);
  assert.match(view,/"Recompile"/);
  assert.match(view,/"Compilation log…"/);
  assert.match(view,/reader.render\(source: source, format: format/);
});
test('compiler results are bound to source identity and UI lifetime',()=>{
  assert.match(view,/self.generation == workspace, self.previewGeneration == preview, self.texJob === job/);
  assert.match(store,/fingerprint == output.fingerprint/);
  assert.match(view,/store.publishPDF\(output/);
  assert.match(view,/commitPermission: job.publishIfActive/);
  assert.match(view,/deinit \{ texJob\?\.cancel\(\)/);
  assert.match(compiler,/ArtifactMaterializer.materialize/);
  assert.match(compiler,/entry.storedName/);
  assert.match(compiler,/caseInsensitive|ArtifactMaterializer.validate/);
  assert.doesNotMatch(compiler,/onReferencePaths|NSPasteboard|URLSession|ProcessInfo.processInfo.environment/);
});
test('worker is offline, resource-bounded and cannot map the entire Data volume as a system runtime',()=>{
  assert.match(worker,/"--untrusted", "--only-cached"/);
  for(const limit of ['RLIMIT_CPU','RLIMIT_FSIZE','RLIMIT_NOFILE','RLIMIT_CORE','ri_resident_size']) assert.ok(worker.includes(limit));
  assert.match(worker,/"\/usr\/bin\/sandbox-exec"/);
  assert.match(policy,/\(deny default\)/);
  assert.doesNotMatch(policy,/\(allow network|\(allow process-fork|\(subpath "\/System"\)/);
  assert.match(policy,/\(literal \(param "ENGINE"\)\)/);
  assert.match(compiler,/errors were issued by BibTeX/);
});
test('native compiler, policy and standalone helper are wired into the selected app build',()=>{
  assert.equal(project.split('/* ArtifactTeXCompiler.swift in Sources */').length-1,2);
  assert.equal(project.split('/* ArtifactTeX.sb in Resources */').length-1,2);
  assert.equal(project.split('/* Build Artifact TeX Worker */').length-1,2);
  assert.doesNotMatch(project,/ArtifactTeXWorker.c in Sources/);
  assert.match(read('tools/build_artifact_tex_worker.sh'),/EXECUTABLE_FOLDER_PATH\/ArtifactTeXWorker/);
});
test('durable publication is versioned and retained payloads are not silently reclaimed',()=>{
  assert.match(store,/manifest.version == 4 \|\| allowMigration/);
  assert.match(store,/live-folders-v2/);
  assert.match(store,/maximumGeneratedBytes: Int64 = 256 \* 1024 \* 1024/);
  assert.match(store,/maximumGeneratedRevisions = 1024/);
  assert.match(store,/if mayDiscardGeneratedRevision\(revision.id\)/);
  assert.doesNotMatch(compiler,/publishPDF\(|NSSavePanel|exportPDF\(/);
});
test('download is a single native icon action for an already-published revision',()=>{
  const action=view.slice(view.indexOf('@objc private func downloadPDF()'),view.indexOf('@objc private func showTeXLog'));
  assert.match(action,/let saved = displayedPDF/);
  assert.match(action,/NSSavePanel\(\)/);
  assert.match(action,/allowedContentTypes = \[.pdf\]/);
  assert.match(action,/self.displayedPDF\?\.revision.id == saved.revision.id/);
  assert.match(action,/store.exportPDF\(saved, to: destination\)/);
  assert.doesNotMatch(action,/compileTeXPreview\(|\.compile\(|onReferencePaths|NSPasteboard/);
  assert.equal(project.split('/* ArtifactsDownloadLight.pdf in Resources */').length-1,2);
  assert.match(view,/downloadButton.title = ""; downloadButton.imagePosition = .imageOnly/);
});
