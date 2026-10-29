// The sidecar browser's popups (window.open, a Google sign-in window). WebKit
// throws "Returned WKWebView was not created with the given configuration"
// when a page's new window is answered with any other web view; 2041 aborted
// on that when x.com opened Google's sign-in. Source-level checks; the WebKit
// behaviour was reproduced with a standalone harness (old: SIGABRT with that
// reason; new: popup opens and closes itself).
// Run: node --test tests/aurelian_sidecar_popup_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const root = readFileSync(new URL("../sources/TerminalView/iTermRootTerminalView.m", import.meta.url), "utf8");
const fn = (signature) => {
  const start = root.indexOf(signature);
  assert.notEqual(start, -1, `missing ${signature}`);
  return root.slice(start, root.indexOf("\n}\n", start) + 2);
};

test("a page's new window is made from the configuration WebKit passes", () => {
  const tab = fn("- (WKWebView *)createBrowserTabWithURL:(NSURL *)url\n                         configuration:(WKWebViewConfiguration *)configuration");
  assert.match(tab, /configuration\s*\? \[self newBrowserWebViewWithConfiguration:configuration\]\s*: \(\[_browserAdapter createTabWebView\] \?: \[self newBrowserWebView\]\)/);
  // The adapter makes its own configuration, so it must never answer a popup.
  assert.doesNotMatch(tab, /The `configuration:` argument is ignored/);
  // WebKit loads the popup itself.
  assert.match(tab, /if \(url && !configuration\) \{/);
  assert.match(fn("- (WKWebView *)webView:(WKWebView *)webView\ncreateWebViewWithConfiguration:(WKWebViewConfiguration *)configuration"),
    /createBrowserTabWithURL:navigationAction\.request\.URL\s*configuration:configuration/);
});

test("a popup that closes itself closes its tab", () => {
  const close = fn("- (void)webViewDidClose:(WKWebView *)webView {");
  assert.match(close, /const NSInteger index = \[self browserTabIndexForWebView:webView\];\n {4}if \(index >= 0\) \{\n {8}\[self closeBrowserTabAtIndex:index\];/);
  // No confirmation sheet: the page closed it, not the user.
  assert.doesNotMatch(close, /confirmCloseBrowserTabAtIndex/);
});
