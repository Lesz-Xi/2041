(() => {
  const MAX_ELEMENTS = 180;
  const MAX_REGIONS = 64;
  const MAX_COMPONENTS = 96;
  const MAX_LAYER_NODES = 160;
  const MAX_LAYER_CANDIDATES = 2000;
  const MAX_STATE_RULES = 400;
  const MAX_STATE_TARGETS = 48;
  const MAX_CSS_VARIABLES = 200;
  const MAX_CSS_VARIABLE_VALUE_LENGTH = 120;
  const MAX_SHADOW_DEPTH = 3;
  const MAX_SHADOW_ROOTS = 64;
  const MIN_AREA = 20 * 20;
  // A canvas this large is very likely a WebGL/WebGPU surface rather than a 2D
  // badge; `getContext` having been called is not observable, so this heuristic
  // is the practical proxy. Reported as heuristic in `coverage.webglCanvases`.
  const WEBGL_CANVAS_AREA_HEURISTIC = 10000;
  const STORE_KEY = '__aurelianEvidenceV2';
  // Branded sentinel: the page itself could define this global (this is page JS),
  // so only a store carrying our brand and the expected shape is trusted.
  const STORE_BRAND = 'aurelian.design-evidence.store.v1';

  const viewport = {
    width: window.innerWidth || document.documentElement.clientWidth || 0,
    height: window.innerHeight || document.documentElement.clientHeight || 0,
    scrollX: window.scrollX || 0,
    scrollY: window.scrollY || 0,
    devicePixelRatio: window.devicePixelRatio || 1
  };
  const documentSize = {
    width: Math.max(document.documentElement.scrollWidth || 0, document.body ? document.body.scrollWidth || 0 : 0, viewport.width),
    height: Math.max(document.documentElement.scrollHeight || 0, document.body ? document.body.scrollHeight || 0 : 0, viewport.height)
  };

  /* ---------- accumulation store ----------
   *
   * The native driver evaluates this script once per captured section during the
   * scroll-through. Each pass merges into `window.__aurelianEvidenceV2` and the
   * FULL merged evidence object is returned every time, so downstream consumers
   * always see the best data collected so far. Token counts are kept as raw
   * frequency maps in the store and merged by SUMMING counts; ranking/slicing
   * happens only when the returned object is built, so multi-pass counts stay
   * meaningful.
   */

  function freshCoverage() {
    return {
      elementsScanned: 0,
      shadowRoots: 0,
      iframesSameOrigin: 0,
      iframesCrossOrigin: 0,
      canvasElements: 0,
      webglCanvases: 0,
      sheetsRead: 0,
      sheetsBlocked: 0,
      adoptedSheetsRead: 0,
      extractionPasses: 0,
      passFailures: 0
    };
  }

  function freshCounts() {
    return { colors: {}, typography: {}, spacing: {}, radius: {}, effects: {} };
  }

  function freshStore() {
    return {
      brand: STORE_BRAND,
      evidence: [],
      layerNodes: [],
      regions: [],
      components: [],
      interactions: [],
      cssVariables: {},
      counts: freshCounts(),
      coverage: freshCoverage()
    };
  }

  function isUsableStore(value) {
    return !!value && typeof value === 'object' && value.brand === STORE_BRAND &&
      Array.isArray(value.evidence) && Array.isArray(value.layerNodes) &&
      Array.isArray(value.regions) && Array.isArray(value.components) &&
      Array.isArray(value.interactions) &&
      !!value.counts && typeof value.counts === 'object' &&
      !!value.coverage && typeof value.coverage === 'object' &&
      !!value.cssVariables && typeof value.cssVariables === 'object';
  }

  let store = null;
  try {
    store = window[STORE_KEY];
  } catch (e) {
    store = null;
  }
  store = isUsableStore(store) ? store : freshStore();
  try {
    window[STORE_KEY] = store;
  } catch (e) {
    // Hostile or read-only global: keep accumulating into the local store. The
    // returned object is still correct for this pass; later passes start fresh.
  }

  /* ---------- merge helpers (pure) ---------- */

  function bump(map, key) {
    if (key) {
      map[key] = (map[key] || 0) + 1;
    }
  }

  function mergeCounts(target, source) {
    for (const key of Object.keys(source || {})) {
      target[key] = (target[key] || 0) + source[key];
    }
    return target;
  }

  /**
   * Concatenate `incoming` onto `existing`, deduped by key (first occurrence
   * wins), capped. When `merger` is given, a duplicate key merges the two rows
   * instead of dropping the later one.
   */
  function mergeRowsByKey(existing, incoming, keyOf, cap, merger) {
    const index = new Map();
    const result = [];
    for (const row of existing) {
      const key = keyOf(row);
      if (!key || index.has(key)) {
        continue;
      }
      index.set(key, result.length);
      result.push(row);
    }
    for (const row of incoming) {
      const key = keyOf(row);
      if (!key) {
        continue;
      }
      if (index.has(key)) {
        if (merger) {
          result[index.get(key)] = merger(result[index.get(key)], row);
        }
        continue;
      }
      index.set(key, result.length);
      result.push(row);
    }
    return result.slice(0, cap);
  }

  /** Union the changed-property set of two rows for the same element+state. */
  function mergeInteractionRows(a, b) {
    const changes = (a.changes || []).slice();
    const positionOf = {};
    changes.forEach((change, i) => { positionOf[change.property] = i; });
    for (const change of (b.changes || [])) {
      if (Object.prototype.hasOwnProperty.call(positionOf, change.property)) {
        // The later declaration wins, matching cascade order.
        changes[positionOf[change.property]] = change;
      } else {
        positionOf[change.property] = changes.length;
        changes.push(change);
      }
    }
    return Object.assign({}, a, {
      changes,
      transition: b.transition || a.transition
    });
  }

  /* ---------- shared element helpers ---------- */

  function normalizedColor(value) {
    if (!value || value === 'transparent' || value === 'rgba(0, 0, 0, 0)') {
      return '';
    }
    return value;
  }

  /** SVG elements expose className as SVGAnimatedString, not a string. */
  function classNameString(element) {
    if (typeof element.className === 'string') {
      return element.className;
    }
    return (element.getAttribute && element.getAttribute('class')) || '';
  }

  function cssPath(element) {
    if (!element || !element.tagName) {
      return '';
    }
    const parts = [];
    let node = element;
    while (node && node.nodeType === Node.ELEMENT_NODE && parts.length < 5) {
      let part = node.tagName.toLowerCase();
      if (node.id) {
        part += `#${node.id}`;
        parts.unshift(part);
        break;
      }
      const className = (node.getAttribute('class') || '').trim().split(/\s+/).filter(Boolean).slice(0, 2).join('.');
      if (className) {
        part += `.${className}`;
      }
      const parent = node.parentElement;
      if (parent) {
        const siblings = Array.from(parent.children).filter(child => child.tagName === node.tagName);
        if (siblings.length > 1) {
          part += `:nth-of-type(${siblings.indexOf(node) + 1})`;
        }
      }
      parts.unshift(part);
      node = parent;
    }
    return parts.join(' > ');
  }

  function textSample(element) {
    const text = (element.innerText || element.textContent || '').replace(/\s+/g, ' ').trim();
    return text.length > 96 ? `${text.slice(0, 93)}…` : text;
  }

  /** Direct text-node content only — labels and nav links on sparse DOM sites. */
  function hasDirectText(element) {
    const nodes = element.childNodes;
    if (!nodes) {
      return false;
    }
    for (let i = 0; i < nodes.length; i++) {
      const node = nodes[i];
      if (node.nodeType === 3 && (node.textContent || '').trim().length >= 2) {
        return true;
      }
    }
    return false;
  }

  function roleFor(element) {
    const tag = element.tagName.toLowerCase();
    if (element.getAttribute('role')) {
      return element.getAttribute('role');
    }
    if (/^h[1-6]$/.test(tag)) {
      return 'heading';
    }
    if (tag === 'nav' || tag === 'header' || tag === 'main' || tag === 'footer' || tag === 'section' || tag === 'article') {
      return tag;
    }
    if (tag === 'button' || tag === 'a') {
      return 'action';
    }
    if (tag === 'img' || tag === 'picture' || tag === 'svg') {
      return 'media';
    }
    return 'element';
  }

  /**
   * Legal/compliance overlays are not the designed page. Skip them so a
   * cookie sheet that survived dismiss cannot become display-lg / card tokens.
   * Keep this list aligned with design-lab-dismiss-overlays.js.
   */
  const OVERLAY_ID_RE = /^(onetrust-|CybotCookiebot|qc-cmp2|didomi-|truste-consent|sp_message_container)/i;
  const OVERLAY_TOKEN_RE = /onetrust|ot-sdk|cookiebot|qc-cmp2|didomi|truste-consent|sp_choice/i;

  function isOverlayChrome(element) {
    let node = element;
    while (node && node.nodeType === Node.ELEMENT_NODE) {
      const id = node.id || '';
      if (OVERLAY_ID_RE.test(id) || OVERLAY_TOKEN_RE.test(id + ' ' + classNameString(node))) {
        return true;
      }
      node = node.parentElement;
    }
    return false;
  }

  function rankedTokenMap(map, prefix, limit, mapper) {
    return Array.from(map.entries())
      .sort((a, b) => b[1] - a[1])
      .slice(0, limit)
      .reduce((result, entry, index) => {
        result[`${prefix}${index + 1}`] = mapper(entry[0], entry[1]);
        return result;
      }, {});
  }

  /** Document-space rect: this script runs at non-zero scroll offsets. */
  function rectFor(element) {
    const rect = element.getBoundingClientRect();
    return {
      x: Math.round(rect.left + viewport.scrollX),
      y: Math.round(rect.top + viewport.scrollY),
      width: Math.round(rect.width),
      height: Math.round(rect.height)
    };
  }

  function hasUsefulRect(rect) {
    return rect.width > 0 && rect.height > 0 && rect.width * rect.height >= MIN_AREA;
  }

  function uniqueBySelector(items) {
    const seen = new Set();
    const result = [];
    for (const item of items) {
      if (!item.selector || seen.has(item.selector)) {
        continue;
      }
      seen.add(item.selector);
      result.push(item);
    }
    return result;
  }

  function depthFor(element) {
    let depth = 0;
    let node = element;
    while (node && node.parentElement && node !== document.body) {
      depth += 1;
      node = node.parentElement;
    }
    return depth;
  }

  function repeatKeyFor(element, parentSelector) {
    const className = (element.getAttribute('class') || '').trim().split(/\s+/).filter(Boolean).slice(0, 2).join('.');
    const tag = element.tagName.toLowerCase();
    const role = roleFor(element);
    return [parentSelector || 'root', tag, role, className].filter(Boolean).join('|');
  }

  function styleFor(element) {
    const style = window.getComputedStyle(element);
    return {
      color: normalizedColor(style.color),
      backgroundColor: normalizedColor(style.backgroundColor),
      fontFamily: style.fontFamily || '',
      fontSize: style.fontSize || '',
      fontWeight: style.fontWeight || '',
      lineHeight: style.lineHeight || '',
      letterSpacing: style.letterSpacing || '',
      margin: [style.marginTop, style.marginRight, style.marginBottom, style.marginLeft].join(' '),
      padding: [style.paddingTop, style.paddingRight, style.paddingBottom, style.paddingLeft].join(' '),
      borderRadius: style.borderRadius || '',
      boxShadow: style.boxShadow && style.boxShadow !== 'none' ? style.boxShadow : ''
    };
  }

  function layerNodeFor(entry, index) {
    const element = entry.element;
    const rect = rectFor(element);
    if (!hasUsefulRect(rect)) {
      return null;
    }
    const parent = element.parentElement;
    const parentSelector = parent && parent !== document.body ? cssPath(parent) : '';
    const siblings = parent ? Array.from(parent.children).filter(child => child.nodeType === Node.ELEMENT_NODE) : [];
    const siblingIndex = siblings.indexOf(element);
    const role = roleFor(element);
    const tag = element.tagName.toLowerCase();
    const text = textSample(element);
    const childCount = element.children ? element.children.length : 0;
    const repeatKey = repeatKeyFor(element, parentSelector);
    const siblingCount = siblings.length;
    const repeatCandidate = siblingCount > 1 && ['article', 'section', 'div', 'li', 'a', 'button'].includes(tag);
    const componentCandidate = repeatCandidate || ['action', 'media', 'heading'].includes(role) || /card|item|product|button|nav/i.test(classNameString(element));
    const contentCandidate = !!text && ['heading', 'action', 'element'].includes(role);
    return {
      id: `layer-node-${index + 1}`,
      selector: entry.prefix + cssPath(element),
      parentSelector,
      role,
      tag,
      text,
      rect,
      style: styleFor(element),
      depth: depthFor(element),
      childCount,
      siblingIndex: Math.max(0, siblingIndex),
      siblingCount,
      repeatKey,
      candidate: {
        component: componentCandidate,
        content: contentCandidate,
        collection: repeatCandidate && childCount > 0,
        interaction: tag === 'button' || tag === 'a' || element.getAttribute('role') === 'button'
      },
      provenance: 'layer-node'
    };
  }

  function layerNodePriority(node) {
    const candidate = node.candidate || {};
    if (candidate.interaction) return 0;
    if (candidate.component) return 1;
    if (candidate.content) return 2;
    if (candidate.collection) return 3;
    return 4;
  }

  /* ---------- selector helpers (pure) ---------- */

  // Functional pseudos whose inner selectors would break if the state pseudo
  // were stripped out of them; resting selectors containing them are skipped.
  const FUNCTIONAL_PSEUDO_RE = /:(?:is|where|has)\(/;

  /**
   * Top-level comma split that ignores commas inside parens and quoted strings
   * (e.g. `:is(a, b)`, `[href="a,b"]`). Naively splitting on ',' mangles both.
   */
  function splitSelectorList(selectorText) {
    const parts = [];
    let depth = 0;
    let quote = '';
    let current = '';
    for (let i = 0; i < selectorText.length; i++) {
      const ch = selectorText[i];
      if (quote) {
        current += ch;
        if (ch === quote && selectorText[i - 1] !== '\\') {
          quote = '';
        }
        continue;
      }
      if (ch === '"' || ch === "'") {
        quote = ch;
        current += ch;
        continue;
      }
      if (ch === '(') {
        depth += 1;
      } else if (ch === ')') {
        depth = Math.max(0, depth - 1);
      }
      if (ch === ',' && depth === 0) {
        parts.push(current);
        current = '';
        continue;
      }
      current += ch;
    }
    if (current.trim()) {
      parts.push(current);
    }
    return parts;
  }

  /**
   * Interaction states, most-specific first: `:focus-within` and
   * `:focus-visible` must be tested before `:focus` so the longer token is
   * never claimed by — or stripped as — its prefix.
   */
  const INTERACTION_STATES = ['focus-within', 'focus-visible', 'focus', 'hover', 'active'];

  function stateInSelector(selectorText) {
    for (const state of INTERACTION_STATES) {
      if (new RegExp(':' + state + '\\b').test(selectorText)) {
        return state;
      }
    }
    return '';
  }

  // Strip exactly the matched pseudo-class token (never a prefix of a longer
  // one) so the rule can be matched back to real elements at rest.
  function restingSelector(selectorText, state) {
    const stripRe = new RegExp(':' + state + '\\b', 'g');
    return splitSelectorList(selectorText)
      .map(part => part.replace(stripRe, '').trim())
      .filter(part => part.length > 0 && part.indexOf('::') === -1 && !FUNCTIONAL_PSEUDO_RE.test(part))
      .join(', ');
  }

  /* ---------- pass scaffolding ----------
   *
   * Each pass runs in its own try/catch: a SecurityError or a page navigating
   * mid-run must not discard the other passes' evidence.
   */

  const coverageDelta = freshCoverage();
  let interactionCoverage = { sheetsRead: 0, sheetsBlocked: 0, adoptedSheetsRead: 0, rulesFound: 0, targetsMatched: 0 };
  const passCounts = freshCounts();
  let passEvidence = [];
  let passLayerNodes = [];
  let passRegions = [];
  let passComponents = [];
  let passInteractions = [];
  let passCssVariables = {};
  let censusEntries = [];

  function runPass(fn) {
    try {
      fn();
    } catch (e) {
      coverageDelta.passFailures += 1;
    }
  }

  /**
   * Collect elements including open shadow roots (bounded to MAX_SHADOW_DEPTH
   * levels). Shadow-hosted entries carry a `host >>> inner` selector prefix so
   * their provenance is visible in dedup keys.
   */
  function collectElements() {
    const entries = [];
    let shadowRoots = 0;
    function walk(root, prefix, shadowDepth) {
      if (!root || !root.querySelectorAll) {
        return;
      }
      for (const element of Array.from(root.querySelectorAll('*'))) {
        entries.push({ element, prefix });
        const shadow = element.shadowRoot;
        if (shadow) {
          shadowRoots += 1;
          if (shadowDepth < MAX_SHADOW_DEPTH) {
            walk(shadow, prefix + cssPath(element) + ' >>> ', shadowDepth + 1);
          }
        }
      }
    }
    walk(document.body, '', 0);
    return { entries, shadowRoots };
  }

  function collectOpenShadowRoots() {
    const roots = [];
    function walk(root, depth) {
      if (!root || !root.querySelectorAll || roots.length >= MAX_SHADOW_ROOTS) {
        return;
      }
      for (const element of Array.from(root.querySelectorAll('*'))) {
        if (roots.length >= MAX_SHADOW_ROOTS) {
          return;
        }
        if (element.shadowRoot) {
          roots.push(element.shadowRoot);
          if (depth < MAX_SHADOW_DEPTH) {
            walk(element.shadowRoot, depth + 1);
          }
        }
      }
    }
    walk(document.body, 0);
    return roots;
  }

  /* ---------- census pass: element evidence + raw token counts ---------- */

  runPass(() => {
    const collected = collectElements();
    coverageDelta.shadowRoots += collected.shadowRoots;
    censusEntries = collected.entries.filter(entry => !isOverlayChrome(entry.element));

    for (const entry of censusEntries) {
      const element = entry.element;
      coverageDelta.elementsScanned += 1;
      const rect = element.getBoundingClientRect();
      const width = Math.round(rect.width);
      const height = Math.round(rect.height);
      if (!width || !height) {
        continue;
      }
      // Keep the MIN_AREA floor, but small elements carrying direct text
      // (labels, nav links) still matter on sparse DOM sites.
      if (width * height < MIN_AREA && !hasDirectText(element)) {
        continue;
      }
      // Cull in document space: getBoundingClientRect is viewport-relative and
      // this script now runs at non-zero scroll offsets during scroll-through;
      // mixing the two spaces would wrongly cull elements once scrolled.
      const docTop = rect.top + viewport.scrollY;
      const docLeft = rect.left + viewport.scrollX;
      if (docTop + height < 0 || docTop > documentSize.height || docLeft + width < 0 || docLeft > documentSize.width) {
        continue;
      }

      const style = window.getComputedStyle(element);
      const color = normalizedColor(style.color);
      const backgroundColor = normalizedColor(style.backgroundColor);
      const borderRadius = style.borderRadius || '';
      const boxShadow = style.boxShadow && style.boxShadow !== 'none' ? style.boxShadow : '';
      const fontKey = `${style.fontFamily}|${style.fontSize}|${style.fontWeight}|${style.lineHeight}|${style.letterSpacing}`;
      const spacingKey = `${style.marginTop}|${style.marginRight}|${style.marginBottom}|${style.marginLeft}|${style.paddingTop}|${style.paddingRight}|${style.paddingBottom}|${style.paddingLeft}`;

      bump(passCounts.colors, color);
      bump(passCounts.colors, backgroundColor);
      bump(passCounts.typography, fontKey);
      bump(passCounts.spacing, spacingKey);
      if (borderRadius && borderRadius !== '0px') {
        bump(passCounts.radius, borderRadius);
      }
      bump(passCounts.effects, boxShadow);

      if (passEvidence.length >= MAX_ELEMENTS) {
        // Keep scanning for the coverage count, but stop paying for rows.
        continue;
      }

      passEvidence.push({
        kind: 'observed-layout-style',
        selector: entry.prefix + cssPath(element),
        role: roleFor(element),
        tag: element.tagName.toLowerCase(),
        text: textSample(element),
        rect: {
          x: Math.round(rect.left + viewport.scrollX),
          y: Math.round(rect.top + viewport.scrollY),
          width,
          height
        },
        area: width * height,
        style: {
          color,
          backgroundColor,
          fontFamily: style.fontFamily || '',
          fontSize: style.fontSize || '',
          fontWeight: style.fontWeight || '',
          lineHeight: style.lineHeight || '',
          letterSpacing: style.letterSpacing || '',
          margin: [style.marginTop, style.marginRight, style.marginBottom, style.marginLeft].join(' '),
          padding: [style.paddingTop, style.paddingRight, style.paddingBottom, style.paddingLeft].join(' '),
          borderRadius,
          boxShadow
        },
        provenance: 'observed'
      });
    }
  });

  /* ---------- layerNodes pass ----------
   *
   * Pre-filter candidates by tag name and other cheap checks BEFORE any
   * getBoundingClientRect / getComputedStyle / innerText work, so a huge DOM
   * cannot turn this pass into a layout storm.
   */
  const SKIP_LAYER_TAGS = {
    script: 1, style: 1, link: 1, meta: 1, title: 1, head: 1, noscript: 1, template: 1, br: 1, wbr: 1,
    path: 1, g: 1, defs: 1, symbol: 1, use: 1, clippath: 1, mask: 1, pattern: 1, marker: 1,
    lineargradient: 1, radialgradient: 1, stop: 1, circle: 1, ellipse: 1, line: 1,
    polyline: 1, polygon: 1, textpath: 1, tspan: 1, animate: 1, animatetransform: 1, filter: 1
  };

  runPass(() => {
    const candidates = censusEntries
      .filter(entry => !SKIP_LAYER_TAGS[(entry.element.tagName || '').toLowerCase()])
      .slice(0, MAX_LAYER_CANDIDATES);
    passLayerNodes = uniqueBySelector(candidates
      .map((entry, index) => layerNodeFor(entry, index))
      .filter(Boolean))
      .sort((a, b) => {
        const priorityDelta = layerNodePriority(a) - layerNodePriority(b);
        if (priorityDelta !== 0) return priorityDelta;
        const areaA = a.rect.width * a.rect.height;
        const areaB = b.rect.width * b.rect.height;
        return a.depth === b.depth ? areaB - areaA : a.depth - b.depth;
      })
      .slice(0, MAX_LAYER_NODES);
  });

  /* ---------- regions pass ---------- */

  runPass(() => {
    const semanticRegionSelectors = [
      'header',
      'nav',
      'main',
      'section',
      'article',
      'footer',
      '[role="banner"]',
      '[role="navigation"]',
      '[role="main"]',
      '[role="region"]',
      '[role="contentinfo"]',
      '[id]',
      '[class*="section"]',
      '[class*="hero"]',
      '[class*="collection"]',
      '[class*="product"]',
      '[class*="footer"]'
    ].join(',');

    passRegions = uniqueBySelector(Array.from(document.body ? document.body.querySelectorAll(semanticRegionSelectors) : [])
      .map((element, index) => {
        if (isOverlayChrome(element)) {
          return null;
        }
        const rect = rectFor(element);
        if (!hasUsefulRect(rect)) {
          return null;
        }
        return {
          id: `observed-region-${index + 1}`,
          selector: cssPath(element),
          role: roleFor(element),
          tag: element.tagName.toLowerCase(),
          text: textSample(element),
          rect,
          provenance: 'observed'
        };
      })
      .filter(Boolean))
      .slice(0, MAX_REGIONS);
  });

  /* ---------- components pass ---------- */

  runPass(() => {
    const componentSelectors = [
      'h1',
      'h2',
      'h3',
      'h4',
      'button',
      'a',
      'img',
      'picture',
      'svg',
      'iconify-icon',
      '[class*="card"]',
      '[class*="item"]',
      '[class*="product"]'
    ].join(',');

    const componentCandidates = uniqueBySelector([
      ...passEvidence.filter(item => ['action', 'media', 'heading'].includes(item.role)),
      ...Array.from(document.body ? document.body.querySelectorAll(componentSelectors) : [])
        .map(element => {
          if (isOverlayChrome(element)) {
            return null;
          }
          const rect = rectFor(element);
          if (!hasUsefulRect(rect)) {
            return null;
          }
          const role = roleFor(element);
          return {
            selector: cssPath(element),
            role,
            tag: element.tagName.toLowerCase(),
            text: textSample(element),
            rect,
            style: styleFor(element),
            provenance: role === 'heading' ? 'observed' : 'inferred'
          };
        })
        .filter(Boolean)
    ]);

    passComponents = componentCandidates
      .slice(0, MAX_COMPONENTS)
      .map((item, index) => ({
        id: `inferred-component-${index + 1}`,
        selector: item.selector,
        role: item.role,
        tag: item.tag,
        text: item.text,
        rect: item.rect,
        style: item.style,
        provenance: item.provenance || (item.role === 'heading' ? 'observed' : 'inferred')
      }));
  });

  /* ---------- interactions pass ----------
   *
   * A design system lives as much in its hover/focus/press behaviour as in its resting
   * palette, but `:hover` cannot be forced from script — dispatching mouseover does not
   * activate the pseudo-class. So we read the *declared* state rules out of the CSSOM and
   * diff them against each element's resting computed style. What we report is therefore
   * "declared by the author's stylesheet", which is exactly the contract a design system
   * is supposed to publish.
   *
   * Limits we must stay honest about: cross-origin stylesheets throw on `.cssRules`, and
   * JS-driven motion (Framer Motion, GSAP) never appears in the CSSOM at all. Both are
   * counted in `coverage` so the panel can say "partially observed" instead of "none".
   * adoptedStyleSheets (document and open shadow roots) never throw cross-origin and
   * are counted separately as `adoptedSheetsRead`.
   */
  const STATE_PROPERTIES = [
    'color', 'background-color', 'background-image', 'border-color', 'border-width',
    'box-shadow', 'opacity', 'transform', 'filter', 'text-decoration-color',
    'text-decoration-line', 'outline-color', 'outline-width', 'letter-spacing', 'scale'
  ];

  /** Collapse the many spellings of "nothing" so shorthand expansion isn't read as change. */
  function normalizedStateValue(value) {
    const v = (value || '').trim().toLowerCase();
    if (v === 'initial' || v === 'unset' || v === 'none' || v === 'auto' || v === '0s') {
      return 'none';
    }
    if (v === 'transparent' || v === 'rgba(0, 0, 0, 0)') {
      return 'transparent';
    }
    return v.replace(/\s+/g, ' ');
  }

  runPass(() => {
    const pass = { sheetsRead: 0, sheetsBlocked: 0, adoptedSheetsRead: 0, rulesFound: 0, targetsMatched: 0 };
    const stateRules = [];

    function walkRules(ruleList) {
      if (!ruleList || stateRules.length >= MAX_STATE_RULES) {
        return;
      }
      for (const rule of Array.from(ruleList)) {
        if (stateRules.length >= MAX_STATE_RULES) {
          return;
        }
        // Media / supports / layer blocks nest the rules we want.
        if (rule.cssRules && !rule.selectorText) {
          walkRules(rule.cssRules);
          continue;
        }
        const selectorText = rule.selectorText;
        if (!selectorText || !rule.style) {
          continue;
        }
        const state = stateInSelector(selectorText);
        if (!state) {
          continue;
        }
        // Ask for each property by name rather than enumerating the rule: a shorthand
        // (`border-color`, `background`) is not always listed, but is always readable.
        const declarations = {};
        let kept = 0;
        for (const property of STATE_PROPERTIES) {
          const value = rule.style.getPropertyValue(property);
          if (!value) {
            continue;
          }
          declarations[property] = value;
          kept += 1;
        }
        if (!kept) {
          continue;
        }
        stateRules.push({ selectorText, state, declarations });
        pass.rulesFound += 1;
      }
    }

    for (const sheet of Array.from(document.styleSheets || [])) {
      try {
        walkRules(sheet.cssRules);
        pass.sheetsRead += 1;
      } catch (e) {
        // Cross-origin stylesheet — unreadable by design, not a failure.
        pass.sheetsBlocked += 1;
      }
    }

    // adoptedStyleSheets are script-attached, so they never throw cross-origin.
    function walkAdopted(sheets) {
      for (const sheet of Array.from(sheets || [])) {
        try {
          walkRules(sheet.cssRules);
          pass.adoptedSheetsRead += 1;
        } catch (e) {
          // Not expected; ignore and keep walking.
        }
      }
    }
    walkAdopted(document.adoptedStyleSheets);
    for (const root of collectOpenShadowRoots()) {
      walkAdopted(root.adoptedStyleSheets);
    }

    const interactionsByKey = new Map();
    for (const rule of stateRules) {
      if (interactionsByKey.size >= MAX_STATE_TARGETS) {
        break;
      }
      const base = restingSelector(rule.selectorText, rule.state);
      if (!base) {
        continue;
      }
      let matches = [];
      try {
        matches = Array.from(document.querySelectorAll(base)).filter((el) => !isOverlayChrome(el));
      } catch (e) {
        continue; // selector not valid on its own (vendor syntax, dangling fragments)
      }
      // The largest painted match is the most representative instance of this
      // rule. Cache the rect once per element — never call
      // getBoundingClientRect inside a sort comparator.
      const sized = matches
        .map(el => {
          const r = el.getBoundingClientRect();
          return { el, width: r.width, height: r.height };
        })
        .filter(item => item.width > 0 && item.height > 0)
        .sort((a, b) => (b.width * b.height) - (a.width * a.height));
      const element = sized.length ? sized[0].el : null;
      if (!element) {
        continue;
      }
      const selector = cssPath(element);
      const key = selector + '::' + rule.state;
      const computed = window.getComputedStyle(element);
      const changes = [];
      for (const property of Object.keys(rule.declarations)) {
        const from = computed.getPropertyValue(property);
        const to = rule.declarations[property];
        // Only a real difference is a design decision worth reporting. Shorthand expansion
        // produces spurious pairs like `none` → `initial`; those are not state changes.
        if (to && normalizedStateValue(from) !== normalizedStateValue(to)) {
          changes.push({ property, from: from, to: to });
        }
      }
      if (!changes.length) {
        continue;
      }
      const row = {
        selector,
        role: roleFor(element),
        tag: element.tagName.toLowerCase(),
        text: textSample(element),
        state: rule.state,
        changes,
        transition: computed.transition || computed.transitionProperty || '',
        provenance: 'observed'
      };
      // Merge duplicate element+state declarations instead of dropping the
      // later rule — the changed-property sets are unioned.
      if (interactionsByKey.has(key)) {
        interactionsByKey.set(key, mergeInteractionRows(interactionsByKey.get(key), row));
      } else {
        interactionsByKey.set(key, row);
        pass.targetsMatched += 1;
      }
    }

    passInteractions = Array.from(interactionsByKey.values());
    interactionCoverage = pass;
    coverageDelta.sheetsRead += pass.sheetsRead;
    coverageDelta.sheetsBlocked += pass.sheetsBlocked;
    coverageDelta.adoptedSheetsRead += pass.adoptedSheetsRead;
  });

  /* ---------- cssVariables pass ----------
   *
   * Design tokens are usually published as custom properties on :root even on
   * WebGL/virtual-scroll sites whose DOM is too thin for the census to see.
   */
  runPass(() => {
    const style = window.getComputedStyle(document.documentElement);
    const out = {};
    let kept = 0;
    const length = style.length || 0;
    for (let i = 0; i < length && kept < MAX_CSS_VARIABLES; i++) {
      const name = (style.item(i) || '').trim();
      if (name.indexOf('--') !== 0) {
        continue;
      }
      out[name] = (style.getPropertyValue(name) || '').trim().slice(0, MAX_CSS_VARIABLE_VALUE_LENGTH);
      kept += 1;
    }
    passCssVariables = out;
  });

  /* ---------- environment coverage pass ----------
   *
   * Shadow roots and iframes are counted even though their content is not
   * traversed, so the panel can say "partially observed" instead of "none".
   */
  runPass(() => {
    for (const frame of Array.from(document.querySelectorAll ? document.querySelectorAll('iframe') : [])) {
      try {
        // Touching contentDocument throws for cross-origin frames.
        void (frame.contentDocument && frame.contentDocument.URL);
        coverageDelta.iframesSameOrigin += 1;
      } catch (e) {
        coverageDelta.iframesCrossOrigin += 1;
      }
    }
    for (const canvas of Array.from(document.querySelectorAll ? document.querySelectorAll('canvas') : [])) {
      coverageDelta.canvasElements += 1;
      if ((canvas.width || 0) * (canvas.height || 0) > WEBGL_CANVAS_AREA_HEURISTIC) {
        coverageDelta.webglCanvases += 1;
      }
    }
  });

  /* ---------- merge this pass into the store ---------- */

  try {
    mergeCounts(store.counts.colors, passCounts.colors);
    mergeCounts(store.counts.typography, passCounts.typography);
    mergeCounts(store.counts.spacing, passCounts.spacing);
    mergeCounts(store.counts.radius, passCounts.radius);
    mergeCounts(store.counts.effects, passCounts.effects);

    store.evidence = mergeRowsByKey(store.evidence, passEvidence, row => row.selector, MAX_ELEMENTS);
    store.layerNodes = mergeRowsByKey(store.layerNodes, passLayerNodes, row => row.selector, MAX_LAYER_NODES);
    store.regions = mergeRowsByKey(store.regions, passRegions, row => row.selector, MAX_REGIONS);
    store.components = mergeRowsByKey(store.components, passComponents, row => row.selector, MAX_COMPONENTS);
    store.interactions = mergeRowsByKey(store.interactions, passInteractions,
      row => row.selector + '::' + row.state, MAX_STATE_TARGETS, mergeInteractionRows);

    for (const name of Object.keys(passCssVariables)) {
      store.cssVariables[name] = passCssVariables[name];
    }

    for (const key of Object.keys(coverageDelta)) {
      store.coverage[key] = (store.coverage[key] || 0) + coverageDelta[key];
    }
    store.coverage.extractionPasses += 1;
  } catch (e) {
    // A corrupted (page-tampered) store must not lose this pass's result:
    // re-initialize and take this pass's data as the baseline.
    store = freshStore();
    try {
      window[STORE_KEY] = store;
    } catch (ignored) {}
    mergeCounts(store.counts.colors, passCounts.colors);
    mergeCounts(store.counts.typography, passCounts.typography);
    mergeCounts(store.counts.spacing, passCounts.spacing);
    mergeCounts(store.counts.radius, passCounts.radius);
    mergeCounts(store.counts.effects, passCounts.effects);
    store.evidence = mergeRowsByKey([], passEvidence, row => row.selector, MAX_ELEMENTS);
    store.layerNodes = mergeRowsByKey([], passLayerNodes, row => row.selector, MAX_LAYER_NODES);
    store.regions = mergeRowsByKey([], passRegions, row => row.selector, MAX_REGIONS);
    store.components = mergeRowsByKey([], passComponents, row => row.selector, MAX_COMPONENTS);
    store.interactions = mergeRowsByKey([], passInteractions,
      row => row.selector + '::' + row.state, MAX_STATE_TARGETS, mergeInteractionRows);
    for (const name of Object.keys(passCssVariables)) {
      store.cssVariables[name] = passCssVariables[name];
    }
    for (const key of Object.keys(coverageDelta)) {
      store.coverage[key] = coverageDelta[key];
    }
    store.coverage.extractionPasses = 1;
    store.coverage.passFailures += 1;
  }

  /* ---------- build the full merged result ---------- */

  const counts = store.counts;
  const cssVariables = Object.keys(store.cssVariables)
    .sort()
    .slice(0, MAX_CSS_VARIABLES)
    .map(name => ({ name, value: store.cssVariables[name] }));

  return {
    schemaVersion: 'aurelian.design-evidence.v1',
    extractedAt: Math.floor(Date.now() / 1000),
    url: document.location.href,
    title: document.title || '',
    viewport,
    document: documentSize,
    evidence: store.evidence,
    layerNodes: store.layerNodes,
    tokens: {
      colors: rankedTokenMap(new Map(Object.entries(counts.colors)), 'observed-color-', 16, (value, count) => ({ value, count, provenance: 'observed' })),
      typography: rankedTokenMap(new Map(Object.entries(counts.typography)), 'observed-type-', 12, (value, count) => {
        const parts = value.split('|');
        return {
          fontFamily: parts[0] || '',
          fontSize: parts[1] || '',
          fontWeight: parts[2] || '',
          lineHeight: parts[3] || '',
          letterSpacing: parts[4] || '',
          count,
          provenance: 'observed'
        };
      }),
      spacing: rankedTokenMap(new Map(Object.entries(counts.spacing)), 'observed-spacing-', 12, (value, count) => ({ value, count, provenance: 'observed' })),
      radius: rankedTokenMap(new Map(Object.entries(counts.radius)), 'observed-radius-', 8, (value, count) => ({ value, count, provenance: 'observed' })),
      effects: rankedTokenMap(new Map(Object.entries(counts.effects)), 'observed-effect-', 8, (value, count) => ({ value, count, provenance: 'observed' }))
    },
    regions: store.regions,
    components: store.components,
    interactions: store.interactions,
    interactionCoverage,
    cssVariables,
    coverage: Object.assign({}, store.coverage)
  };
})();
