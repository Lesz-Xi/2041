(() => {
  /**
   * Snapshot the captured document for reconstruction / export without
   * asking the live origin for its scripts again.
   *
   * Token extraction already ran against the live DOM. This clone is only
   * for the Preview reconstruction and source.html. `<base href>` stays so
   * relative CSS / images / fonts still resolve; script-like fetches do not.
   */
  const PREFETCH_REL = /^(modulepreload|preload|prefetch|dns-prefetch|preconnect)$/i;
  const JS_HREF = /\.m?js(\?|#|$)/i;
  const SCRIPT_AS = /^(script|worker|audioworklet|paintworklet|serviceworker|sharedworker|module)$/i;

  function isScriptishLink(el) {
    const rel = (el.getAttribute("rel") || "").trim();
    const as = (el.getAttribute("as") || "").trim().toLowerCase();
    const href = el.getAttribute("href") || "";
    if (SCRIPT_AS.test(as)) {
      return true;
    }
    if (/modulepreload/i.test(rel)) {
      return true;
    }
    if (PREFETCH_REL.test(rel) && JS_HREF.test(href)) {
      return true;
    }
    return false;
  }

  try {
    const root = document.documentElement.cloneNode(true);
    root.querySelectorAll("script").forEach((el) => el.remove());
    root.querySelectorAll(
      "#onetrust-consent-sdk, #onetrust-banner-sdk, #onetrust-pc-sdk, .onetrust-pc-dark-filter, #CybotCookiebotDialog, #qc-cmp2-container, #didomi-host, #didomi-popup, #truste-consent-track, [id^='sp_message_container']",
    ).forEach((el) => el.remove());
    root.querySelectorAll("link").forEach((el) => {
      if (isScriptishLink(el)) {
        el.remove();
      }
    });
    root.querySelectorAll("meta[http-equiv]").forEach((el) => {
      if ((el.getAttribute("http-equiv") || "").toLowerCase() === "refresh") {
        el.remove();
      }
    });

    let head = root.querySelector("head");
    if (!head) {
      head = document.createElement("head");
      root.insertBefore(head, root.firstChild);
    }

    if (!head.querySelector("base")) {
      const base = document.createElement("base");
      base.setAttribute("href", document.baseURI || location.href);
      head.insertBefore(base, head.firstChild);
    }

    if (!head.querySelector('meta[http-equiv="Content-Security-Policy"]')) {
      const csp = document.createElement("meta");
      csp.setAttribute("http-equiv", "Content-Security-Policy");
      csp.setAttribute("content", "script-src 'none'; worker-src 'none'; object-src 'none'");
      head.insertBefore(csp, head.firstChild);
    }

    const doctype = document.doctype ? `<!DOCTYPE ${document.doctype.name}>` : "";
    return doctype + root.outerHTML;
  } catch (e) {
    return "";
  }
})();
