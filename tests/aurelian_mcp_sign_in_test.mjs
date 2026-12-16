// MCP sign-in as a setting (Settings › Plugins & MCP): the rows, and how they
// run Twin-Sparrow's CLI. Run: node --test tests/aurelian_mcp_sign_in_test.mjs
// The model (what the CLI's JSON means, which links open) is tested natively:
// tests/aurelian_mcp_sign_in_native.swift.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const service = read("sources/Aurelian/Settings/iTermMcpSignIn.swift");
const controller = read("sources/Aurelian/Settings/iTermWorkspaceSettingsController.swift");

test("each server's row offers what its state allows", () => {
  const rows = controller.slice(controller.indexOf("private static func signInRow"), controller.indexOf("private static let projectColours"));
  assert.match(rows, /case \.signedIn:[\s\S]*?control: \.action\("Sign Out"\)[\s\S]*?signIn\.signOut\(id, directory: directory\)/);
  assert.match(rows, /case \.signingIn:[\s\S]*?control: \.action\("Cancel"\)[\s\S]*?signIn\.cancelSignIn\(id\)/);
  assert.match(rows, /case \.failed\(let why\):[\s\S]*?control: \.action\("Sign In…"\)[\s\S]*?signIn\.signIn\(id, directory: directory\)/);
  assert.match(rows, /case \.needsSignIn, \.signedOut:[\s\S]*?control: \.action\("Sign In…"\)/);
  assert.match(rows, /case \.unreachable\(let why\):[\s\S]*?control: \.info/);
  assert.match(rows, /case \.checking, \.local, \.key, \.open:\s*return nil/, "a server with nothing to sign in to keeps its plain row");
  assert.match(rows, /guard let state, iTermMcpSignInModel\.isServerName\(id\) else \{\s*return nil/);
  const plugins = controller.slice(controller.indexOf("private func pluginRows()"), controller.indexOf("private static func signInRow"));
  assert.match(plugins, /if shown == "listed", let row = Self\.signInRow\(/, "a disabled, invalid or unlisted server keeps saying so");
  assert.match(plugins, /signIn\.refreshIfStale\(directory: directory\)/);
  assert.match(plugins, /source\?\.settingsRefreshMcpConnections\(\)\s*signIn\.refresh\(directory: directory\)/, "Refresh refreshes the sign-ins too");
  assert.match(plugins, /a running session picks it up on \/mcp reload/);
  assert.match(controller, /iTermMcpSignIn\.didChangeNotification,\s*(iTermChatAgents\.didChangeNotification,\s*)?(iTermChatStore\.paperDidChangeNotification,\s*)?\]/, "the page redraws when a state changes");
});

test("it runs Twin-Sparrow's CLI, as the Library finds it, with exactly these commands", () => {
  const commands = [...service.matchAll(/\["mcp", [^\]]+\]/g)].map((m) => m[0]);
  assert.deepEqual(commands, ['["mcp", "status", "--probe", "--json"]', '["mcp", "logout", name, "--json"]', '["mcp", "login", name, "--json"]']);
  assert.equal(service.split("iTermSessionLibraryActions.shared.findTwinSparrowCLI").length - 1, 3, "one way to find the CLI");
  assert.match(service, /guard iTermMcpSignInModel\.isServerName\(name\), logins\[name\] == nil else \{ return \}/, "login: a server name, once at a time");
  assert.match(service, /func signOut[\s\S]*?guard iTermMcpSignInModel\.isServerName\(name\) else \{ return \}/);
  const library = read("sources/Browser/Library/iTermSessionLibraryActions.swift");
  assert.match(library, /func findTwinSparrowCLI\(_ completion:/);
  assert.match(library, /let environment = Self\.cliEnvironment\(path: found\.path\)/, "the Library runs with the same environment");
});

test("the link it opens is the model's, and a token never passes through 2041", () => {
  const opens = [...service.matchAll(/NSWorkspace\.shared\.open\((\w+)\)/g)].map((m) => m[1]);
  assert.deepEqual(opens, ["url"]);
  assert.match(service, /case \.authorize\(let url\):\s*NSWorkspace\.shared\.open\(url\)/, "only an authorize event, which the model made from a checked link");
  const model = read("sources/Aurelian/Settings/iTermMcpSignInModel.swift");
  assert.match(model, /case "authorize":\s*return \(object\["url"\] as\? String\)\.flatMap\(authorizationURL\)/);
  for (const source of [service, model]) {
    assert.doesNotMatch(source, /contentsOfFile|Data\(contentsOf|FileManager\.default\.contents/, "nothing reads Twin-Sparrow's files");
    assert.doesNotMatch(source, /access_token|refresh_token|"tokens"/);
  }
});

test("a sign-in under way ends with the app, and keeps its state through a refresh", () => {
  assert.match(service, /NSApplication\.willTerminateNotification[\s\S]*?self\?\.logins\.values\.forEach \{ \$0\.terminate\(\) \}/);
  assert.match(service, /for name in logins\.keys \{\s*next\[name\] = \.signingIn/);
  assert.match(service, /let cancelled = finished\.terminationReason == \.uncaughtSignal/);
});

test("the rail gives Settings the folder to sign in from", () => {
  const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");
  assert.match(rail, /- \(NSString \*\)settingsMcpDirectory \{\s*return self\.sidebarMcpDirectory\.length \? self\.sidebarMcpDirectory : nil;/);
  assert.match(controller, /func settingsMcpDirectory\(\) -> String\?/);
});

test("both files are compiled once, into the app", () => {
  const project = read("iTerm2.xcodeproj/project.pbxproj");
  for (const name of ["iTermMcpSignInModel.swift", "iTermMcpSignIn.swift"]) {
    assert.equal(project.split(`/* ${name} in Sources */,`).length - 1, 1, `${name} compiled once`);
    assert.match(project, new RegExp(`path = "sources/Aurelian/Settings/${name.replace(".", "\\.")}"`));
  }
});
