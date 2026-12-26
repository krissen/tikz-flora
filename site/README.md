# krissen.github.io/tikz-flora

The tikz-flora site, a Vite and Svelte app published on GitHub Pages under `/tikz-flora/`. The upstream project's site is its own, at https://flora.alpacasoft.dev/. It has four pages, each its own HTML entry with its own link preview:

| Page | Entry | Contents |
|---|---|---|
| `/` | `index.html`, `src/pages/Home.svelte` | The title page, the colourways, the grow animation, the example document and the contents |
| `/mixer/` | `mixer/index.html`, `src/lib/Mixer.svelte` | The live mixer, full screen; `?way=NAME` opens on a colourway |
| `/ornaments/` | `ornaments/index.html`, `src/lib/Gallery.svelte` | Every ornament kind, by slot |
| `/guide/` | `guide/index.html`, `src/lib/Guide.svelte` | Setup, settings and credits |

`src/lib/Shell.svelte` gives every page its running head and colophon, and
`src/app.css` holds the shared type, colours and the book grid. Only the
mixer and the ornaments page load the generator.

Every address the source builds goes through `url()` in `src/lib/urls.js`, which takes the base from the build (`import.meta.env.BASE_URL`), and each page's canonical, `og:` and `twitter:` addresses are filled in from the same base by a small Vite plugin in `vite.config.js`.

## Recipes

Run these from the repository root. They need Node and the TeX tools
listed in the root README.

- `just site-bake [SEED]`: compile `tex/lorem.tex` and write the generated assets to `public/`, stamped with the source version (`public/bake/stamp.json`). Run it once before `site-dev`, and again after changing the example or the generator's look. It is two recipes: `just site-bake-data` makes the zip and `public/bake/` in a few minutes, which is enough for the tests, and `just site-bake-pictures` makes `public/img/` and `public/media/`, which takes most of an hour. Only `site-bake` writes the stamp, so the site cannot be published after just one of them.
- `just site-dev`: serve the site with hot reload at http://127.0.0.1:5174/tikz-flora/.
- `just test-site`: build the site and drive it in headless Chrome (`tests/e2e.mjs`). The test checks the assets, each page's title, link preview and address on all four pages, and internal links; it grows a page in the mixer, checks that the controls scroll without moving the page, and checks the setup line the mixer writes. It also sweeps the built `dist/` for any address that lacks the base (`tests/base-sweep.mjs`), does the same on a second build with another base (`/prov/`), and checks the sweep's own forms against made-up files (`tests/base-sweep-test.mjs`). It also checks that the browser tests let only a picture the page itself cancelled pass as a failed request (`tests/request-failure-test.mjs`), that a test process still ends after asking a server for a file (`tests/fetch-read-test.mjs`), and that each test's server is its own (`tests/serve-test.mjs`). It tests the publish script (`tests/publish.mjs`) against scratch repositories. Set `SITE_URL=https://krissen.github.io/tikz-flora/` and run `node site/tests/e2e.mjs` to check the published site instead.

  Each browser test serves the site on a free port (`tests/serve.mjs`), so runs can overlap on one machine. To choose the port, set `SITE_TEST_PORT` (e2e), `SITE_TEST_PORT_MARGINS`, `SITE_TEST_PORT_LATE`, `PATTERN_KEYS_PORT` or `BENCH_PORT`.

  `node site/tests/faults.mjs` puts known faults into copies of the site and checks that the browser tests fail on them. It is not part of `just test-site`. Name one or more faults to run only those.

  On GitHub, `.github/workflows/site.yml` runs the same tests on pull requests that change the site or the engine, except that `pattern-keys.mjs` runs without WebGL there. It bakes the data from the pull request and takes the pictures from the published site. `e2e.mjs` runs only when `site/` or the workflow changes. Before publishing, start the workflow by hand with `gh workflow run site.yml --ref beamer-floral`, so that `e2e.mjs` also runs on changes to the engine. When a pull request adds a new picture, `tests/pictures.mjs` fails there and names the picture until it has been published.
- `just garden`: build the garden for other web pages into
  `build/garden/`: `garden.js` and `assets/`, served together from any
  folder. `src/lib/garden.js` documents its interface; the garden's
  layout is `lua/flora/garden.lua`.
- `just test-garden`: build the garden, test its clock
  (`tests/garden.mjs`) and grow it in headless Chrome from a folder of
  its own (`tests/garden-e2e.mjs`).
- `just renderers`: serve the renderer bench at http://127.0.0.1:5175/tikz-flora/tools/renderers.html. It grows one garden and draws it with flora's WebGL2 and 2D canvas renderers. It shows each renderer's median time and a map of where the two pictures differ. The page's URL holds the form, so a link reproduces a run. The bench is a development page and is not part of the build.
- `just renderers-bench [key=value ...]`: run the same bench in headless
  Chrome and print its table (`tests/renderers-bench.mjs`). The keys are
  the form's fields, e.g. `dpr=1 settings=backdrop=dark`. The bench fails
  when the renderers differ at more than 3% of inked samples.
- `just site-publish [push]`: build the site from the baked data, check every address under the base, and commit `dist/` with an empty `.nojekyll` to the `gh-pages` branch, locally. Each publish is a normal commit on the branch's last one, made through a temporary index, so the worktree is not touched. It fetches `gh-pages` from origin first and builds on it (following it when it is ahead); branches that have gone apart are refused, never merged or forced. It refuses a dirty worktree, missing baked data, or data baked from another version than HEAD (the stamp `site-bake` writes). It does not push by itself: without an argument it prints what would be pushed; `just site-publish push` pushes `gh-pages` to origin.

## Baked assets

`site-bake` writes these files. They are build output and are not
committed.

| Path | Contents |
|---|---|
| `public/tikzflora.zip` | The drop-in package from `just dist` |
| `public/bake/spec-N.lua` | The measured page specs (text block, lines, header) of example pages 1, 2, 3, 4 and 6 |
| `public/bake/text-N.png` | The text of each of those pages, without flora |
| `public/bake/manifest.json` | Which baked page each mixer layout uses |
| `public/bake/stamp.json` | The source version the data was baked from |
| `public/img/page-N.jpg` | Every page of the finished example |
| `public/img/colourway-N.jpg` | Page 4 in each colourway of `src/lib/colourways.json` |
| `public/img/flora-margin.png` | The first colourway's flora alone, beside the guide |
| `public/img/og.jpg` | The 1200 x 630 link preview, from the colourway pages |
| `public/media/grow.mp4`, `grow.gif` | Page 3 growing |

## Colourways

`src/lib/colourways.json` lists the colourways the site opens with: a
name, a seed and an ink for every palette part. The home page and the
mixer read it, and `site-bake` renders each one with `tools/preview.lua` on
page 4, grown with the mixer's starting mix (the `fresh, visitors=1`
settings), so "Use these inks" reproduces the picture exactly.

## The mixer

The mixer runs the package's own Lua in the browser. `vite.config.js`
lets the app import `../lua/flora/*.lua`, so the site always runs the same
generator as the package.

1. `src/lib/render.worker.js` mounts the Lua files into wasmoon (Lua 5.4
   in WebAssembly) in a Web Worker.
2. For each change, `src/lib/Mixer.svelte` sends the worker the baked
   spec of the chosen layout with the seed, mix, ornaments, palette and
   spin. The worker calls `Compose.page`.
3. The worker draws the page with `src/lib/draw.js`, which hands the PDF
   content stream `paint.lua` writes (`pdfout.lua` `M.scene`) to the
   `flora` package (github.com/wn-mitch/flora, pinned in `package.json`):
   its reader turns the stream into a display list and its WebGL2
   renderer draws it on an OffscreenCanvas. Where WebGL2 is missing, or
   with `?renderer=canvas2d`, flora's 2D canvas renderer draws it. The
   worker returns a bitmap, and the baked text image is multiplied over
   it. With `?renderer=pdf` the worker returns PDF bytes instead and
   pdf.js draws them, for comparison. The status line names the renderer.

   flora's reader knows only the operators in `src/lib/scene-ops.json`;
   `tests/test_scene_ops.lua` fails when `paint.lua` writes any other,
   and `tests/e2e.mjs` checks that flora's list matches the file and
   that both renderers match pdf.js on the same page.
4. `src/lib/setup.js` writes the `\florasetup{...}` line for the current
   settings.

The panel is steered by project (Article, Book, Beamer) and expression
(Flora, Geometry) above the settings: the project chooses the baked page
(A4, or 16:9 for Beamer, whose line is for the beamer-floral theme and
carries its Growth and stage sections), the expression chooses the sections, and a
control shows only where the engine can use it in that state, by the
conditions in `src/lib/visibility.js` (each with its reason in the code;
the catalog's per-pattern reads are the engine's own tables). A withheld
proof at the pages' real sizes (`just proof`, see `docs/testing.md`)
paints the hidden keys and fails if any of them changes the page. The
perimeter band's controls stand with the layout choice, as does the
stage. Four engine keys have no control on purpose: `tune` (free text for
the package's own tuning), `cache` (a compile's render cache), `giltdpi`
(a print resolution) and `header` (the baked page's furniture) — they are
in the line's guide, not the panel.

The panel's choices are kept in the URL, so a reload or a shared link opens with them set. `src/lib/link.js` has one table of keys, used to read the URL on load and to write it as the panel changes. Only that which differs from the opening state is written. Unknown or invalid values are ignored; other keys, such as `renderer`, are left alone.

| Part of the panel | Keys |
|---|---|
| Page | `project`, `layout`, `expression`, `seed`, `backdrop` |
| Colours | `way` (any colourway in the catalog; the panel's seven bring their own seeds, and `original` is the package's own), `palette`, `spin` |
| Plants | `mix`, `ornaments` |
| Pattern | `pattern`, the catalog's pattern keys (`edge`, `hero`, `scale` and others), `patternpalette` |
| Perimeter band | `perimeterwidth`, `perimeterflora`, `perimeterdensity` |
| Slides | `stage`, `stagewidth`, `stagemargin`, `growth`, `growthduration`, `growthfps` |
| Title lettering | `letterstyle`, `letterarch`, `letterink` |
| Gilt | `gilt`, `giltenv`, `giltlook` |

`mix`, `ornaments`, `palette`, `patternpalette` and `giltlook` take a list, `name=value,name=value`. A `pattern` without `expression` opens Geometry, `expression=geometry` without `pattern` opens on kikko, and an unknown `pattern` opens on Flora.

LuaLaTeX runs Lua 5.3 and wasmoon runs Lua 5.4. `just test-lua54` checks
that both paint identical pages.

## Serving

The site is static files, served by GitHub Pages from the `gh-pages` branch under `/tikz-flora/`. Pages answers byte ranges itself (a `curl -r 0-99` on a media file gets a 206), which iOS Safari needs to play the video, so no worker stands in front of it. The empty `.nojekyll` the publish recipe commits stops Jekyll from skipping the built files, so `dist/` is served as it is.
