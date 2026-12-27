set export
# A recipe that passes on what it was given does so as "$@": each argument
# stays one argument, with its spaces and parentheses (`just profile -e
# 'print(1)'`), where {{args}} would be pasted into the command line.
set positional-arguments

PATH := env("HOME") / "Library/TinyTeX/bin/universal-darwin" + ":" + env("PATH")
TEXINPUTS := "./tex//:"
# Values saved from the tuner override lua/flora/tune.lua when present.
# An interpreter with numpy and Pillow for tuner/; Homebrew's newest
# python3 may not have them yet.
PYTHON := env("FLORA_PYTHON", "python3.14")
FLORA_TUNE := if path_exists(justfile_directory() / "tune-local.lua") == "true" { justfile_directory() / "tune-local.lua" } else { "" }

# Compile a document in tex/ to build/<name>.pdf and a PNG preview.
build name="lorem" seed="1" dpi="200":
    mkdir -p build
    lualatex -interaction=nonstopmode -halt-on-error -output-directory=build \
        -jobname={{name}} "\def\florseed{ {{seed}} }\input{tex/{{name}}.tex}" > build/{{name}}.out || (tail -30 build/{{name}}.log; exit 1)
    pdftocairo -png -singlefile -r {{dpi}} build/{{name}}.pdf build/{{name}}
    grep -h 'flora:' build/{{name}}.log || true

# Time a compile of tex/manuscript.tex, a 51-page book with flora on every
# page, to build/manuscript.pdf; prints the seconds taken and the file size.
bench:
    mkdir -p build
    /usr/bin/time -p lualatex -interaction=nonstopmode -halt-on-error -output-directory=build \
        manuscript > build/manuscript.out 2> build/bench.txt || (tail -30 build/manuscript.log; exit 1)
    grep real build/bench.txt
    pdfinfo build/manuscript.pdf | grep -E 'Pages|File size'

# The Lua unit tests under texlua, the tune.lua writer's and the linter's
# tests: tools/test.sh, the list CI and the pre-push hook use (-j auto
# when JOBS is left out). `just test 1` stops at the first failure.
# Every test, JOBS at a time (default half the processors), e.g. `just test 6`.
test jobs="auto":
    FLORA_PYTHON={{PYTHON}} tools/test.sh -j "$1"

# Every test (or NAMES) timed, JOBS (a number or auto) at a time: the times
# are kept as build/test-times/STAMP-PID.tsv, build/test-times.tsv points at
# the latest, and the table shows the least wall time jobs could take.
# `python3 -I tools/test_times.py compare OLD NEW` compares two runs
# (docs/testing.md).
test-times jobs="4" *names:
    FLORA_PYTHON={{PYTHON}} {{PYTHON}} -I tools/test_times.py run "$@"

# E.g. `just test-linux` (the fast set), `just test-linux tools` or
# `just test-linux -j 4 mix` (tools/test-linux.sh, docs/testing.md): the
# tests in a container of CI's Ubuntu, where /bin/sh is dash; needs docker.
test-linux *args:
    tools/test-linux.sh "$@"

# E.g. `just bodies-compare main` or `just bodies-compare HEAD~1 bands`
# (tools/bodies-compare.sh, docs/testing.md): whether the working tree
# paints byte for byte what REF painted, page by page; with
# `--expect FILE` first, whether exactly the pages FILE's patterns name
# differ.
bodies-compare ref *suites:
    tools/bodies-compare.sh "$@"

# E.g. `just profile tests/test_pattern_perimeter_1.lua`, or `just profile
# --time flora.pattern.clearance tests/test_pattern.lua` (docs/testing.md):
# where a Lua run spends its time, sampled by function and line.
profile *args:
    texlua tools/profile.lua "$@"

# E.g. `just touches-measure timing --patterns kikko --scales 1,0.5`, or
# `just touches-measure visible --seeds 3` (tools/touches_measure.lua,
# docs/testing.md): the CPU seconds of a page per touch key and value, or
# whether each place a touch reports shows its own ink.
touches-measure *args:
    texlua tools/touches_measure.lua "$@"

# `just truchet-cost [WIDTH HEIGHT SCALE OUTER [SEED]]`
# (tools/truchet_cost.lua, docs/testing.md): the CPU seconds and meeting
# search counts of truchet pages.
truchet-cost *args:
    texlua tools/truchet_cost.lua "$@"

# The running-head mark against the corner bloom: `just mark-measure bloom
# --seeds 300`, `just mark-measure under SPEC...` (tools/mark_measure.lua).
mark-measure *args:
    texlua tools/mark_measure.lua "$@"

# What a page costs (tools/page_times.lua, docs/testing.md): CPU seconds,
# instructions and a digest of the paint, for the layouts whose costs differ
# most or for the pages named, e.g. `just page-times "454 255 wreath 7 none"`.
page-times *pages:
    texlua tools/page_times.lua "$@"

# The withheld proof (docs/testing.md): draw states and the keys the rule
# hides in them, paint those keys at the pages' real sizes, and check
# that no hidden control has an effect. E.g. `just proof 31 96`. Its
# tables stand in build/proof/, made here.
proof seed="31" count="96":
    mkdir -p build/proof
    node site/tests/sample-states.mjs --seed {{seed}} --count {{count}} --out build/proof/states{{seed}}.tsv
    texlua tools/settings_effect.lua --sample build/proof/states{{seed}}.tsv --realsize --out build/proof/proof{{seed}}.tsv
    node site/tests/withheld.mjs build/proof/proof{{seed}}.tsv

# Lint the Lua (lua-language-server, .luarc.json), the Python (ruff and
# pyright) and tools/*.sh (shellcheck). .lint-exempt lists the files not yet
# clean. Each tool must be installed; the run names a missing one, says how
# to get it and fails. ruff and pyright are taken from .venv (just venv)
# before PATH.
lint:
    python3 -I tools/lint.py

# .venv with the Python tools lint runs, at the versions CI uses
# (requirements-dev.txt): ruff, pyright, and numpy and Pillow for pyright to
# resolve the measuring tools' imports. Run again after the file changes.
venv:
    python3 -m venv .venv
    .venv/bin/pip install -q -r requirements-dev.txt

# Flora round the paper's edge (tools/frame_flora.lua and .py): SET is
# measure (today's layout=perimeter and surround, three papers, three band
# widths, with and without a title), surround-cases and its kin (surround
# in narrow margins and under a title) or a sheet of the band prototypes
# (tools/frame_flora.lua lists the sets). Writes OUT/SET/: the pages,
# measure.tsv and summary.md (where the ink lies on each side, in mm, how
# much of it is solid, the seconds) and sheet.png. SEEDS is a
# comma-separated list. OPTS is formscale=FORM:FACTOR[,...], to try a form's
# scale (band.lua's FORM_SCALE) before it is set there. edge-stems and
# edge-foot lay the main stems alone, against the paper's edge, as the
# margins grow, and write OUT/SET/steps.md; edge-corners gives their
# sharpest corner over side by foot (pages.tsv's turn); edge-fit, edge-cases
# and fold-cases paint such pages. ring-fit and ring-cases are looks tried for the ring over a
# wide title (tools/frame_choices.lua) beside the engine's own, with
# OUT/SET/looks.md. The -fit sets are long: OPTS
# only=LAYOUT,paper=NAME,mm=N,look=NAME,wide=1 takes a part.
frame-flora set="measure" out="build/frame-flora" seeds="11" opts="":
    mkdir -p "{{out}}/{{set}}"
    texlua tools/frame_flora.lua "{{out}}/{{set}}" "{{set}}" "{{seeds}}" "{{opts}}"
    {{PYTHON}} -I tools/frame_flora.py "{{out}}/{{set}}" "{{set}}"

# Sheets of the pattern touches (docs/pattern-touches.md): SET is gold,
# deviant, stray, perimeter or inventory; OUT gets the baked layouts, the
# renders and sheets/. E.g. `just pattern-touches build/pattern-touches gold`.
pattern-touches out set:
    tools/pattern-touches.sh "{{out}}" "{{set}}"

# E.g. `just lint-hint lua/flora/loop.lua tests/perimeter_flora.lua`
# (tools/lint_hint.py, docs/testing.md): lua-language-server's findings in
# those files down to the level Hint, as the editor shows them; just lint
# fails from Warning up.
lint-hint *files:
    python3 -I tools/lint_hint.py "$@"

# The ornament gallery: every ornament kind, labelled, for three seeds
# (tex/gallery.tex), to build/gallery.pdf and .png. ONLY limits it to some
# slots or kinds (comma-separated), e.g. `just gallery flourish,fan 6`.
gallery only="" seeds="3" dpi="100":
    FLORA_GALLERY={{only}} FLORA_GALLERY_SEEDS={{seeds}} just build gallery 1 {{dpi}}

# "Watch it grow": page PAGE of tex/NAME.tex as its flora grows, written to
# build/grow-NAME-PAGE.mp4 and .gif (tools/grow.sh; needs ffmpeg).
grow name="lorem" seed="1" page="1" fps="20" secs="8":
    tools/grow.sh {{name}} {{seed}} {{page}} {{fps}} {{secs}}

# The drop-in package: build/tikzflora.zip with the package, its Lua, the
# worked example, the title pages and a latexmkrc that selects LuaLaTeX
# (also on Overleaf).
dist:
    rm -rf build/dist && mkdir -p build/dist/tikzflora/lua
    cp tex/tikzflora.sty tex/tikzflora-boot.lua tex/latexmkrc README.md LICENSE build/dist/tikzflora/
    cp tex/lorem.tex build/dist/tikzflora/example.tex
    cp tex/titles.tex build/dist/tikzflora/titles.tex
    cp -R lua/flora build/dist/tikzflora/lua/flora
    rm -f build/tikzflora.zip
    # The files sit at the zip's root: Overleaf keeps a top-level folder on
    # Upload Project, and a main document inside one does not compile.
    cd build/dist/tikzflora && zip -qrX ../../tikzflora.zip .
    @echo "dist: build/tikzflora.zip"

# Compiles the example and the title pages from the unpacked zip alone,
# outside the repository and without its TEXINPUTS, as a user would.
test-dist: dist
    rm -rf build/test-dist && mkdir -p build/test-dist
    unzip -q build/tikzflora.zip -d build/test-dist/tikzflora
    # As Overleaf sees it: the package and the example at the root.
    for f in tikzflora.sty tikzflora-boot.lua latexmkrc example.tex titles.tex lua/flora/init.lua; do \
      unzip -l build/tikzflora.zip "$f" > /dev/null || { echo "dist: $f is not at the zip's root"; exit 1; }; \
    done
    cd build/test-dist/tikzflora && env -u TEXINPUTS -u FLORA_TUNE latexmk -quiet example > latexmk.out 2>&1 || (tail -30 example.log; exit 1)
    test "$(pdfinfo build/test-dist/tikzflora/example.pdf | awk '/^Pages/ {print $2}')" = 7
    grep -q 'painted objects' build/test-dist/tikzflora/example.log
    # An edit, as a user makes one: latexmk must settle again (the page
    # cache's index must stop changing once the pages do).
    cd build/test-dist/tikzflora && sed -i.orig "s/a hen's egg/a goose's egg/" example.tex && ! cmp -s example.tex example.tex.orig
    cd build/test-dist/tikzflora && env -u TEXINPUTS -u FLORA_TUNE latexmk -quiet example > latexmk-edit.out 2>&1 || (tail -30 latexmk-edit.out; echo "dist: latexmk did not settle after an edit"; exit 1)
    cd build/test-dist/tikzflora && env -u TEXINPUTS -u FLORA_TUNE latexmk -quiet titles > latexmk-titles.out 2>&1 || (tail -30 titles.log; exit 1)
    test "$(pdfinfo build/test-dist/tikzflora/titles.pdf | awk '/^Pages/ {print $2}')" = 4
    ! grep -q 'floraletters needs' build/test-dist/tikzflora/titles.log
    @echo "dist: example and title pages compile from the zip"

# The browser mixer runs the generator under Lua 5.4 (wasmoon); LuaLaTeX
# runs Lua 5.3. Runs the Lua tests under 5.4 and checks both draw the same
# pages byte for byte. Needs Homebrew's lua@5.4.
LUA54 := env("FLORA_LUA54", "/opt/homebrew/opt/lua@5.4/bin/lua5.4")
test-lua54:
    for f in tests/test_*.lua; do {{LUA54}} "$f" || exit 1; done
    mkdir -p build
    texlua tests/parity.lua build/parity-53.txt
    {{LUA54}} tests/parity.lua build/parity-54.txt
    cmp build/parity-53.txt build/parity-54.txt && echo "lua54: identical to texlua"

# Assets for the site (site/) made from the example, tex/lorem.tex: the
# zip, each layout's measured layout and text page for the mixer, page
# renders, the grow animation and the link-preview image. Both halves, and
# then the stamp site-publish checks: which source version the baked data
# came from, and whether it came from a tree with uncommitted changes. Each
# half takes the stamp away, so half a bake cannot be published.
site-bake seed="3" CW="site/src/lib/colourways.json": (site-bake-data seed) (site-bake-pictures seed CW)
    printf '{"source":"%s","dirty":%s,"baked":"%s"}\n' "$(git rev-parse HEAD)" "$(git status --porcelain | grep -q . && echo true || echo false)" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > site/public/bake/stamp.json

# The half of site-bake the site's tests need, about two minutes: the zip and
# public/bake/ (what the mixer reads).
site-bake-data seed="3":
    rm -rf site/public/bake build/site-bake
    just dist
    mkdir -p site/public/bake build/site-bake
    cp build/tikzflora.zip site/public/
    for _ in 1 2; do FLORA_SPEC_DIR=build/site-bake lualatex -interaction=nonstopmode -halt-on-error -output-directory=build/site-bake -jobname=base "\def\florseed{ {{seed}} }\def\florapages{0}\input{tex/lorem.tex}" > build/site-bake/base.out || (tail -20 build/site-bake/base.log; exit 1); done
    for p in 1 2 3 4 6; do cp build/site-bake/spec-$p.lua site/public/bake/; pdftocairo -png -singlefile -r 110 -f $p -l $p build/site-bake/base.pdf site/public/bake/text-$p; done
    # The mixer's title pages (11 to 14), one for each lettering style and
    # arch (site/bake-titles.mjs): each one's layout, its text without the
    # lettering, and the lettering alone as a mask the mixer fills with ink.
    mkdir -p build/site-bake/titles
    node site/bake-titles.mjs build/site-bake/titles > build/site-bake/titles/list.txt
    while read -r page v f; do \
        d=build/site-bake/titles/$v; mkdir -p $d; \
        FLORA_SPEC_DIR=$d lualatex -interaction=nonstopmode -halt-on-error -output-directory=$d -jobname=full "\def\florapages{0}\input{$f}" > $d/full.out || { tail -20 $d/full.log; exit 1; }; \
        FLORA_LETTERS=hide lualatex -interaction=nonstopmode -halt-on-error -output-directory=$d -jobname=text "\def\florapages{0}\input{$f}" > $d/text.out || { tail -20 $d/text.log; exit 1; }; \
        cp $d/spec-1.lua site/public/bake/spec-$v.lua; \
        pdftocairo -png -singlefile -r 110 -f 1 -l 1 $d/full.pdf $d/full; \
        pdftocairo -png -singlefile -r 110 -f 1 -l 1 $d/text.pdf site/public/bake/text-$v; \
        magick $d/full.png \( site/public/bake/text-$v.png -colorspace gray -threshold 99.5% -negate \) -compose lighten -composite -colorspace gray -negate -background black -alpha shape site/public/bake/letters-$v.png || exit 1; \
    done < build/site-bake/titles/list.txt
    # The mixer's 16:9 pages (tex/slide.tex): page 21 is the content slide,
    # page 22 the title slide; every layout is offered on both projects,
    # the title layouts on the title slide.
    mkdir -p build/site-bake/slide
    for _ in 1 2; do FLORA_SPEC_DIR=build/site-bake/slide lualatex -interaction=nonstopmode -halt-on-error -output-directory=build/site-bake -jobname=slide "\def\florseed{ {{seed}} }\def\florapages{0}\input{tex/slide.tex}" > build/site-bake/slide.out || (tail -20 build/site-bake/slide.log; exit 1); done
    cp build/site-bake/slide/spec-1.lua site/public/bake/spec-22.lua
    cp build/site-bake/slide/spec-2.lua site/public/bake/spec-21.lua
    pdftocairo -png -singlefile -r 110 -f 1 -l 1 build/site-bake/slide.pdf site/public/bake/text-22
    pdftocairo -png -singlefile -r 110 -f 2 -l 2 build/site-bake/slide.pdf site/public/bake/text-21
    # The stage variants (23 right, 24 left): the content slide with its text
    # in a narrow column (12mm text margin, 62.4mm decorated side), for every
    # content layout; the theme's standard stage measures.
    for v in right left; do \
        d=build/site-bake/slide-stage-$v; mkdir -p $d; \
        if [ $v = right ]; then m="left=12mm,right=62.4mm,top=15mm,bottom=15mm"; else m="left=62.4mm,right=12mm,top=15mm,bottom=15mm"; fi; \
        sed "s/margin=15mm,bottom=15mm/$m/" tex/slide.tex > $d/slide.tex; \
        for _ in 1 2; do FLORA_SPEC_DIR=$d lualatex -interaction=nonstopmode -halt-on-error -output-directory=$d -jobname=slide "\def\florseed{ {{seed}} }\def\florapages{0}\input{$d/slide.tex}" > $d/out.log || (tail -20 $d/slide.log; exit 1); done; \
    done
    cp build/site-bake/slide-stage-right/spec-2.lua site/public/bake/spec-23.lua
    cp build/site-bake/slide-stage-left/spec-2.lua site/public/bake/spec-24.lua
    pdftocairo -png -singlefile -r 110 -f 2 -l 2 build/site-bake/slide-stage-right/slide.pdf site/public/bake/text-23
    pdftocairo -png -singlefile -r 110 -f 2 -l 2 build/site-bake/slide-stage-left/slide.pdf site/public/bake/text-24
    printf '%s\n' '[{"layout":"left","page":4,"label":"Left","project":"article"},{"layout":"right","page":3,"label":"Right","project":"article"},{"layout":"centered","page":6,"label":"Centred","project":"article"},{"layout":"split","page":4,"label":"Split","project":"article"},{"layout":"title","page":1,"label":"Title","project":"article"},{"layout":"surround","page":2,"label":"Surround","project":"article"},{"layout":"perimeter","page":2,"label":"Perimeter","project":"article"},{"layout":"flank","page":11,"label":"Flank","project":"article"},{"layout":"wreath","page":12,"label":"Wreath","project":"article"},{"layout":"bouquet","page":13,"label":"Bouquet","project":"article"},{"layout":"scrollwork","page":14,"label":"Scrollwork","project":"article"},{"layout":"left","page":21,"label":"Left","project":"beamer"},{"layout":"right","page":21,"label":"Right","project":"beamer"},{"layout":"centered","page":21,"label":"Centred","project":"beamer"},{"layout":"split","page":21,"label":"Split","project":"beamer"},{"layout":"surround","page":21,"label":"Surround","project":"beamer"},{"layout":"perimeter","page":21,"label":"Perimeter","project":"beamer"},{"layout":"title","page":22,"label":"Title","project":"beamer"},{"layout":"flank","page":22,"label":"Flank","project":"beamer"},{"layout":"wreath","page":22,"label":"Wreath","project":"beamer"},{"layout":"bouquet","page":22,"label":"Bouquet","project":"beamer"},{"layout":"scrollwork","page":22,"label":"Scrollwork","project":"beamer"}]' > site/public/bake/manifest.json
    texlua tools/catalog.lua > site/public/bake/catalog.json

# The other half, about six minutes: public/img/ and public/media/, made from
# what site-bake-data left in build/site-bake and public/bake.
site-bake-pictures seed="3" CW="site/src/lib/colourways.json":
    rm -rf site/public/img site/public/media site/public/bake/stamp.json
    @test -f build/site-bake/base.pdf || { echo "site-bake-pictures: run just site-bake-data first" >&2; exit 1; }
    mkdir -p site/public/img/large site/public/media
    just build lorem {{seed}} >/dev/null; just build lorem {{seed}} 110 >/dev/null
    pdftocairo -jpeg -jpegopt quality=86 -r 110 build/lorem.pdf site/public/img/page
    just build titles {{seed}} 110 >/dev/null
    pdftocairo -jpeg -jpegopt quality=86 -r 110 build/titles.pdf site/public/img/title
    # Each page twice as fine again, for the home page's viewer (Lightbox.svelte).
    pdftocairo -jpeg -jpegopt quality=86 -r 220 build/lorem.pdf site/public/img/large/page
    pdftocairo -jpeg -jpegopt quality=86 -r 220 build/titles.pdf site/public/img/large/title
    pdftocairo -png -singlefile -r 220 -f 4 -l 4 build/site-bake/base.pdf build/site-bake/text-4-large
    # Page 4 in each colourway of site/src/lib/colourways.json, grown as the
    # mixer grows it, and the first colourway's flora alone beside the guide.
    for i in $(seq 0 $(($(jq length $CW) - 1))); do s=$(jq -r ".[$i].seed" $CW) && w=$(jq -r ".[$i].key" $CW) && texlua tools/preview.lua build/site-bake/spec-4.lua $s 4 build/site-bake/cw-$i.pdf - "fresh, visitors=1, colourway=$w" && pdftocairo -png -singlefile -r 110 build/site-bake/cw-$i.pdf build/site-bake/cw-$i && magick build/site-bake/cw-$i.png site/public/bake/text-4.png -compose multiply -composite -quality 86 site/public/img/colourway-$i.jpg && pdftocairo -png -singlefile -r 220 build/site-bake/cw-$i.pdf build/site-bake/cw-$i-large && magick build/site-bake/cw-$i-large.png build/site-bake/text-4-large.png -compose multiply -composite -quality 86 site/public/img/large/colourway-$i.jpg || exit 1; done
    texlua tools/preview.lua build/site-bake/spec-4.lua $(jq -r ".[0].seed" $CW) 4 build/site-bake/flora-4.pdf - "fresh, noheader, visitors=1, colourway=$(jq -r ".[0].key" $CW)"
    pdftocairo -png -transp -singlefile -r 90 build/site-bake/flora-4.pdf build/site-bake/flora-4
    magick build/site-bake/flora-4.png -gravity west -crop 36%x100%+0+0 +repage site/public/img/flora-margin.png
    just grow lorem {{seed}} 3 20 8
    cp build/grow-lorem-3.mp4 site/public/media/grow.mp4
    cp build/grow-lorem-3.gif site/public/media/grow.gif
    magick -size 1200x630 xc:'#f5f2eb' \( site/public/img/colourway-0.jpg -resize x560 \) -geometry +12+35 -composite \( site/public/img/colourway-1.jpg -resize x560 \) -geometry +402+35 -composite \( site/public/img/colourway-2.jpg -resize x560 \) -geometry +792+35 -composite -quality 86 site/public/img/og.jpg

# The site with hot reload at http://127.0.0.1:5174/ (run site-bake first).
site-dev:
    cd site && npm ci --no-audit --no-fund --silent && npx vite --port 5174 --host 127.0.0.1

# Compares flora's WebGL2 and 2D canvas renderers on one garden at
# http://127.0.0.1:5175/tools/renderers.html (site/tools/renderers.js):
# grow time, each renderer's median draw time and a map of where their
# pictures differ. The form sets the garden; its URL reproduces a run.
renderers:
    cd site && npm ci --no-audit --no-fund --silent && npx vite --port 5175 --host 127.0.0.1

# The same bench in headless Chrome, printed as a table; ARGS as the page's
# form, e.g. `just renderers-bench dpr=1 settings=backdrop=dark`.
renderers-bench *ARGS:
    cd site && npm ci --no-audit --no-fund --silent
    node site/tests/renderers-bench.mjs "$@"

# The garden for other web pages: build/garden/ holds garden.js, its
# worker and the Lua WebAssembly, to serve together (site/src/lib/garden.js).
garden:
    cd site && npm ci --no-audit --no-fund --silent && npx vite build --config vite.garden.config.js --logLevel warn
    @ls -1 build/garden build/garden/assets

# The garden's clock, and its bundle grown in headless Chrome.
test-garden: garden
    node site/tests/garden.mjs
    cd site && node tests/garden-e2e.mjs

# Builds the site and drives it in headless Chrome.
# The four after test-site-light take minutes each, and have jobs of their
# own in .github/workflows/site.yml (site/tests/workflow-test.mjs).
test-site: test-site-light
    node site/tests/pattern-keys.mjs
    node site/tests/e2e.mjs
    node site/tests/margins-e2e.mjs
    node site/tests/margins-late.mjs

# The build and the site's tests that take seconds.
test-site-light:
    cd site && npm ci --no-audit --no-fund --silent && npm run build --silent
    node site/tests/base-sweep.mjs
    cd site && npx vite build --base=/prov/ --outDir ../build/prov-site --emptyOutDir --logLevel warn
    node site/tests/base-sweep.mjs --base /prov/ --dist build/prov-site
    node site/tests/base-sweep-test.mjs
    node site/tests/request-failure-test.mjs
    node site/tests/fetch-read-test.mjs
    node site/tests/serve-test.mjs
    node site/tests/workflow-test.mjs
    node site/tests/pictures.mjs
    node site/tests/publish.mjs
    node site/tests/state-matrix.mjs
    node site/tests/link.mjs
    node site/tests/panel-visibility.mjs

# The push cases of the publish script (site/tests/publish-push.mjs): it
# creates a bare origin of its own and pushes to it. Not part of test-site,
# which pushes nothing.
test-site-push:
    node site/tests/publish-push.mjs

# Publishes the baked site: builds it, checks every address under the base,
# and commits dist/ (with an empty .nojekyll) to gh-pages, locally. PUSH, the
# word push, also pushes gh-pages to origin; without it the recipe says what
# would be pushed. Refuses a dirty worktree, missing baked data, or data baked
# from another version than HEAD (just site-bake stamps it).
site-publish push="":
    tools/site-publish.sh {{ push }}

# Integration tests for the shipout measurer and \floraletters (need
# lualatex).
test-tex:
    mkdir -p build
    lualatex -interaction=nonstopmode -halt-on-error -output-directory=build tests/measure.tex > build/measure.out || (grep -A3 '^!' build/measure.log; exit 1)
    grep -q 'measure: ok' build/measure.log && echo "measure: ok"
    lualatex -interaction=nonstopmode -halt-on-error -output-directory=build tests/letters.tex > build/letters.out || (grep -A3 '^!' build/letters.log; exit 1)
    grep -q 'letters: ok' build/letters.log && echo "letters: ok"
    lualatex -interaction=nonstopmode -halt-on-error -output-directory=build tests/reserve-dimensions.tex > build/reserve-dimensions.out || (grep -A3 '^!' build/reserve-dimensions.log; exit 1)
    echo "reserve-dimensions: ok"
    lualatex -interaction=nonstopmode -halt-on-error -output-directory=build tests/inline.tex > build/inline.out || (grep -A3 '^!' build/inline.log; exit 1)
    echo "inline: ok"
    # The package lowers LaTeX's compression level 9 to 4, and keeps a
    # lower one a document set before loading it.
    for pre in 9:4 1:1; do \
        lualatex -interaction=nonstopmode -halt-on-error -output-directory=build -jobname=compress \
            "\pdfvariable compresslevel=${pre%:*} \documentclass{article}\usepackage{tikzflora}\typeout{compresslevel=\the\pdfvariable compresslevel}\stop" > build/compress.out || exit 1; \
        grep -q "^compresslevel=${pre#*:}$" build/compress.log || { echo "compresslevel ${pre%:*} became $(grep -o 'compresslevel=[0-9]*' build/compress.log), not ${pre#*:}"; exit 1; }; \
    done; echo "compresslevel: ok"
    # The page cache: grown on the first run, reused on the second, only
    # the edited page grown again, its index untouched by a run that uses
    # the same pages (latexmk reruns while it changes), a page dropped once
    # three newer layouts have not used it, and nothing cached with
    # cache=false, whose pages match the cached ones pixel for pixel.
    rm -rf build/cache build/cache-off && mkdir -p build/cache build/cache-off
    c() { lualatex -interaction=nonstopmode -halt-on-error -output-directory=build/cache -jobname=cache "$1\input{tests/cache.tex}" > build/cache/out.txt || exit 1; \
        test "$(grep -c 'grown and cached' build/cache/cache.log)/$(grep -c 'from the cache' build/cache/cache.log)" = "$2" || { echo "cache run $3: grown/found $(grep -c 'grown and cached' build/cache/cache.log)/$(grep -c 'from the cache' build/cache/cache.log), not $2"; exit 1; }; }; \
    c "" 2/0 1; pdftocairo -png -r 72 build/cache/cache.pdf build/cache/first; \
    c "" 0/2 2; pdftocairo -png -r 72 build/cache/cache.pdf build/cache/second; \
    cmp build/cache/first-1.png build/cache/second-1.png && cmp build/cache/first-2.png build/cache/second-2.png || { echo "cached pages differ from grown ones"; exit 1; }; \
    n() { ls build/cache/cache-flora/*.pdf | wc -l | tr -d ' '; }; \
    c "\def\cacheedit{9}" 1/1 3; test "$(n)" = 3 || { echo "edit run left $(n) files, not 3"; exit 1; }; \
    cp build/cache/cache-flora/index.lua build/cache/index-before.lua; \
    c "\def\cacheedit{9}" 0/2 4; \
    cmp -s build/cache/index-before.lua build/cache/cache-flora/index.lua || { echo "a run using the same pages rewrote the cache index"; exit 1; }; \
    c "\def\cacheedit{10}" 1/1 5; test "$(n)" = 4 || { echo "a page used two layouts ago was dropped"; exit 1; }; \
    c "\def\cacheedit{11}" 1/1 6; test "$(n)" = 4 || { echo "a page unused for three layouts was kept ($(n) files)"; exit 1; }; \
    c "\def\cacheedit{9}" 0/2 7; \
    lualatex -interaction=nonstopmode -halt-on-error -output-directory=build/cache-off -jobname=cache "\def\cacheoff{}\input{tests/cache.tex}" > build/cache-off/out.txt || exit 1; \
    test ! -e build/cache-off/cache-flora || { echo "cache=false still cached"; exit 1; }; \
    pdftocairo -png -r 72 build/cache-off/cache.pdf build/cache-off/off; \
    cmp build/cache/first-1.png build/cache-off/off-1.png || { echo "cached page differs from cache=false"; exit 1; }; \
    rm -rf build/cache && mkdir -p build/cache; \
    ! lualatex -interaction=nonstopmode -halt-on-error -output-directory=build/cache -jobname=cache "\def\cachecrash{}\input{tests/cache.tex}" > build/cache/out.txt || { echo "the stopped compile did not stop"; exit 1; }; \
    c "" 1/1 "after a stopped compile"; \
    echo "cache: ok"
    # A --draftmode run writes no PDF, so it grows no flora at all.
    rm -rf build/draft && mkdir -p build/draft
    lualatex --draftmode -interaction=nonstopmode -halt-on-error -output-directory=build/draft -jobname=cache tests/cache.tex > build/draft/out.txt
    ! grep -q 'flora: page' build/draft/cache.log && test ! -e build/draft/cache-flora && echo "draftmode: ok"

# The component tuner for lua/flora/tune.lua at http://127.0.0.1:8766/:
# builds the Svelte app in tuner/ and serves it with the render API.
tuner:
    cd tuner && npm ci --no-audit --no-fund --silent && npm run build --silent
    {{PYTHON}} -I tuner/server.py

# The tuner app with hot reload at http://127.0.0.1:5173/tuner/dist/; it
# forwards renders to a running `just tuner`.
tuner-dev:
    cd tuner && npm run dev

# Drives the built tuner in headless Chrome (tuner/tests/e2e.mjs).
test-tuner:
    cd tuner && npm ci --no-audit --no-fund --silent && npm run build --silent
    FLORA_PYTHON={{PYTHON}} node tuner/tests/e2e.mjs

# The TeX-free preview (tools/preview.lua) must match a real compile pixel
# for pixel once laid under the same page's text.
test-preview seed="3" page="2":
    mkdir -p build/test-preview
    FLORA_SPEC_DIR=build/test-preview lualatex -interaction=nonstopmode -halt-on-error -output-directory=build/test-preview -jobname=base "\def\florapages{0}\input{tex/reference.tex}" > /dev/null
    lualatex -interaction=nonstopmode -halt-on-error -output-directory=build/test-preview -jobname=real "\def\florseed{ {{seed}} }\def\florapages{ {{page}} }\input{tex/reference.tex}" > /dev/null
    texlua tools/preview.lua build/test-preview/spec-{{page}}.lua {{seed}} {{page}} build/test-preview/flora.pdf
    cd build/test-preview && pdftocairo -png -singlefile -r 110 flora.pdf flora && pdftocairo -png -singlefile -r 110 -f {{page}} -l {{page}} base.pdf text && pdftocairo -png -singlefile -r 110 -f {{page}} -l {{page}} real.pdf real
    cd build/test-preview && magick flora.png text.png -compose multiply -composite combo.png && magick compare -metric AE -fuzz 1% combo.png real.png null: 2>diff.txt; d=$(cut -d' ' -f1 diff.txt); echo "preview: $d pixels differ"; test "$d" = "0"