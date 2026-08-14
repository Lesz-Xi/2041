(() => {
  const MAX_ELEMENTS = 180;
  const MAX_REGIONS = 64;
  const MAX_COMPONENTS = 96;
  const MAX_LAYER_NODES = 160;
  const MAX_STATE_RULES = 400;
  const MAX_STATE_TARGETS = 48;
  const MIN_AREA = 20 * 20;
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

  function normalizedColor(value) {
    if (!value || value === 'transparent' || value === 'rgba(0, 0, 0, 0)') {
      return '';
    }
    return value;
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
      const className = typeof node.className === 'string' ? node.className : '';
      if (OVERLAY_ID_RE.test(id) || OVERLAY_TOKEN_RE.test(id + ' ' + className)) {
        return true;
      }
      node = node.parentElement;
    }
    return false;
  }

  const elements = Array.from(document.body ? document.body.querySelectorAll('*') : [])
    .filter((element) => !isOverlayChrome(element));
  const evidence = [];
  const colors = new Map();
  const typography = new Map();
  const spacing = new Map();
  const radius = new Map();
  const effects = new Map();

  for (const element of elements) {
    const rect = element.getBoundingClientRect();
    const width = Math.round(rect.width);
    const height = Math.round(rect.height);
    if (!width || !height || width * height < MIN_AREA) {
      continue;
    }
    if (rect.bottom < 0 || rect.right < 0 || rect.left > documentSize.width) {
      continue;
    }

    const style = window.getComputedStyle(element);
    const color = normalizedColor(style.color);
    const backgroundColor = normalizedColor(style.backgroundColor);
    const borderRadius = style.borderRadius || '';
    const boxShadow = style.boxShadow && style.boxShadow !== 'none' ? style.boxShadow : '';
    const fontKey = `${style.fontFamily}|${style.fontSize}|${style.fontWeight}|${style.lineHeight}|${style.letterSpacing}`;
    const spacingKey = `${style.marginTop}|${style.marginRight}|${style.marginBottom}|${style.marginLeft}|${style.paddingTop}|${style.paddingRight}|${style.paddingBottom}|${style.paddingLeft}`;

    if (color) {
      colors.set(color, (colors.get(color) || 0) + 1);
    }
    if (backgroundColor) {
      colors.set(backgroundColor, (colors.get(backgroundColor) || 0) + 1);
    }
    if (fontKey) {
      typography.set(fontKey, (typography.get(fontKey) || 0) + 1);
    }
    if (spacingKey) {
      spacing.set(spacingKey, (spacing.get(spacingKey) || 0) + 1);
    }
    if (borderRadius && borderRadius !== '0px') {
      radius.set(borderRadius, (radius.get(borderRadius) || 0) + 1);
    }
    if (boxShadow) {
      effects.set(boxShadow, (effects.get(boxShadow) || 0) + 1);
    }

    evidence.push({
      kind: 'observed-layout-style',
      selector: cssPath(element),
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

    if (evidence.length >= MAX_ELEMENTS) {
      break;
    }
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

  function layerNodeFor(element, index) {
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
    const componentCandidate = repeatCandidate || ['action', 'media', 'heading'].includes(role) || /card|item|product|button|nav/i.test(element.className || '');
    const contentCandidate = !!text && ['heading', 'action', 'element'].includes(role);
    return {
      id: `layer-node-${index + 1}`,
      selector: cssPath(element),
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

  const layerNodes = uniqueBySelector(elements
    .map((element, index) => layerNodeFor(element, index))
    .filter(Boolean))
    .sort((a, b) => {
      const priorityDelta = layerNodePriority(a) - layerNodePriority(b);
      if (priorityDelta !== 0) return priorityDelta;
      const areaA = a.rect.width * a.rect.height;
      const areaB = b.rect.width * b.rect.height;
      return a.depth === b.depth ? areaB - areaA : a.depth - b.depth;
    })
    .slice(0, MAX_LAYER_NODES);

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

  const regions = uniqueBySelector(Array.from(document.body ? document.body.querySelectorAll(semanticRegionSelectors) : [])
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
    ...evidence.filter(item => ['action', 'media', 'heading'].includes(item.role)),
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

  const components = componentCandidates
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

  /**
   * Interaction states.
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
   */
  const INTERACTION_STATES = ['hover', 'focus-visible', 'focus', 'active'];
  // Properties whose change is a design decision; everything else is noise.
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

  function collectInteractionStates() {
    const coverage = { sheetsRead: 0, sheetsBlocked: 0, rulesFound: 0, targetsMatched: 0 };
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
        const state = INTERACTION_STATES.find(s => selectorText.indexOf(':' + s) !== -1);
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
        coverage.rulesFound += 1;
      }
    }

    for (const sheet of Array.from(document.styleSheets || [])) {
      try {
        walkRules(sheet.cssRules);
        coverage.sheetsRead += 1;
      } catch (e) {
        // Cross-origin stylesheet — unreadable by design, not a failure.
        coverage.sheetsBlocked += 1;
      }
    }

    // Strip the state pseudo so the rule can be matched back to real elements.
    function restingSelector(selectorText, state) {
      return selectorText
        .split(',')
        .map(part => part.replace(new RegExp(':' + state + '\\b', 'g'), '').trim())
        .filter(part => part.length > 0 && part.indexOf('::') === -1)
        .join(', ');
    }

    const interactions = [];
    const seen = new Set();
    for (const rule of stateRules) {
      if (interactions.length >= MAX_STATE_TARGETS) {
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
        continue; // selector not valid on its own (`:is()` fragments, vendor syntax)
      }
      // The largest painted match is the most representative instance of this rule.
      const element = matches
        .filter(el => {
          const r = el.getBoundingClientRect();
          return r.width > 0 && r.height > 0;
        })
        .sort((a, b) => {
          const ra = a.getBoundingClientRect();
          const rb = b.getBoundingClientRect();
          return rb.width * rb.height - ra.width * ra.height;
        })[0];
      if (!element) {
        continue;
      }
      const selector = cssPath(element);
      const key = selector + '::' + rule.state;
      if (seen.has(key)) {
        continue;
      }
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
      seen.add(key);
      coverage.targetsMatched += 1;
      interactions.push({
        selector,
        role: roleFor(element),
        tag: element.tagName.toLowerCase(),
        text: textSample(element),
        state: rule.state,
        changes,
        transition: computed.transition || computed.transitionProperty || '',
        provenance: 'observed'
      });
    }

    return { states: interactions, coverage };
  }

  const interaction = collectInteractionStates();

  return {
    schemaVersion: 'aurelian.design-evidence.v1',
    extractedAt: Math.floor(Date.now() / 1000),
    url: document.location.href,
    title: document.title || '',
    viewport,
    document: documentSize,
    evidence,
    layerNodes,
    tokens: {
      colors: rankedTokenMap(colors, 'observed-color-', 16, (value, count) => ({ value, count, provenance: 'observed' })),
      typography: rankedTokenMap(typography, 'observed-type-', 12, (value, count) => {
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
      spacing: rankedTokenMap(spacing, 'observed-spacing-', 12, (value, count) => ({ value, count, provenance: 'observed' })),
      radius: rankedTokenMap(radius, 'observed-radius-', 8, (value, count) => ({ value, count, provenance: 'observed' })),
      effects: rankedTokenMap(effects, 'observed-effect-', 8, (value, count) => ({ value, count, provenance: 'observed' }))
    },
    regions,
    components,
    interactions: interaction.states,
    interactionCoverage: interaction.coverage
  };
})();
