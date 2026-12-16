#!/usr/bin/env python3
"""Writes the papers in sources/Browser/Shared/papers.css (the chat's Background).

Each paper is a ground colour under one or more layers of SVG noise
(feTurbulence), tuned by eye; its trace is the same grain at a third of its
strength. The file's header comment is kept as it is. Run from the repository:

    python3 tools/make-sumi-papers.py sources/Browser/Shared/papers.css
"""
import sys
def layer(tile, bf, oct_, seed, rgb, slope, icpt, kind="fractalNoise"):
    r,g,b=rgb
    s=(f"<svg xmlns='http://www.w3.org/2000/svg' width='{tile}' height='{tile}'><filter id='f' x='0' y='0'>"
       f"<feTurbulence type='{kind}' baseFrequency='{bf}' numOctaves='{oct_}' seed='{seed}' stitchTiles='stitch'/>"
       f"<feColorMatrix values='0 0 0 0 {r} 0 0 0 0 {g} 0 0 0 0 {b} 0 0 0 {slope} {icpt}'/></filter>"
       f"<rect width='100%' height='100%' filter='url(#f)'/></svg>")
    enc=s.replace('%','%25').replace('#','%23').replace('<','%3C').replace('>','%3E')
    return f'url("data:image/svg+xml,{enc}")'
papers=[
 ("stipple","/* Chief's first reference (the Canvas, n3ab00e): a pale grey paper, stippled. */",
  "#e2e2e0","#000000","#666666",[
    (260,"1.05",2,3,(0.36,0.36,0.35),3.6,-1.95),
    (260,"0.95",2,9,(1,1,1),3.0,-1.62)]),
 ("felt","/* Chief's second (n8a29e2): a mid-grey felt, its grain light and dark. */",
  "#7b7b7a","#000000","#1f1f1f",[
    (300,"0.75",3,5,(0.82,0.82,0.81),2.2,-1.08),
    (300,"0.7",3,11,(0.32,0.32,0.32),2.2,-1.12)]),
 ("washi","/* Sumi's own: warm paper, clouded where it is thicker, a fibre here and there. */",
  "#f2eee5","#000000","#6b665d",[
    (640,"0.011",3,2,(0.62,0.56,0.45),0.55,-0.22),
    (640,"0.003 0.16",2,7,(0.46,0.41,0.33),3.6,-2.12),
    (280,"1.0",2,4,(0.42,0.38,0.31),2.0,-1.15)]),
 ("inkstone","/* Sumi's own: the stone ink is ground on. Near black, a fine silver grain. */",
  "#151514","#f2f1ee","#999999",[
    (640,"0.01",2,6,(1,1,1),0.35,-0.14),
    (280,"1.1",2,8,(0.82,0.82,0.8),3.4,-2.02)]),
]
src=sys.argv[1]
head=open(src).read().split("/* Chief's first reference")[0].split('[data-paper="stipple"]')[0]
out=[head.rstrip()+"\n"]
for name,note,ground,ink,quiet,layers in papers:
    grains=",\n    ".join(layer(*l) for l in layers)
    # The trace: the same grain at a third of its strength, behind a conversation.
    trace=",\n    ".join(layer(t,bf,o,sd,rgb,round(sl*0.33,3),round(ic*0.33,3)) for (t,bf,o,sd,rgb,sl,ic) in layers)
    out.append(f"\n{note}\n[data-paper=\"{name}\"] {{\n  --paper-ground: {ground};\n  --paper-ink: {ink};\n  --paper-quiet: {quiet};\n  --paper-grain:\n    {grains};\n  --paper-trace:\n    {trace};\n}}\n")
out.append("\n/* A paper, worn: its colour under its grain. */\n.paper[data-paper],\n.wears-paper[data-paper] {\n  background-color: var(--paper-ground);\n  background-image: var(--paper-grain);\n  background-repeat: repeat;\n}\n")
open(src,'w').write("".join(out))
