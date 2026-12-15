// Agent control (plan 2026-12-15, Phase 4, step 1): how the app hands a tab
// its room token, keeps it out of saved state, takes it back, and ships the
// 2041-room tool. Run: node --test tests/aurelian_room_agent_test.mjs
// The rules, the socket and the tool themselves are tested natively:
// tests/aurelian_room_agent_native.swift.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");

/** The body of one Objective-C method, from its signature to the next method. */
function method(source, signature) {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing: ${signature}`);
  const pattern = /\n[-+] \(/g;
  pattern.lastIndex = start + signature.length;
  const next = pattern.exec(source);
  return source.slice(start, next ? next.index : undefined);
}

/** A C function's body, from its signature to the closing brace at column 0. */
function cFunction(source, signature) {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing: ${signature}`);
  return source.slice(start, source.indexOf("\n}\n", start) + 2);
}

const AGENTS = ["iTermRoomAgentWire.swift", "iTermRoomAgentService.swift", "iTermRoomAgentSocket.swift",
  "iTermRoomAgentRoomsBackend.swift", "iTermRoomAgentServer.swift"];

test("a tab opened in a project gets its token through the environment, never its command line", () => {
  const pt = read("sources/TerminalView/PseudoTerminal.m");
  const commandLine = cFunction(pt, "static NSString *iTermWorkspaceLaunchCommandLine(");
  assert.doesNotMatch(commandLine, /AURELIAN_ROOM|iTermRoomAgentServer/, "the command line never carries it");
  const adding = cFunction(pt, "static NSDictionary *iTermWorkspaceLaunchEnvironmentAddingRoomToken(");
  assert.match(adding, /\[\[iTermRoomAgentServer shared\] environmentForTabInDirectory:/);
  assert.match(adding, /\*token = rooms\[iTermRoomAgentServer\.tokenVariable\];/);
  assert.match(adding, /if \(!rooms\.count\) \{\s*return environment;/, "off, or no project: the environment as it was");

  const launches = [
    method(pt, "- (void)workspaceRailLaunchInDirectory:(NSString *)directory\n                               command:(NSString *)command\n                       agentIdentifier:"),
    pt.slice(pt.indexOf("NSString *candidate = project ? project.path : sourceSession.currentLocalWorkingDirectory;"),
      pt.indexOf("- (void)workspaceRailViewDidRequestNewSessionShortcut:")),
  ];
  for (const launch of launches) {
    const added = launch.indexOf("iTermWorkspaceLaunchEnvironmentAddingRoomToken(launchEnvironment,");
    const created = launch.indexOf("createTabWithProfile:");
    assert.ok(added > 0 && added < created, "the token joins the environment before the tab is made");
    assert.match(launch, /environment:launchEnvironment/);
    assert.match(launch, /completion:\^\(PTYSession \*newSession, BOOL ok\) \{\s*iTermWorkspaceLaunchSettleRoomToken\(roomToken, ok \? newSession : nil\);/,
      "first thing once the tab exists or fails: bind it, or give it back");
  }
  assert.match(launches[0], /self\.pendingNewTabProjectIdentifier,\s*launchedAgent, &roomToken\)/);
  assert.match(launches[1], /iTermWorkspaceLaunchEnvironmentAddingRoomToken\(launchEnvironment, directory, projectID, nil, &roomToken\)/);

  const settle = cFunction(pt, "static void iTermWorkspaceLaunchSettleRoomToken(");
  assert.match(settle, /if \(session\.guid\.length\) \{\s*\[\[iTermRoomAgentServer shared\] bindToken:token toSessionGUID:session\.guid\];\s*\} else \{\s*\[\[iTermRoomAgentServer shared\] revokeToken:token\];/);
});

test("a token is never saved: the arrangement's environment leaves it out", () => {
  const session = read("sources/PTYSession/PTYSession.m");
  const writes = [...session.matchAll(/result\[SESSION_ARRANGEMENT_ENVIRONMENT\] = ([^;]+);/g)].map((m) => m[1]);
  assert.deepEqual(writes, ["environment"], "one write, of the filtered copy");
  const encode = session.slice(session.indexOf("result[SESSION_ARRANGEMENT_ENVIRONMENT] = environment;") - 600,
    session.indexOf("result[SESSION_ARRANGEMENT_ENVIRONMENT] = environment;"));
  assert.match(encode, /NSMutableDictionary \*environment = \[\[self\.environment \?: @\{\} mutableCopy\] autorelease\];/, "PTYSession.m is MRC");
  assert.match(encode, /removeObjectsForKeys:@\[ @"AURELIAN_ROOM_TOKEN", @"AURELIAN_ROOM_SOCKET", @"AURELIAN_ROOM_TOOL" \]/);
  const wire = read("sources/Aurelian/Agents/iTermRoomAgentWire.swift");
  assert.match(wire, /static let tokenVariable = "AURELIAN_ROOM_TOKEN"/, "the name the filter removes");
  assert.match(wire, /static let socketVariable = "AURELIAN_ROOM_SOCKET"/);
  assert.match(wire, /static let toolVariable = "AURELIAN_ROOM_TOOL"/);
});

test("off by default; off stops the socket and takes every token back; a tab's goes with it", () => {
  const server = read("sources/Aurelian/Agents/iTermRoomAgentServer.swift");
  assert.match(server, /static let enabledDefaultsKey = "NoSyncAurelianAgentRooms"/);
  assert.match(server, /Self\.defaults\.bool\(forKey: Self\.enabledDefaultsKey\)/, "unset reads as off");
  assert.match(server, /private static var defaults: UserDefaults \{\s*return iTermUserDefaults\.userDefaults\(\)/,
    "iTerm2's defaults, which honour -suite: a dev copy never turns on the installed app's switch");
  assert.doesNotMatch(server, /UserDefaults\.standard/);
  for (const file of ["sources/Aurelian/Agents/iTermRoomAgentServer.swift", "sources/AppKit/iTermPreferences.m", "sources/iTermApplicationDelegate.m"]) {
    let text = "";
    try { text = read(file); } catch { continue; }
    assert.doesNotMatch(text, /NoSyncAurelianAgentRooms"\s*:\s*@?(YES|true|@YES)/, `${file} registers no default of on`);
  }
  assert.match(server, /guard isEnabled, let project = Self\.project\(forDirectory: directory, identifier: projectIdentifier\), start\(\) else \{\s*return nil/,
    "no switch, no project or no socket: no token");
  assert.match(server, /if enabled \{\s*_ = start\(\)\s*\} else \{\s*stop\(\)/);
  assert.match(server, /private func stop\(\) \{[^}]*socket\?\.stop\(\)[^}]*service\.revokeAll\(\)/);
  assert.match(server, /forName: \.iTermSessionWillTerminate,[\s\S]*?self\.service\.revoke\(sessionGUID: guid\)/);
  assert.match(server, /forName: NSApplication\.willTerminateNotification[\s\S]*?self\?\.stop\(\)/);
  assert.match(server, /appendingPathComponent\("agent\/socket"\)/, "in 2041's support folder");
  assert.match(server, /path\(forAuxiliaryExecutable: "2041-room"\)/, "found as ShellLauncher is");
});

test("a project's token reaches only that project: a stale project id never widens it", () => {
  const server = read("sources/Aurelian/Agents/iTermRoomAgentServer.swift");
  const project = server.slice(server.indexOf("static func project(forDirectory"), server.indexOf("// MARK: - The socket"));
  assert.match(project, /if iTermRoomAgentService\.isInside\(folder, path\) \{\s*return \(path, named\.displayTitle\)/,
    "the project the tab was opened for counts only when the folder is in it");
  assert.match(project, /\$0\.path != "\/"/, "never the whole disk");
  assert.match(project, /roomIdentifier\(containingPath: folder\)/, "a room's tab is its project's");
});

test("Settings › Agents: the switch, its state, and how an agent asks", () => {
  const controller = read("sources/Aurelian/Settings/iTermWorkspaceSettingsController.swift");
  assert.match(controller, /return agentCommandRows\(\) \+ agentRoomsRows\(\)/);
  const rows = controller.slice(controller.indexOf("private func agentRoomsRows()"), controller.indexOf("private func agentCommandRows()"));
  assert.match(rows, /key: "agents\.rooms", page: "agents", section: section, title: "Let agents make rooms"/);
  assert.match(rows, /control: \.toggle, value: server\.isEnabled, meta: server\.stateLine,/);
  assert.match(rows, /set: \{ value in server\.setEnabled\(\(value as\? Bool\) \?\? false\) \}/);
  assert.match(rows, /key: "agents\.roomsTool"[\s\S]*control: \.info/);
  assert.match(rows, /Archiving stays yours\./);
  assert.match(controller, /iTermRoomAgentServer\.stateDidChangeNotification,\s*\]/, "the page redraws when the socket or tokens change");
});

test("a room an agent made says so: in its row and its menu", () => {
  const store = read("sources/Aurelian/Rooms/iTermRoomsStore.swift");
  assert.match(store, /var madeBy: String\?/, "optional: older rooms.json files still read");
  assert.match(store, /\(room\.madeBy == nil \? "" : " · by an agent"\)/);
  assert.match(store, /details\["madeBy"\] = room\.madeBy/);
  const pt = read("sources/TerminalView/PseudoTerminal.m");
  const menu = method(pt, "- (NSMenu *)workspaceSidebarRoomMenuForIdentifier:(NSString *)roomID {");
  assert.match(menu, /stringWithFormat:@"Made by %@", madeBy\]\s*action:nil/);
  assert.match(menu, /provenance\.enabled = NO;/, "a fact, not an action");
  assert.match(pt, /selector:@selector\(workspaceSidebarRoomsDidChange:\)\s*name:iTermRoomsStore\.didChangeNotification/,
    "a room an agent makes appears in every window");
  assert.match(method(pt, "- (void)workspaceSidebarRoomsDidChange:(NSNotification *)notification {"), /scheduleWorkspaceSidebarListsRefresh/);
  assert.match(store, /NotificationCenter\.default\.post\(name: Self\.didChangeNotification, object: self\)/);
});

test("four verbs; nothing archives, deletes or reaches past a project", () => {
  const wire = read("sources/Aurelian/Agents/iTermRoomAgentWire.swift");
  const ops = [...wire.slice(wire.indexOf("enum Op:"), wire.indexOf("var allowedArguments")).matchAll(/case \w+ = "(\w+)"/g)].map((m) => m[1]);
  assert.deepEqual(ops, ["create_room", "list_rooms", "read_room_context", "finish_room"]);
  const service = read("sources/Aurelian/Agents/iTermRoomAgentService.swift");
  assert.doesNotMatch(service, /\.archive\(|\.remove\(id|removeItem|trashItem/, "the service never archives or deletes");
  const backend = read("sources/Aurelian/Agents/iTermRoomAgentRoomsBackend.swift");
  const archives = [...backend.matchAll(/factory\.archive\(/g)];
  assert.equal(archives.length, 1);
  assert.match(backend, /catch \{\s*\/\/ Take back the half-made room, as Create's Room does\.\s*_ = try\? factory\.archive\(room/, "only its own half-made room");
  assert.doesNotMatch(backend, /store\.remove/);
  for (const line of service.split("\n").filter((l) => /\blog\(/.test(l))) {
    assert.doesNotMatch(line, /\\\((request\.)?token\)/, `a log line never names a token: ${line.trim()}`);
  }
});

test("the 2041-room tool is its own target, copied into the app beside ShellLauncher", () => {
  const project = read("iTerm2.xcodeproj/project.pbxproj");
  const target = project.match(/(\w+) \/\* 2041-room \*\/ = \{\s*isa = PBXNativeTarget;[\s\S]*?\n\t\t\};/);
  assert.ok(target, "a native target");
  assert.match(target[0], /productType = "com\.apple\.product-type\.tool";/);
  const sources = target[0].match(/(\w+) \/\* Sources \*\/,/)[1];
  const phase = project.match(new RegExp(`${sources} /\\* Sources \\*/ = \\{[\\s\\S]*?files = \\(([\\s\\S]*?)\\);`))[1];
  assert.deepEqual([...phase.matchAll(/\/\* (\S+) in Sources \*\//g)].map((m) => m[1]), ["main.swift", "iTermRoomAgentWire.swift"],
    "the tool is the wire and a main: nothing of the app's");
  const executables = project.match(/\/\* CopyFiles \*\/ = \{\s*isa = PBXCopyFilesBuildPhase;\s*buildActionMask = \d+;\s*dstPath = "";\s*dstSubfolderSpec = 6;\s*files = \(([\s\S]*?)\);/g)
    .find((phase) => phase.includes("ShellLauncher in CopyFiles"));
  assert.match(executables, /\/\* 2041-room in CopyFiles \*\//);
  assert.match(project, /\/\* 2041-room in CopyFiles \*\/ = \{isa = PBXBuildFile; fileRef = \w+ \/\* 2041-room \*\/; settings = \{ATTRIBUTES = \(CodeSignOnCopy, \); \}; \};/);
  const dependency = project.match(/(\w+) \/\* PBXTargetDependency \*\/ = \{\s*isa = PBXTargetDependency;\s*target = (\w+) \/\* 2041-room \*\/;/);
  assert.equal(dependency[2], target[1]);
  const app = project.match(/874206460564169600CFC3F1 \/\* iTerm2 \*\/ = \{[\s\S]*?dependencies = \(([\s\S]*?)\);/)[1];
  assert.ok(app.includes(`${dependency[1]} /* PBXTargetDependency */`), "the app is built after it");
  const configurations = project.match(new RegExp(`Build configuration list for PBXNativeTarget "2041-room" \\*/ = \\{[\\s\\S]*?buildConfigurations = \\(([\\s\\S]*?)\\);`))[1];
  const names = [...configurations.matchAll(/\/\* (\w+) \*\//g)].map((m) => m[1]);
  assert.deepEqual(names, ["Development", "Deployment", "Beta", "Nightly"]);

  for (const name of AGENTS) {
    assert.match(project, new RegExp(`path = "sources/Aurelian/Agents/${name.replace(".", "\\.")}"`));
  }
  const appSources = project.match(/A66717861DCE36C3000CE608 \/\* Sources \*\/ = \{[\s\S]*?files = \(([\s\S]*?)\);/)[1];
  for (const name of AGENTS) {
    assert.equal(appSources.split(`/* ${name} in Sources */,`).length - 1, 1, `${name} compiled once into the app`);
  }
  assert.doesNotMatch(appSources, /main\.swift in Sources/, "the tool's main is not the app's");
});

test("the native test compiles every Agents file it tests", () => {
  const native = read("tests/aurelian_room_agent_native.swift");
  const header = native.slice(0, native.indexOf("import "));
  for (const name of AGENTS.filter((n) => n !== "iTermRoomAgentServer.swift")) {
    assert.ok(header.includes(`sources/Aurelian/Agents/${name}`), `${name} is in the run command`);
  }
  assert.ok(header.includes("sources/Aurelian/Agents/RoomTool/main.swift"), "and the tool it runs");
});
