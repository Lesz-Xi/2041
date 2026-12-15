"use strict";
/**
 * The bloom, Sumi's mark (canvas "Sumi", page 2, nf0e2e7), as SVG: a core of
 * ink and four rings of dots that shrink outward (docs/plans/2026-12-15-
 * chat-mode.md, §2.8). One drawing at every size; at 16 px and below only the
 * core and the first two rings are kept, or the dots turn to grey dust.
 *
 * It moves only through CSS classes (chat.css): `heard` once when a request
 * is sent, `working` every 2.4 s while an agent works. Under reduced motion
 * it never moves.
 *
 * Loaded as a classic script; exposes SumiBloom.
 */
const SumiBloom = (() => {
    /** The canvas geometry: ring centres on a 7-unit pitch, dots shrinking. */
    const CORE = 15.5;
    const RINGS = [
        { rho: 20, r: 3.4 },
        { rho: 27, r: 2.6 },
        { rho: 33.5, r: 1.75 },
        { rho: 39.5, r: 0.95 },
    ];
    const PITCH = 7;
    const f = (n) => String(Math.round(n * 100) / 100);
    /** The mark at `size` pixels; `label` makes it an image with a name. */
    function svg(size, label = "") {
        const rings = size <= 16 ? 2 : RINGS.length;
        const kept = RINGS.slice(0, rings);
        const last = kept[kept.length - 1];
        const extent = last.rho + last.r + 0.5;
        const viewBox = `${f(50 - extent)} ${f(50 - extent)} ${f(extent * 2)} ${f(extent * 2)}`;
        const role = label ? `role="img" aria-label="${label.replace(/"/g, "&quot;")}"` : `aria-hidden="true"`;
        let out = `<svg class="bloom" viewBox="${viewBox}" width="${size}" height="${size}" ${role}>`;
        out += `<circle class="bloom-core" cx="50" cy="50" r="${CORE}"/>`;
        kept.forEach((ring, i) => {
            const n = Math.round((2 * Math.PI * ring.rho) / PITCH);
            const offset = i % 2 ? Math.PI / n : 0;
            out += `<g class="bloom-ring bloom-ring-${i}">`;
            for (let k = 0; k < n; k++) {
                const a = -Math.PI / 2 + offset + (2 * Math.PI * k) / n;
                out += `<circle cx="${f(50 + ring.rho * Math.cos(a))}" cy="${f(50 + ring.rho * Math.sin(a))}" r="${ring.r}"/>`;
            }
            out += "</g>";
        });
        return `${out}</svg>`;
    }
    return { svg };
})();
