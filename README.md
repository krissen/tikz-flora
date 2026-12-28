# tikz-flora

Watercolour flora grown in the margins of LuaLaTeX documents. Every page
grows its own plant around the text it holds: stems, leaves, blooms, sprays,
gilt, and if you like, bees, butterflies, birds and snails. Everything is
computed in Lua and drawn through PGF, with no images.

Site, live mixer and full guide: **https://krissen.github.io/tikz-flora/** (the upstream project's site is https://flora.alpacasoft.dev/).

## Origins

This project would not exist without two others:

- The r/LaTeX thread
  [How do you make these flowers in LaTeX?](https://old.reddit.com/r/LaTeX/comments/1xixznw/how_do_you_make_these_flowers_in_latex/),
  whose photographed page is the reference this renderer is measured
  against.
- Kevin Raymond's [florilegium](https://github.com/kevinraymond/florilegium)
  (MIT), whose grown margins, watch-it-grow animation and visitors this
  package follows.

The ink colours are Pilot iroshizuku ramps measured by
[madoromi](https://madoromi.moonwit.ch/#palettes/colours). The growth follows
Wong, Zongker and Salesin,
[Computer-Generated Floral Ornament](https://grail.cs.washington.edu/projects/ornament/ornament.pdf)
(SIGGRAPH 1998).

## Setup

You need a TeX distribution with **LuaLaTeX** (TeX Live 2023 or later,
MiKTeX, or TinyTeX). Check with `lualatex --version`. The example also uses
`lipsum` (`tlmgr install lipsum` on TinyTeX).

1. Download `tikzflora.zip` from the site, or build it with `just dist`.
2. Unzip it into a folder of its own; its files sit at the zip's root. It
   holds `tikzflora.sty`, `tikzflora-boot.lua`, the generator
   in `lua/flora/`, and `example.tex`.
3. Put your document next to `tikzflora.sty` (or copy the `.sty`, the boot
   file and `lua/` next to your document).
4. Compile with LuaLaTeX: `latexmk example` (the included `latexmkrc`
   selects LuaLaTeX), or `lualatex example` twice.

To install it for every document instead, copy the three items into
`TEXMFHOME/tex/lualatex/tikzflora/` (`kpsewhich -var-value TEXMFHOME` prints
the path).

**Overleaf:** New Project, Upload Project, choose `tikzflora.zip`. The
`latexmkrc` in the zip sets the compiler to LuaLaTeX; otherwise choose it
under Menu, Compiler. The zip holds two documents; if Overleaf opens
`titles.tex`, set Menu, Main document to `example.tex`. To add flora to an
existing project, upload `tikzflora.sty`, `tikzflora-boot.lua` and the
`lua` folder to the project's top level, beside its main document.

A minimal document:

```latex
\documentclass{article}
\usepackage[left=5.5cm,right=2cm]{geometry} % room for the flora
\usepackage{tikzflora}
\florasetup{seed=7}
\begin{document}
Text.
\end{document}
```

## Settings

`\florasetup{...}` sets keys for the rest of the document, from the page it
is on. `\florathispage{...}` sets them for one page only. Mistakes stop the
compile with a message naming the key.

| Key | Values | Effect |
|---|---|---|
| `layout` | `left`, `right`, `centered`, `split`, `title`, `surround`, `perimeter`, `flank`, `wreath`, `bouquet`, `scrollwork` | Where the flora grows (below) |
| `header` | `body`, `margin` | For packages that supply a measured title (see Using flora from another package) |
| `tune` | `{section={key=value, ...}, ...}` | Overrides values in `lua/flora/tune.lua` for following pages |
| `seed` | a number, or `random` | Which garden; each page varies it |
| `mix` | `{kind=weight, ...}` | How much of each kind: 1 usual, 0 none, 2 about double |
| `density` | 0 to 10 | Fuller (above 1) or airier (below 1) |
| `visitors` | 0 to 10 | The weight of every visitor at once |
| `palette` | `{part=ink, ...}` | What paints the `hero`, `blooms`, `leaves`, `leaflets`, `stems`, `sprays`, `ghost`, `cartouche` |
| `colourway` | `spring`, `summer`, `autumn` (or `fall`), `winter`, `ember`, `plum`, `rose`, `original` | A whole palette at once; a `palette` after it changes single parts |
| `spin` | a whole number | Picks other inks for parts set to `random`; the shapes stay |
| `ornaments` | `{kind=weight, ...}` | How often each ornament kind is picked for its place; 0 never |
| `gilt` | `raster`, `vector` | Ornament gold computed per pixel as images (the default), or built of flat-coloured strips |
| `giltdpi` | 50 to 1200 | Resolution of raster gilt; 600 by default, lower compiles faster |
| `giltenv` | `studio`, `mirror` | The look of raster gilt: a studio window over dark ground (default), or the vector relief's sky and horizon |
| `giltlook` | `{key=value, ...}` | Changes keys of that look, e.g. `giltlook={horizon=0.1, grain=0}`: light, horizon, sky, ground, highlight, grain, sparkle, shadow and more (`lua/flora/gilt_look.lua` lists every key and its range) |
| `backdrop` | `light` (default), `dark`, or a dark `#rrggbb` | What the flora is painted over. On `dark` every ink is painted light, as if lit, and gold stays gold; set the page to match, e.g. `\pagecolor[HTML]{0A1014}` |
| `pattern` | a pattern or group name, `{name=weight, ...}`, or `none` | Fills the page with a geometric pattern instead of flora (see Patterns) |
| `edge` | `dissolve` (default), `cell`, `fade`, `border`, `guilloche`; in a perimeter band also `rows` | How a pattern meets the text; for flora in a perimeter band, `border` cuts it along a rule and any other value softly |
| `perimeterwidth` | 4 to 40 (mm) | The width of the perimeter band (`layout=perimeter`), of flora or of a pattern, 12 by default |
| `perimeterdensity` | `dense` (default), `open`, `sparse` | How densely the vine in the perimeter band grows: fewer, larger leaves and blooms at `open` and `sparse`, and a quicker page |
| `perimeterflora` | `vine` (default), `pinwheel`, `corners` | The form of flora in the perimeter band: one vine round the page, two plants turning round it, or a plant in each corner with a sparser vine between |
| `hero` | `rosette`, `phyllotaxis`, `rose`, `guilloche`, `turned_circles`, `circle_disc`, `cosmatesque`, `none` (default) | One large radial motif at a top corner of a pattern page |
| `outer` | `bleed` (default), `margin` | How a pattern meets the paper's edge |
| `joint` | `auto` (default), `gap`, `flush`, `frame` | How cosmatesque's hexagons meet their neighbours: a paper grout, edge to edge, or a shared dark frame line |
| `cellcolour` | `auto` (default), `varied`, `single` | How cosmatesque's smallest hexagons (depth 1, one leaf colour each) are coloured: neighbours dealt round the three colours, or all in the one colour |
| `scale` | 0.25 to 4 | The size of a pattern's cells, as a factor of their size for the field |
| `cache` | `true` (default), `false` | Keeps each page's flora in a folder `<jobname>-flora/` beside the PDF so a later compile reuses it (see Long documents) |

Mix kinds: `bloom`, `soft`, `lily`, `ghost`, `umbel`, `cyme`
(forget-me-nots), `gyps` (baby's breath), `leaves`, `leaflets`, `sprays`,
`curls`, `density`, `bee`, `butterfly`, `bird`, `snail`. Visitors are off
unless you give them weight. The mix also weighs the shapes drawn:
`feather`, `acanthus` and `lance` for large leaves (small leaves are
always lance leaves), and `fan` and `round` for small blooms, so
`mix={acanthus=3, feather=0}` grows broad lobed leaves. The guide's
"Every option" lists every key and value, read from the package.

Palette values are `look` (the default gradients), an ink group (`blue`,
`blue-grey`, `teal`, `green`, `violet`, `warm`, `earth`, `gold`) or one ink
by name, such as `kon-peki` (all of them are in `lua/flora/inks.lua`).
`random` paints that part in one ink picked per page. The pick has its own
random stream, so changing `spin` changes only the colours: every stem,
leaf and bloom stays where it was.

`sprays` paints the forget-me-nots, baby's breath and umbels, `ghost` the
pale ghost bloom, and `cartouche` the sky in the star cartouche. A non-blue
ink also repaints the rims, grain and contours of the part it paints, so a
page with every part set keeps only a few navy pen lines.

Ornaments fill places on the page: the `cartouche` panel, the `header`
mark on the running-head rule, the `pendant` in the foot's corner, the
larger `gilt` in the foliage's gaps, and on title pages a `crest` where the
crown meets, a `flourish` under the title, a `tailpiece` under the last
line and a piece in each foot `corner`. The `flank` layout's foot piece is
a `crest`, and the `scrollwork` frame takes a `crest` at its head and a
`tailpiece` at its foot. Each place picks one kind by
weight, so `ornaments={moon=3, night=0}` favours the crescent moon
cartouche and drops the night sky; setting every kind of a place to 0
leaves it empty. `just gallery` (or `\floragallery` in a `tikzpicture`)
draws every kind with the name to weigh it by. The kinds:

- cartouche: `night`, `sun`, `moon`, `constellation`, `planet`,
  `armillary`, `scrolled`, `strapwork`
- header: `compass`, `rosette`, `sunburst`, `quatrefoil`
- pendant: `knot`, `medallion`, `zodiac_pendant`
- crest: `sun_crest`, `compass_rose`, `armillary_crest`, `zodiac`, `wreath`
- flourish: `swash`, `fleuron_rule`, `headpiece`
- tailpiece: `cul_de_lampe`, `hedera`, `garland`
- corner: `bracket`, `fan`, `corner_leaf`
- gilt: `gilt_cross`, `gilt_rosette`, `gilt_dotted`, `gilt_lozenge`,
  `gilt_star`, `gilt_crescent`, `gilt_trefoil`

A new kind is a Lua file that calls `register` in
`lua/flora/ornaments.lua` (which explains the fields) and is listed in its
`MODULES`; the gallery and the tests pick it up, and `tests/test_ornaments.lua`
holds it to its box.

```latex
\florasetup{layout=split, visitors=0.5, mix={lily=2, umbel=0},
  palette={hero=murasaki-shikibu, blooms=warm, leaves=teal}}
```

### Layouts

- `left`: the left margin (the default).
- `right`: the right margin.
- `centered`: both side margins, with two different plants.
- `split`: the outer margin of a two-sided document. It is on the right of
  odd pages and the left of even ones.
- `title`: a crown over a title. Wrap the title in
  `\begin{floratitle} ... \end{floratitle}`; without it the first block
  of lines is crowned.
- `surround`: a wreath round the text block, for title pages and contents.
- `perimeter`: a band round the paper's edge, the same width on all four
  sides: of flora, one vine round the page (see Flora in the perimeter band
  below), or of a pattern (see The perimeter band under Patterns).

#### Flora in the perimeter band

`layout=perimeter` without a pattern lays flora as a band round the paper's edge: one vine round all four sides (`perimeterflora=vine`, the default), on the band's centre line with its corners rounded. It is two plants rooted in the foot-left corner, their roots crossing there, each growing round one half of the page to meet the other in the top-right corner, so the foot and the top run unbroken. The band is the pattern band's: `perimeterwidth` mm wide (12 by default), narrowed alike on all four sides to what the narrowest margin holds, clear of the whole text block, its frame title included, and of every `\florareserve` rectangle, and running to the paper's top past the top inset and the header clip; a page of it has no running-head mark. The plant is drawn in proportion to the band, finer in a narrow one and larger in a wide one, within limits. The flora is cut softly along the band's inner edge, or under `edge=border` along a rule there; other `edge` values cut it softly. A band narrower than 6 mm has no flora, and the log says so once per page. `perimeterflora` chooses the form: `vine` (the default); `pinwheel`, two plants turning round the page as `surround`'s do, one up the left side and along the foot, the other down the right side and along the top, each drawn at 0.6 of the vine's scale (`Band.FORM_SCALE`), since a plant grown in a frame with a foot and a column thins its leaves, so that it reads as a plant at the widths the vine does; or `corners`, a full plant in each corner with its arms along the two sides, turned a quarter at each corner, and a sparser vine with a small bloom along the middle of each side, reaching into the arms either side. Every form keeps to the same band, takes the same densities and edges and leaves the same narrow bands bare. The arms of `corners` are a third of a side long and at least 1.25 bands, so in a wide band they grow with it; where two arms cannot fit on the paper's shorter side (a band wider than 0.4 of it: 36 mm on 16:9, 38 mm on 4:3), `corners` is laid as the vine and the log says so.

`perimeterdensity` sets how densely the vine grows: `dense` (the default) with many small leaves and blooms, `open` with fewer and larger ones, `sparse` with the fewest and largest; the main stem is as fine at every density. A band too narrow for a density reads as a scatter rather than a plant, so `open` needs 7 mm and `sparse` 9 mm; in a narrower band the vine is laid at the sparsest density the band holds, and the log says so. The vine paints more leaves and blooms than `surround` and takes longer to paint. Measured CPU seconds for one page (on a loaded machine, so take them as a guide): on 16:9 at 12 and 18 mm, 4.5 to 4.8 at `dense`, 3.9 to 4.4 at `open` and 2.2 to 2.3 at `sparse`; at 6 mm every density is laid `dense`, about 3.5; on A4 at 12 mm, 9.0, 6.2 and 5.1. `surround` takes 2 to 3 on 16:9 pages with narrow margins, and 4 to 7 on A4. The page cache (`cache=true`) keeps a grown page, so a later compile that leaves the page as it was takes it from the cache in a fraction of a second. Before this, flora under `layout=perimeter` was laid out as `surround`.

The forms take different times. CPU seconds for one page at 12 mm (the mean of three runs each, on a machine whose load average stood between 14 and 82, so take them as a guide and the ratios before the seconds):

| paper | form | `dense` | `open` | `sparse` |
|---|---|---|---|---|
| 16:9 | `vine` | 5.2 | 3.9 | 2.5 |
| 16:9 | `pinwheel` | 8.7 | 6.6 | 5.4 |
| 16:9 | `corners` | 5.9 | 4.5 | 3.3 |
| 4:3 | `vine` | 5.1 | 3.7 | 2.1 |
| 4:3 | `pinwheel` | 7.2 | 6.1 | 4.4 |
| 4:3 | `corners` | 4.7 | 3.5 | 2.6 |
| A4 | `vine` | 8.3 | 6.0 | 4.2 |
| A4 | `pinwheel` | 14.2 | 10.3 | 7.9 |
| A4 | `corners` | 8.2 | 5.8 | 4.1 |

`pinwheel` takes about 1.7 times the vine's time, since its plants are drawn finer. The time grows slowly with the band's width: on A4 at `dense`, 6, 12, 18 and 40 mm take 6.8, 10.3, 9.6 and 12.6 s for `vine`, 15.5, 15.2, 14.0 and 18.0 s for `pinwheel` and 6.1, 7.8, 8.5 and 12.9 s for `corners`. `just frame-flora formtime` and `formtimewidth` measure them.

Four more layouts are for title pages, after engraved and hand-coloured
flower books of the nineteenth century. Each frames the lines in
`floratitle` (or the first block of lines without it):

- `flank`: a plant up each side of the page's contents, their roots
  meeting at the foot round a crest.
- `wreath`: an open oval garland round the title, tied at its foot.
- `bouquet`: one upright bouquet tied with a bow, behind the title, with
  each title line on a ribbon.
- `scrollwork`: an oval gilt scroll frame round the title, with a crest at
  its head, scrolls at its foot and the flora twined over it.

The oval of `wreath` and `scrollwork` spans the page's width and keeps to
the room between the title and the nearest lines above and below it.
Where the oval has no room, it becomes a ring with rounded corners. The ring is full over and under the title and narrow beside it, so it stays on the paper and off the text.

You will see the ring on most slides. On A4, you will see it when the title is nearly as wide as the text, or sits high or low on the page. It works from margins of 8 mm, and wider margins give fuller sides.

#### How the plants fit the margins

In `left`, `right`, `split`, `centered`, `surround`, `flank` and `title` the plants are drawn to fit the page's margins. If a margin is too narrow for a plant at full size, the whole plant is drawn smaller: stems, leaves and blooms alike. That keeps it clear of the text.

A plant has its full size when these margins are at least this wide:

| Layout | Margins |
|---|---|
| `left`, `right`, `split`, `centered` | 25 mm at the side where the plant climbs, and 15 mm at the foot |
| `surround` | 25 mm all round |
| `flank` | 25 mm on each side of the lines on the page |
| `title` | 25 mm above the title and on each side of it |

Just above these limits, the stems stay as far from the edge of the paper as they do in a narrower margin. As the margin grows, they move gradually to their usual place. They reach it at a margin of 35 mm where the table says 25 mm, and at 21 mm where it says 15 mm.

The plants shrink with the margin down to 8 mm at the side, or above the title in `title`. At the foot the limit is 6 mm. In `title`, which does not use the foot, that limit applies beside the title.

In even narrower margins the flora is still drawn, but it may touch the text. The log then says so, once per document for the side and once for the foot. The foot is an exception when the text block goes all the way down to the edge of the paper, as in many presentation themes. The log says nothing about it then.

`wreath`, `bouquet` and `scrollwork` are drawn round the title and do not follow this rule. How `wreath` and `scrollwork` fit the page is described with the layouts above.

On a slide with a frame title, the top of `surround` starts where the title ends. It runs above the text block if there is at least 4 mm of space there, and otherwise level with the title. If the title fills the whole width, there is no room for a top. It is then left out, and the log says so.

A wide margin gives the flora more room to grow. About 5 cm at the side is a good start, and `geometry` sets it.

### Patterns

`pattern` fills the page with a geometric pattern instead of flora. The
layout says where it goes, as it does for flora: `left`, `right`,
`centered` and `split` take the margins beside the text, the other
layouts the whole page round the measured lines. Each pattern has its
own name, and groups by region or period, craft and construction weigh several
at once, so `pattern={japanese=1}` picks among the Japanese patterns and
`pattern={japanese=1, asanoha=0}` leaves one out. One pattern is picked
per page. The emblem patterns (`hexagram_lattice`, `khatam`,
`greek_crosses`), whose cell is a recognisable symbol, are opt-in: no
ordinary group picks them, only their own name or the group `symbol`
(`pattern={symbol=1}`), and `pattern={square=1}` never lands on one.
Each `pattern` setting replaces the one before it, and
`pattern=none` grows flora again, for instance on one page with
`\florathispage{pattern=none}`.

- `stars_8_4`: eight- and four-pointed stars, by Hankin's
  polygons-in-contact method on the 4.8.8 tiling. Groups: `girih`,
  `hankin`, `star`, `lattice`.
- `stars_4_6_12`: twelve-, six- and four-pointed stars, by Hankin's
  method at a fixed 44° contact angle on the 4.6.12 tiling (dodecagons,
  hexagons and squares edge to edge). Groups: `girih`, `hankin`,
  `star`, `lattice`.
- `asanoha`: the hemp-leaf pattern of kumiko lattice, triangles split
  at their centres. Groups: `japanese`, `kumiko`, `lattice`,
  `triangular`.
- `kikko`: tortoiseshell, a honeycomb of hexagons with a hexagon inside
  each. Groups: `japanese`, `hexagonal`, `lattice`.
- `shippo`: seven treasures, circles on a square grid overlapping their
  neighbours by a quarter. Groups: `japanese`, `circles`, `lattice`.
- `seigaiha`: blue sea waves, overlapping fans of concentric rings.
  Groups: `japanese`, `circles`, `wave`.
- `sikku_kolam`: the Tamil threshold drawing of lines looped round a grid
  of dots, drawn as mirror curves. Groups: `kolam`, `tamil`, `south_indian`,
  `dot_grid`.
- `celtic_knot`: Celtic interlace, mirror curves with every crossing woven over and under in turn, laid as one closed panel filling the field: a plain plait whose strands turn back in loops at the text and everything else the field keeps clear of, and just inside the paper's edges (`ends=bleed` lets it run off them instead). The halo cutting each under strand is the page's own colour (the ground itself on a dark backdrop), so it is not meant for a page with a picture or a tint behind it. `celtic_panels` is kept as another name for it. Groups: `celtic`, `insular`, `interlace`, `knot`, `panel`.
- `hexagram_lattice`: hexagrams on a triangular lattice, tips touching, each star whole in one colour with a thin outline, the rhombs between them in the second field. Opt-in. Groups: `symbol`, `hexagram`, `triangular`, `star`.
- `khatam`: eight-pointed stars, each of two equal squares, meeting tip to tip on a square lattice, with crosses in the spaces between them (the Star and Cross pattern; the sources are in `lua/flora/pat_khatam.lua`): the stars in the first field, the crosses in the second, thin outlines. Opt-in. Groups: `symbol`, `khatam`, `star`, `square`.
- `greek_crosses`: Greek crosses that tile the plane by themselves, in
  four colours. Opt-in. Groups: `symbol`, `cross`, `square`, `tiling`.
- `overlapping_circles`: circles on a triangular grid, each through its
  six neighbours' centres, the lattice a Flower of Life is cut from.
  Groups: `circle_lattice`, `circles`, `triangular`, `lattice`.
- `truchet`: Truchet tiles of quarter circles, turned at random into
  winding bands. Its bands turn back paired along the field's edge under
  `ends=closed` (its own value, the default under `auto`), fall away
  whole bands at a time under `ends=whole`, and end tile by tile under
  `ends=cut`. Groups: `truchet`, `tiles`, `square`.
- `penrose_rhombs`: Penrose's thick and thin rhombs (P3), a tiling that
  never repeats. Groups: `aperiodic`, `rhombs`.
- `rosette_lattice`: rosettes on a quincunx, small eight-petalled ones at
  the points of a square grid and larger twelve-petalled ones in its
  squares, joined by a strap grid. Groups: `rosette`, `quincunx`,
  `lattice`, `square`.
- `cosmatesque`: cosmatesque hexagons in a honeycomb, without the
  hero's ring: Sierpinski triangles in a hexagon (the recursion depth
  follows the hexagon's size, at most 2, so the smallest triangles stay
  readable) on a dark ground, the smallest holes the paper. The
  `joint` key sets how neighbours meet (a paper grout by default), and
  the `cellcolour` key how the smallest hexagons are coloured
  (neighbouring hexagons dealt round the three colours by default).
  Groups: `cosmati`, `italian`, `triangular`.

`density` sets how close to the text the field comes and how sharply it
thins there; `edge` how it meets the text: `dissolve` (cells fall away,
more of them the nearer the text), `cell` (whole cells to a hard edge),
`fade` (cells pale into the paper), `border` (a ruled frame round the
text) or `guilloche` (a guilloche band round it: two strands crossing over
and under, a dot in each eye, between fine rules); `outer` whether it runs off the paper (`bleed`) or stops in whole
cells, and a whole hero, inside it (`margin`); `scale` the cell size. A pattern's cells are sized to their field, so that it looks the same against its margin on a slide, an A4 page or an A5 one: the size is the pattern's own on a 53 mm wide margin, and smaller in a narrower one, in proportion, measured on the strip the pattern stands in (the margin beside the text, the narrower of the two under `centered`, and the widest strip round the text for layouts that take the whole page, such as `surround`); a wider margin keeps the pattern's own size. The cells never shrink below half their own size, nor so far that a strap loses its light core (`stars_8_4`, `truchet` and `celtic_knot` stop sooner), and the bands and fine lines thin with them, never below 0.25 pt. `scale` is a factor on that size. A pattern grows as flora does (see `docs/progression.md`): each cell from the page's outer edge inwards, its construction lines first and then its colour.

#### Touches on a pattern field

Four keys lay small touches on a pattern's field, all off unless set. `glint` says where gold lies in the field, in place of the gold the pattern has of its own (an accent that is gold; an accent of another colour stays): `on` lays a few glints at the nodes of the pattern's underlying lattice, spread by the page's seed: the corners that neighbouring tiles share (stars_8_4, asanoha, kikko, penrose_rhombs, greek_crosses, shippo: the corners of the lattice the stars or cells are built on, which are not where their bands cross), the corners that neighbouring outlines share (hexagram_lattice, khatam), or the points where two circles meet (overlapping_circles, seigaiha); `core` makes the stroke down the middle of a band gold, and nothing else; `cells` gilds a few whole cells; `knobs` sets a gold knob at the middle of every cell; `off`, the default, leaves the field as it is. `herogilding=on` paints the hero's lines in gold and combines with any `glint`. `deviant` turns whole cells and paints them in another colour: `on` turns one on the page, a number from 2 to 4 that many, on different edges of the paper in a perimeter band and of the text in a field, a second on an edge only when every edge has one, and never two next to each other; where there is room for fewer than asked the log says so. `stray=on` lets one cell come loose from the field's edge and lie at least about a cell's width from the gap it left, a dotted path leading back to it, clear of the text as the field is; where no place keeps that, none is laid and the log says so.

The places are drawn from the page's seed, so a seed gives the same page, and a page without the keys is painted exactly as it was. `glint=core` is laid down the core of a band wherever the pattern draws one, at least 0.6 pt wide, and nowhere else: at the patterns' own widths that is `stars_8_4`, and `truchet` and `celtic_knot`, whose core is gold already; `asanoha`, `overlapping_circles`, `shippo`, `kikko`, `kolam` and `rosette_lattice` draw a core narrower than that (a larger `scale` or `bandwidth` widens it), and `seigaiha`, `greek_crosses`, `penrose_rhombs`, `khatam` and `hexagram_lattice` draw none (their bands are solid, or the core role paints a disc or a field, which `glint` leaves alone). Such a page is painted as without the key, and the log says so. A pattern with nothing to lay a key by is painted as it is, and the log says why: `celtic_knot` and `sikku_kolam` have no cells for `cells`, `deviant` and `stray`, no middles for `knobs`, and no nodes for `on`; `truchet` (its arcs meet at the middle of a tile's edge) and `rosette_lattice` (its straps cross inside the rosette) have no nodes for `on`. In a band of whole rows each side is a strip of its own: `deviant` draws from the seed which strips carry one, and `stray` one strip only. The sheets below are made by `just pattern-touches` (docs/pattern-touches.md).

What each key and value does in each pattern, from a run of `just pattern-touches OUT inventory` (docs/pattern-touches.md; the A4 page of the mixer's opening colourway, the patterns' own band width): *lays* places something; *bandwidth=3* lays nothing at the pattern's own width, for its core is under 0.6 pt, and lays at bands three times as wide (a larger `scale` widens it too); *no core drawn* draws no band core even then (the bands are solid, or the core role paints a field or a disc, which `glint` leaves alone); *no* means the pattern has nothing to lay the value by, the log says so and the page is painted as without the key; *none laid here* means it is supported but this page had no room. `glint=core` at `celtic_knot` and `truchet` lays gold down cores that are gold already.

| pattern | glint=on | glint=core | glint=cells | glint=knobs | herogilding=on | deviant=on | stray=on |
|---|---|---|---|---|---|---|---|
| asanoha | lays | bandwidth=3 | lays | lays | lays | lays | lays |
| celtic_knot | no | lays | no | no | lays | no | no |
| cosmatesque | lays | no core drawn | lays | lays | lays | lays | lays |
| greek_crosses | lays | no core drawn | lays | lays | lays | lays | lays |
| hexagram_lattice | lays | no core drawn | lays | lays | lays | lays | lays |
| khatam | lays | no core drawn | lays | lays | lays | lays | lays |
| kikko | lays | bandwidth=3 | lays | lays | lays | lays | lays |
| overlapping_circles | lays | bandwidth=3 | lays | lays | lays | lays | lays |
| penrose_rhombs | lays | no core drawn | lays | lays | lays | lays | lays |
| rosette_lattice | no | bandwidth=3 | lays | lays | lays | lays | lays |
| seigaiha | lays | no core drawn | lays | lays | lays | lays | lays |
| shippo | lays | bandwidth=3 | lays | lays | lays | lays | lays |
| sikku_kolam | no | bandwidth=3 | no | no | lays | no | no |
| stars_4_6_12 | lays | lays | lays | lays | lays | lays | lays |
| stars_8_4 | lays | lays | lays | lays | lays | lays | lays |
| truchet | no | lays | lays | lays | lays | lays | lays |

![glint: today, on, core, cells, knobs, herogilding](docs/images/pattern-glint.png)

![deviant: three seeds, off and on](docs/images/pattern-deviant.png)

![stray: three seeds, off and on](docs/images/pattern-stray.png)

#### The perimeter band

`layout=perimeter` lays a pattern as a band round the paper's edge, the same width on all four sides: `perimeterwidth` mm wide (12 by default, 4 to 40). Where a margin is narrower than that, the whole band narrows to what the narrowest side holds, so it stays as wide all round and clear of the text block; with room for under 4 mm no band is drawn. The log says so once per page: a theme sets its margins after the band. The band keeps clear of the whole text block, not of its lines, of every `\florareserve` rectangle, and of a running head above the block under `header`; it runs to the paper's top past `gesture.top_inset` and the header clip that keep flora clear of a running head, so a frame title inside the text block keeps its band above it. The lattice is laid about the paper's centre, so the band meets the paper alike on opposite sides.

`edge` says how the band ends toward the text: `border`, a straight edge cut along the band's inner line, with a rule there; `cell`, whole cells; `fade`, whole cells paling into the paper toward the text; `dissolve`, the band whole, its cells falling away past its inner edge into the margin before the text (give it a margin of about 8 mm); `rows`, whole rows: the cells sized so that a whole number of the pattern's repeats fills the band, ending on its inner edge, the number that brings them nearest the size the other edges give (never below the pattern's floor), each side the same strip turned onto it and mitred at the corners. With no `edge` a pattern takes its own: whole rows for `asanoha` and `stars_8_4`, whose rows end straight, and for `celtic_knot`, laid as one closed plait filling the band, its strands turning back at the band's inner edge and running off the paper's edge as every band does (closing inside the margin under `outer=margin`; a straight edge where no panel fits), and `border` for every other pattern. `edge=dissolve` written out is the dissolving band, not the pattern's own edge. On a dark backdrop the ground follows the cells under `edge=cell` and lies as one straight panel under `border` and `rows`. `edge=guilloche` has no form in a band: the pattern's own edge is used and the log says so. A band draws no `hero`; the log says so too.

A band suits small, compact cells. `penrose_rhombs` has no repeat and shows only fragments in a band; `khatam` and `hexagram_lattice` need 12 mm; whole rows of `hexagram_lattice` at 8 mm would be smaller than its floor; and patterns without a repeat (`penrose_rhombs`, `sikku_kolam`) cannot be laid in whole rows. Each is drawn all the same, with a line in the log, once per page.

For a package or theme the band has a cost: it paints the paper's top margin outside the text block, so whatever the theme draws there (a running head, a logo) is painted over unless it is kept clear with `\florareserve`, which breaks the band there.

A pattern is painted in roles of its own, named for the geometry: `band` (the strapwork and line work), `core` (the light line down a band's middle, the paper unless set), `fielda` and `fieldb` (the two fields of colour: stars, tiles, petals), `ground` (a surface under the cells, for the patterns that have one) and `accent` (centres, dots and jewels, gold unless set). `patternpalette={band=..., fielda=..., ...}` sets them: an iroshizuku ink by name, an ink group (one of its inks for the whole page), `paper` or `gold`, and for the ground also `none`; an ink may carry its lightness and the share of its colour it keeps, as `ink:L` or `ink:L:share` (`fielda=ina-ho:0.71:0.8`); without a lightness an ink takes the role's own, and for `core` and `accent`, which have none, its richest (most chromatic) shade. Every `colourway` sets them all, chosen for tiles and mosaics rather than taken from its flowers, whatever an earlier colourway or `patternpalette` set (a `patternpalette` after it changes the roles it names), and a role a palette leaves out takes the ink of the flora part it corresponds to (`band` and `ground` the leaves', `fielda` the blooms', `fieldb` the sprays'). `saturation` (0 to 1, default 0.5) says how much of their inks' colour the fields and the ground keep, so that a pattern reads as muted pigment rather than full ink; a share a palette gives a field or the ground is the one it keeps at the default saturation, and other saturations scale it (0 greys it). A lightness the palette gives the ground holds on every pattern, each pattern's own ground lightness being the fallback, and a dark ground lights the bands that lie on it: a line pattern's, not those of a surface pattern (tiles, stars, rosettes), whose bands lie on its fields and keep their own lightness.

`finish=lines` draws a pattern as pure line work: its bands and outlines alone, nothing filled, no fields and no ground; a pattern made only of filled tiles (`penrose_rhombs`, `hexagram_lattice`, `greek_crosses`, `kikko`) becomes its tiles' outlines, and dots become rings. `bands` says how the bands are drawn: `strap`, a broad band with a fine contour round a light core, `line`, one thin line, or `auto` (the default), each pattern's own (under `finish=lines`, `stars_8_4`, `shippo`, `overlapping_circles` and `rosette_lattice` take `line`). `bandwidth` scales the bands and lines (0.25 to 4). A strap too narrow for its contour to show either side of its core becomes one solid line. `ground` says where the palette's ground lies under the patterns that have one (`asanoha`, `sikku_kolam`, `rosette_lattice`): `auto` (the default) leaves the paper on a light page and lays one straight panel on a dark one, `off` never lays it, `panel` always lays the panel, `motif` ends it along the motif, `round` gives it a rounded edge and `cells` lays a square per cell (`on` is read as `panel`). `ends` says how a pattern's lines end where the field ends (`sikku_kolam`, `celtic_knot` and `truchet`): `closed` turns every line back so none ends loose -- `celtic_knot` as one closed panel turning back just inside the paper's edges, `truchet`'s bands paired off and turning back along the edge on its dropped side, half a tile past the wall and keeping the field's gap there; `bleed` lets that panel run off the paper's edges instead (under `outer=margin` it closes at the margin, as `closed` does; for the other two it is `closed`); `whole` lets a line fall away whole with its dots (`truchet`: a band that cannot stand whole falls away whole, which leaves a narrow band nearly empty); `cut` cuts the lines cell by cell; and `auto`, the default, takes each pattern's own (`closed` for all three). In a perimeter band `truchet`'s closed turns show under `edge=cell`; under the band's own `border` its arcs end at the rule. `finish=lacquer`, for `sikku_kolam` and `asanoha`, draws them as thin gold line work on the ground laid as one panel: `ground=panel`, `bands=line`, `bandwidth=0.5` and a gold band in one value, with any colourway; `ground`, `bands` or `bandwidth` set on the page go before it, and on any other pattern it is the usual filled finish and the log says so. `panels=on` lays `sikku_kolam` out in symmetric panels (the default under `auto`), `panels=off` draws one free kolam. `lighten` (0 to 1, default 0) lightens the fields toward the paper. On a dark backdrop a pattern's inks are repainted light as flora's are and its paper follows the page; a dark ground stays dark under the bands it lights.

The star patterns have three keys of their own. `starfill=split` lays `khatam`'s star in its two squares, the square on its point in the first field and the other square's corners in the second, with the crosses the paper; `starfill=whole`, the default under `auto`, lays the whole star in one. `gapfill=paper` leaves the paper between the stars (`khatam`'s crosses, `hexagram_lattice`'s rhombs); `gapfill=field`, the default, lays them in the second field. `alternate` deals `hexagram_lattice`'s stars into the fields: `rows` the first and the second row by row, `three` the first, the second and the accent so that no two touching stars share one, both with the paper between; `off`, the default, lays every star in the first. Where a pattern ends, a cross or a rhomb is laid only between stars that are all there, so the field ends along the stars' own outline.

Two colourways are made for patterns: `tsuki-mi` (月見, moon viewing), ochre, green earth and earth red under a night blue, taken from the geometry study's sketches (`chiku-rin` bands, `ina-ho` and `sui-gyoku` fields, `fuyu-gaki` accents, a `tsuki-yo` ground), and `usu-zumi` (薄墨, thin or diluted ink), greys muted to a third of their colour with gold (`take-sumi` bands, fields from the `grey` group and `fuyu-syogun`, a `take-sumi` ground). Both also colour flora.

`hero` adds one large radial motif to a pattern page, as a flora page has
its hero bloom: `rosette` (rings of petals round a gold centre),
`phyllotaxis` (840 seeds set as a sunflower sets them, golden angle by
golden angle, very small at the centre and almost touching at the rim,
with no contour line, gold at the centre to red at the rim), `rose` (a
rose window of glass roundels and tracery), `guilloche`
(rings of fine hypotrochoids, as a rose engine cuts them),
`turned_circles` (forty circles turned about the centre, filling a ring),
`circle_disc` (the overlapping circles cut to a disc in a rim of two
rings, the seven middle ones picked out; a finite figure, where the
pattern `overlapping_circles` is the lattice without end) or
`cosmatesque` (Sierpinski triangles in a hexagon in a ring of pointed
triangles on a dark ground, the same figure as the pattern of that
name, its recursion depth following the disc's size). It
sits in the top corner of the pattern's side, the top right for `right`
and the top left for `left` (`split` takes the outer one), and the top
right for layouts with both sides or the whole page. With `outer=bleed`
it is centred on the paper's corner and runs off it; with `outer=margin`
it is a whole disc inside the margin, touching it at the top and the
side. It is as large as half the page's smaller side, or smaller where
it would come nearer the text than the field may; a corner with too
little room gets none (a whole disc needs about twice the room). The cells give way to it, keeping clear of its disc as they keep
clear of the text, and it grows ring by ring from its centre. `hero=none`
(the default) leaves the page as it was.

```latex
\florasetup{layout=right, pattern=asanoha, edge=dissolve, colourway=autumn}
\florathispage{pattern=stars_8_4, hero=rose, edge=guilloche}
\florathispage{pattern=sikku_kolam, colourway=tsuki-mi, ground=on}
\florathispage{pattern=penrose_rhombs, finish=lines, bands=line}
```

A new pattern is a Lua file that returns its description (the fields are
explained in `lua/flora/patterns.lua`) and is listed in that file's
`MODULES`.

### Lettering

`\floraletters` draws a line of display capitals as an engraver lettered
them, from the font's own outlines, in the font and size in force:

```latex
{\fontsize{46}{52}\selectfont\floraletters{FLORA'S}\par}
{\fontsize{30}{36}\selectfont\floraletters[style=engraved, arch=24]{DICTIONARY}\par}
```

- `style`: `outline` (the letter drawn round), `shaded` (outlined, with a
  hatched shadow; the default) or `engraved` (the face ruled with fine
  lines over a solid shadow).
- `arch`: the degrees the baseline bends through. Positive arches the
  middle up, negative sags it; 0 (the default) keeps it straight.
- `ink`: an iroshizuku ink by name for the line work, or `black` (the
  default).

It needs an OpenType or TrueType font, as LuaLaTeX's default Latin Modern
and any `fontspec` font are; with another font the text is set as usual,
with a warning in the log. The flora keeps clear of the lettering as it
does of text.

It also grows into gaps in the text. A gap between lines taller than about
three lines (40 pt), such as a `\vspace` left for a figure, opens across
the text's full width and the flora reaches into it. The space below a
short last page fills the same way.

`tex/lorem.tex` (`example.tex` in the zip) uses the first six layouts,
with a comment at every setting; `tex/titles.tex` (`titles.tex` in the
zip) has a title page in each of the other four, lettered with
`\floraletters`.

### Inline ornaments

`\floraornament[width=1em,height=1em,baseline=0pt,seed=1,color=.]{gilt_star}`
draws one ornament in the text, for a bullet or a divider, in a single colour.
Any ornament kind is accepted (see the gallery). Width and height are its
nominal box, in any TeX units, and the baseline is measured up from that box's
bottom. `color` is an xcolor expression; `.` is the current colour. It has its
own random stream, leaves the page's settings alone, and works with `\floraoff`.

```latex
\floraornament[width=6em,height=1em,color=blue]{fleuron_rule}
```

The simple `gilt_*` kinds suit small bullets; detailed cartouches need room.

### Long documents

Growing a page's flora takes a few seconds. Each page's flora is kept in
a folder `<jobname>-flora/` beside the PDF, named by everything it
depends on (the page's layout, the settings and the package's code), so
the next compile reuses every page whose text did not move. The second
and third runs that LaTeX and `latexmk` make cost almost nothing, and
an edit grows again only the pages it reflows. The folder holds about
as much again as the PDF; pages no compile has used for three runs are
deleted, and the folder can be deleted at any time.
`\florasetup{cache=false}` grows every page afresh and keeps nothing.

A `lualatex --draftmode` run writes no PDF, so it grows no flora.
`\floraoff` stops the flora from the page it falls on and `\floraon`
starts it again, so a long document can be drafted with the flora off
(`\floraoff` in the preamble) or with it only on the chapters being
worked on.

The flora is tens of megabytes of PDF drawing per page before
compression, so the package lowers LaTeX's compression level from 9 to
4: the PDF is about 7% larger and compiles in about half the
time. Set `\pdfvariable compresslevel=9` after `\usepackage{tikzflora}`
for the smallest file.

## Using flora from another package

A package that lays out its own pages, a presentation theme for example,
can tell flora what it knows. None of this changes an ordinary document:
without these settings every page is drawn as before.

- `\florasetup{header=body}` keeps the flora below a title the package has
  measured; `header=margin` lets it grow in the margins beside it. The
  package supplies `\floraframetitlepresent` (`0` or `1`) and
  `\floratitleheight` (a dimension in pt). A header mode also fits the hero
  bloom into narrow margins and keeps it above the ornaments.
- `\florasetup{tune={gesture={top_inset=24}, compose={hero_shift=21}}}`
  overrides values in `lua/flora/tune.lua`. Dotted paths also work. Named
  tables merge at every depth and lists are replaced whole. An unknown path
  or a value of the wrong type stops the compile, and the values are
  restored after each page.
- `\florareserve{x0}{y0}{x1}{y1}` keeps the flora out of a rectangle on the
  following pages, and `\floraclearreserve` clears them. Coordinates start
  at the paper's lower-left corner and may be TeX dimension expressions.
  The perimeter band (`layout=perimeter`), of flora or of a pattern, runs past
  the top inset and the header clip to the paper's top, so a theme that draws
  in its top margin outside the text block reserves that rectangle, or the
  band paints over it. A rectangle over the running-head mark moves the mark
  down or makes it smaller. Where that would put it on the corner bloom the
  mark is left out, and the log says so;
  `\florasetup{tune={gesture={mark_over_bloom=1}}}` (or `\florathispage`,
  for one page) keeps it there.
- `\florabackground[top]{color}{height}` paints a band under the flora at
  the top (or `bottom`) of the page; height `0pt` removes it.
- `\floratextblockx{left}{right}` gives the text block's horizontal limits,
  as dimensions in pt, in place of the ones read from the page geometry.

Pages with a reserved rectangle or a background band are not kept in the
page cache.

From Lua, `flora.page(a)` accepts `a.prepare_spec(spec)`; check
`flora.prepare_spec_version == 1` first. It runs after the page's content
is measured and before it is drawn, and changes the spec in place, so a
package can give several pages one seed and one geometry. Without the
callback nothing changes.

`flora.page(a)` also accepts `a.render_page(spec, a)`, checked by
`flora.render_page_version == 1`. It may return a painter, `true` once it has
set the page itself, or nil to draw as usual; such pages skip the page cache.
The [versioned Lua progression API](docs/progression.md) plans a whole page
once and reuses its painting for overlays or timed frames. `tex/progression.tex`
and `tools/progression.lua` demonstrate TeX and standalone PDF rendering.

## Working on tikz-flora

The repository uses [just](https://github.com/casey/just). These recipes
add the TinyTeX binaries to `PATH`:

- `just build NAME [SEED]`: compile `tex/NAME.tex` to `build/` with a PNG
  preview. `just build lorem` builds the example; `just build reference`
  builds a page laid out like the reference photo, which the tuner uses.
- `just grow NAME SEED PAGE`: build `build/grow-NAME-PAGE.mp4` and `.gif`
  of a page as it grows. It needs ffmpeg, poppler (`pdftocairo`) and
  ImageMagick.
- `just frame-flora [SET] [OUT] [SEEDS]`: render flora round the paper's edge and measure it: `measure` gives, for layout=perimeter and surround, how far each side's ink lies from the paper's edge, how much of the side it covers and what reaches the text block (`summary.md`); the other sets are sheets of band prototypes (`tools/frame_flora.lua` names them).
- `just gallery`: draw every ornament kind, labelled, to
  `build/gallery.pdf` (`tex/gallery.tex`).
- `just dist`: build `build/tikzflora.zip`. `just test-dist` compiles the
  example from the unpacked zip alone.
- `just test [JOBS]`: run the Lua and Python unit tests, JOBS at a time. `just test-times` times each test and `just profile` shows where a run spends its time; `docs/testing.md` explains them. `just test-tex` and `just test-preview` check against real compiles.
- `just venv`: make `.venv` with the Python tools lint runs (ruff, pyright, and numpy and Pillow for pyright), pinned in `requirements-dev.txt` as CI pins them. Run it again when the file changes.
- `just lint`: lua-language-server over the Lua, ruff and pyright over the Python, shellcheck over `tools/*.sh`; each must be installed, and a missing one fails the run with a line saying how to get it. ruff and pyright are taken from `.venv` before `PATH`. Files whose findings are not yet cleaned are listed in `.lint-exempt`; the list only shrinks, so clean a file and delete its line. The same check runs in CI.
- `just site-bake`, `just site-dev`, `just test-site`, `just site-deploy`:
  build, test and publish the site. `site/README.md` explains them.
- `just tuner`: run a local web app with a slider for every setting in
  `lua/flora/tune.lua`, drawing `tex/reference.tex` beside the de-warped
  reference photo when `tex/reference/rectified.png` is present (it is not
  tracked). It needs Python 3 with numpy and Pillow, and Node.

## Licence

MIT. See `LICENSE`.
