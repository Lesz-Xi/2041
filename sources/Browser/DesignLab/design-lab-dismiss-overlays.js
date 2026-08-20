(() => {
  /**
   * Dismiss known legal/compliance overlays before design capture.
   *
   * The readiness gate treats a stable cookie sheet as "settled" and then
   * measures it as the system. These vendors are not the designed page.
   * Conservative list — do not match generic dialog roles.
   *
   * Preference: the site's own Reject / decline control, then Accept, then
   * remove the overlay root if it is still painted.
   */
  const VENDORS = [
    {
      id: "onetrust",
      roots: ["#onetrust-consent-sdk", "#onetrust-banner-sdk", "#onetrust-pc-sdk"],
      click: [
        "#onetrust-reject-all-handler",
        "button[id*='reject-all' i]",
        "#onetrust-accept-btn-handler",
        "button.ot-bnr-save-handler",
        "#onetrust-close-btn-handler",
      ],
      remove: ["#onetrust-consent-sdk", "#onetrust-banner-sdk", ".onetrust-pc-dark-filter"],
    },
    {
      id: "cookiebot",
      roots: ["#CybotCookiebotDialog", "#CybotCookiebotDialogBody"],
      click: [
        "#CybotCookiebotDialogBodyButtonDecline",
        "#CybotCookiebotDialogBodyLevelButtonLevelOptinDeclineAll",
        "#CybotCookiebotDialogBodyButtonAccept",
        "#CybotCookiebotDialogBodyLevelButtonAccept",
      ],
      remove: ["#CybotCookiebotDialog"],
    },
    {
      id: "quantcast",
      roots: ["#qc-cmp2-container", ".qc-cmp2-container"],
      click: [
        ".qc-cmp2-summary-buttons button[mode='secondary']",
        ".qc-cmp2-footer button",
      ],
      remove: ["#qc-cmp2-container"],
    },
    {
      id: "didomi",
      roots: ["#didomi-host", "#didomi-popup", "#didomi-notice"],
      click: ["#didomi-notice-disagree-button", "#didomi-notice-agree-button"],
      remove: ["#didomi-host", "#didomi-popup"],
    },
    {
      id: "trustarc",
      roots: ["#truste-consent-track", "#consent_blackbar"],
      click: [".truste-button2", ".truste-button1"],
      remove: ["#truste-consent-track", "#consent_blackbar"],
    },
    {
      id: "sourcepoint",
      roots: ["[id^='sp_message_container']"],
      click: [
        "button[title='Reject All']",
        "button[title='Reject all']",
        "button[title='Accept All']",
        "button[title='Accept all']",
      ],
      remove: ["[id^='sp_message_container']"],
    },
  ];

  function isVisible(el) {
    if (!el || !el.getBoundingClientRect) {
      return false;
    }
    const style = window.getComputedStyle(el);
    if (style.display === "none" || style.visibility === "hidden" || parseFloat(style.opacity) === 0) {
      return false;
    }
    const rect = el.getBoundingClientRect();
    return rect.width > 2 && rect.height > 2;
  }

  function firstVisible(selectors) {
    for (const selector of selectors) {
      try {
        const matches = document.querySelectorAll(selector);
        for (const el of matches) {
          if (isVisible(el)) {
            return el;
          }
        }
      } catch (e) {
        // Invalid selector — skip this vendor entry.
      }
    }
    return null;
  }

  const vendors = [];
  let dismissed = false;

  for (const vendor of VENDORS) {
    if (!firstVisible(vendor.roots)) {
      continue;
    }
    if (vendors.indexOf(vendor.id) === -1) {
      vendors.push(vendor.id);
    }
    const button = firstVisible(vendor.click);
    if (button) {
      try {
        button.click();
        dismissed = true;
      } catch (e) {
        // Fall through to remove.
      }
    }
    for (const selector of vendor.remove) {
      try {
        document.querySelectorAll(selector).forEach((el) => {
          if (isVisible(el) || el.parentNode) {
            el.remove();
            dismissed = true;
          }
        });
      } catch (e) {
        // Ignore.
      }
    }
  }

  if (dismissed) {
    try {
      document.documentElement.style.overflow = "";
      if (document.body) {
        document.body.style.overflow = "";
        document.body.style.position = "";
      }
    } catch (e) {
      // Ignore.
    }
  }

  const remaining = VENDORS.some((vendor) => firstVisible(vendor.roots));
  return { dismissed, vendors, remaining };
})();
