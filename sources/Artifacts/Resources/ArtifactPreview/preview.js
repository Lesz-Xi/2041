/* Read-only Markdown/math presentation. No native bridge, network or filesystem APIs. */
(function () {
  'use strict';
  var md = window.markdownit({ html:false, linkify:false, typographer:false, maxNesting:32 });
  var escape = md.utils.escapeHtml;
  var mathCount = 0;
  // Suppress real HTML comments as reading metadata, without enabling HTML or
  // rewriting source. Parser rules leave escaped text and fenced/indented/inline code literal.
  function commentEnd(state, from) {
    // A missing closer is shared by every later opener in this parser state.
    // Avoid repeatedly scanning a long, incomplete metadata/comment fragment.
    if (state.artifactCommentNoClose) return -1;
    var close = state.src.indexOf('-->', from);
    if (close < 0) state.artifactCommentNoClose = true;
    return close;
  }
  md.inline.ruler.before('escape', 'artifact_comment', function (state) {
    if (state.src.slice(state.pos, state.pos + 4) !== '<!--') return false;
    var close = commentEnd(state, state.pos + 4);
    if (close < 0 || close + 3 > state.posMax) return false;
    state.pos = close + 3;
    return true;
  });
  md.block.ruler.before('html_block', 'artifact_comment_block', function (state, start, end, silent) {
    if (state.sCount[start] - state.blkIndent >= 4) return false;
    var begin = state.bMarks[start] + state.tShift[start];
    if (state.src.slice(begin, begin + 4) !== '<!--') return false;
    var close = commentEnd(state, begin + 4);
    var limit = end < state.lineMax ? state.bMarks[end] : state.src.length;
    if (close < 0 || close + 3 > limit) return false;
    var last = start;
    while (last < end && state.eMarks[last] < close + 3) ++last;
    // Trailing prose belongs to the inline parser, not to this whole-line rule.
    if (last === end || state.src.slice(close + 3, state.eMarks[last]).trim()) return false;
    if (!silent) state.line = last + 1;
    return true;
  }, { alt:['paragraph','reference','blockquote'] });
  function math(source, display) {
    if (++mathCount > 128 || source.length > 8192) {
      return '<code class="math-error">' + escape(source) + '</code>';
    }
    try {
      var rejected = false;
      var output = window.katex.renderToString(source, {
        displayMode:display, throwOnError:true,
        trust:function () { rejected = true; return false; },
        strict:'error', maxExpand:250, maxSize:20, output:'htmlAndMathml'
      });
      return rejected ? '<code class="math-error" title="Unsupported math; source retained">' + escape(source) + '</code>' : output;
    } catch (_) {
      return '<code class="math-error" title="Unsupported math; source retained">' + escape(source) + '</code>';
    }
  }
  // Tokenize math before Markdown emphasis/escapes; fenced and indented code stay literal.
  md.inline.ruler.before('escape', 'artifact_math', function (state, silent) {
    var start = state.pos;
    if (state.src.charAt(start) !== '$' || /\s/.test(state.src.charAt(start + 1))) return false;
    var delimiter = state.src.substr(start, 2) === '$$' ? '$$' : '$';
    var from = start + delimiter.length;
    var maximum = Math.min(state.posMax, from + 8192);
    var end = state.src.indexOf(delimiter, from);
    while (end >= from && end <= maximum) {
      var slashes = 0;
      for (var p = end - 1; p >= from && state.src.charAt(p) === '\\'; --p) ++slashes;
      if (slashes % 2 === 0 && end > from && !/\s/.test(state.src.charAt(end - 1))) break;
      end = state.src.indexOf(delimiter, end + delimiter.length);
    }
    if (end < from || end > maximum) return false;
    if (!silent) {
      var token = state.push('artifact_math', '', 0);
      token.content = state.src.slice(from, end);
      token.meta = { display:delimiter.length === 2 };
    }
    state.pos = end + delimiter.length;
    return true;
  });
  md.block.ruler.before('fence', 'artifact_math_block', function (state, start, end, silent) {
    if (state.sCount[start] - state.blkIndent >= 4) return false;
    var first = state.src.slice(state.bMarks[start] + state.tShift[start], state.eMarks[start]).trim();
    if (first !== '$$') return false;
    var close = start + 1;
    while (close < Math.min(end, start + 130)) {
      var line = state.src.slice(state.bMarks[close] + state.tShift[close], state.eMarks[close]).trim();
      if (line === '$$') break;
      ++close;
    }
    if (close >= Math.min(end, start + 130)) return false;
    var content = state.src.slice(state.bMarks[start + 1], state.bMarks[close]);
    if (content.length > 8192) return false;
    if (!silent) {
      var token = state.push('artifact_math_block', '', 0);
      token.block = true; token.content = content; token.map = [start, close + 1];
    }
    state.line = close + 1;
    return true;
  });
  md.renderer.rules.artifact_math = function (tokens, index) { return math(tokens[index].content, tokens[index].meta.display); };
  md.renderer.rules.artifact_math_block = function (tokens, index) { return '<div class="math-block">' + math(tokens[index].content, true) + '</div>'; };
  md.renderer.rules.image = function (tokens, index) {
    return '<span class="omitted">[Image omitted: ' + escape(tokens[index].content || 'image') + ']</span>';
  };
  // Links remain readable text, not a navigation or external-app capability.
  md.renderer.rules.link_open = function () { return '<span class="link">'; };
  md.renderer.rules.link_close = function () { return '</span>'; };
  function theme(palette) {
    if (!palette) return;
    ['background','foreground','secondary'].forEach(function (name) {
      if (/^#[0-9a-f]{6}$/i.test(palette[name] || '')) document.documentElement.style.setProperty('--' + name, palette[name]);
    });
    if (typeof palette.scale === 'number' && isFinite(palette.scale)) document.documentElement.style.fontSize = (13 * Math.max(.75, Math.min(2, palette.scale))) + 'px';
  }
  function count(tokens) {
    return tokens.reduce(function (total, token) { return total + 1 + (token.children ? count(token.children) : 0); }, 0);
  }
  function render(request) {
    var root = document.getElementById('document');
    root.textContent = '';
    theme(request.palette);
    if (typeof request.source !== 'string' || request.source.length > 524288) {
      root.textContent = 'Readable preview is limited to 512 KB. Use Source to inspect this file.';
      return 'unavailable';
    }
    mathCount = 0;
    if (request.format === 'tex') {
      if (/\\documentclass|\\begin\s*\{document\}/.test(request.source)) {
        root.textContent = 'This is a full LaTeX document. Compiled preview is not available; use Source or import a compiled PDF. No TeX engine was executed.';
        return 'unavailable';
      }
      root.innerHTML = '<div class="math-block">' + math(request.source, true) + '</div><p class="notice">TeX math preview only — not a document compiler.</p>';
      return 'ready';
    }
    try {
      var tokens = md.parse(request.source, {});
      if (count(tokens) > 20000) throw new Error('Document too complex');
      root.innerHTML = md.renderer.render(tokens, md.options, {});
      return 'ready';
    } catch (_) {
      root.textContent = 'Readable preview could not be generated safely. Use Source; the stored document is unchanged.';
      return 'unavailable';
    }
  }
  window.ArtifactsPreview = Object.freeze({ render:render, theme:theme });
}());
