<script>
  import { onMount } from "svelte";
  import { contentPending } from "./content.js";
  import { url } from "./urls.js";
  import { meta as loadMeta, render, show, px, drawnBy } from "./render.js";
  import { setupLine, jobFromState, documentFor, patternDefaults, patternFromQuery, finishesFor, glintFor, TITLE_PAGES, ARCHES } from "./setup.js";
  import { effectiveState, NUMERIC_FIELDS, numericOk } from "./state.js";
  import { shows } from "./visibility.js";
  import InkPicker from "./InkPicker.svelte";
  import COLOURWAYS from "./colourways.json";
  import { face } from "./ink.js";

  const query = new URLSearchParams(globalThis.location?.search ?? "");
  // What each palette part is called here; the setup line keeps the key.
  const PART_LABEL = {
    hero: "Main flower", blooms: "Blooms", leaves: "Leaves", leaflets: "Leaflets", stems: "Stems",
    sprays: "Sprays", ghost: "Ghost bloom", cartouche: "Cartouche",
  };

  let meta = $state(null);
  let allPages = $state([]);
  let layout = $state(0);
  let seed = $state(COLOURWAYS[0].seed);
  let mix = $state({});
  let ornaments = $state({});
  let palette = $state({});
  let spin = $state(0);
  // Gilt, as \florasetup's gilt, giltenv and giltlook; ?gilt=vector,
  // ?giltenv=mirror and ?giltlook=horizon=0.1,grain=0 open on them.
  let gilt = $state(query.get("gilt") === "vector" ? "vector" : "raster");
  let giltenv = $state(query.get("giltenv") === "mirror" ? "mirror" : "studio");
  let giltlook = $state(Object.fromEntries((query.get("giltlook") ?? "").split(",").map((kv) => kv.split("="))
    .filter(([k, v]) => k && v !== undefined && Number.isFinite(Number(v))).map(([k, v]) => [k.trim(), Number(v)])));
  // What the page is painted over, as \florasetup's backdrop; ?backdrop=dark
  // opens on a dark page.
  let backdrop = $state(query.get("backdrop") === "dark" ? "dark" : "light");
  // Growth, the beamer-floral theme's animation (not the engine's; its
  // growth.md). The preview always shows the finished page.
  let growth = $state({ mode: "off", duration: 8, fps: 20 });
  // The project and the expression: the shape of the panel, not of the page
  // alone. An old link without them is Article, and Geometry when a pattern
  // is named, else Flora.
  let project = $state(["article", "book", "beamer"].includes(query.get("project")) ? query.get("project") : "article");
  let expression = $state(query.get("expression") === "flora" || query.get("expression") === "geometry"
    ? query.get("expression") : (query.get("pattern") ? "geometry" : "flora"));
  // What fills the page in Geometry, as \florasetup's pattern, edge, hero,
  // outer and scale: a pattern or group name, remembered across the
  // expression switch (?pattern=asanoha opens on one; ?edge=, ?hero=,
  // ?outer= and ?scale= on their values). Entering Geometry with none
  // named picks kikko. The keys besides the name are the catalog's
  // pattern_keys, set once it loads.
  let pattern = $state({ name: query.get("pattern") ?? "", roles: {} });
  // The colourway chosen, as state: the inks are not guessed back into one.
  // It starts at the first colourway, whose inks and seed the panel opens
  // on, so the marked button is the page being painted.
  let way = $state(COLOURWAYS[0].key);
  // The perimeter band's keys (layout=perimeter): width on either kind
  // of page, flora form and density on a flora page.
  let band = $state({ width: 12, flora: "vine", density: "dense" });
  // The beamer-floral theme's stage (not the engine's): the decorated
  // side's margin and the text margin, at their standard measures unless
  // changed. The preview bakes those standard measures (specs 23/24).
  let stage = $state({ mode: "off", width: 62.4, margin: 12 });
  // The title lettering of the four title-page layouts (\floraletters).
  let letters = $state({ style: "engraved", arch: 20, ink: "black" });
  let status = $state("Loading the generator…");
  let busy = $state(false);
  // The bar along the sheet's foot: running while the generator loads
  // (`loading`), then how far each grow has got (0 to 1).
  let loading = $state(true);
  let progress = $state(0);
  let copied = $state("");
  let canvas, frame;
  const specs = new Map();
  let timer, again = false;

  const label = (k) => meta?.kinds.find((x) => x[0] === k)?.[1] ?? k;
  const hint = (k) => meta?.kinds.find((x) => x[0] === k)?.[2] ?? "";
  // The mix's kinds in the catalog's groups; density has its own slider.
  let groups = $derived(meta ? meta.catalog.mix.filter((g) => g.group !== "Overall")
    .map((g) => ({ title: g.group, keys: g.kinds.map((k) => k.key) })) : []);
  // The gilt look's keys for the look in use, with their defaults there.
  let lookKeys = $derived(meta ? meta.catalog.gilt.keys.filter((k) => !k.look || k.look === giltenv) : []);
  let pat = $derived(patternDefaults(meta));
  // What each pattern key is called here, in geometric terms: the visible
  // label; the LaTeX key rides in the title.
  const PATTERN_LABELS = {
    edge: "Edge to text", hero: "Hero", outer: "Edge to paper", scale: "Cell size",
    saturation: "Saturation", finish: "Finish", bands: "Bands", ground: "Ground",
    ends: "Line ends", panels: "Panels", starfill: "Star fill", gapfill: "Gap fill",
    alternate: "Alternate stars", glint: "Glint", herogilding: "Hero gilding",
    deviant: "Deviant cells", stray: "Stray cell", lighten: "Lighten", bandwidth: "Band width",
    joint: "Joint", cellcolour: "Cell colour",
  };
  const patternLabel = (k) => PATTERN_LABELS[k] ?? k;
  const keyTitle = (k) => (aboutOf(k) ? `${k} — ${aboutOf(k)}` : k);
  const aboutOf = (k) => meta.catalog.settings.find((x) => x.key === k)?.about;
  let patterns = $derived(meta?.catalog.patterns ?? []);
  // The groups (tags shared by two or more patterns), with their members.
  let patternGroups = $derived.by(() => {
    const by = {};
    // An opt-in pattern is picked by its own name or the symbol group only
    // (patterns.lua), so other groups neither list nor count it.
    for (const p of patterns) for (const t of p.tags) if (!p.opt_in || t === "symbol") (by[t] ??= []).push(p.name);
    return Object.entries(by).filter(([t, m]) => m.length > 1 && !patterns.some((p) => p.name === t)).sort(([a], [b]) => a.localeCompare(b));
  });
  // The values a pattern key offers for the pattern or group chosen: a
  // finish only where every pattern the name can pick takes it (lacquer
  // needs a ground, catalog.patterns[].finishes).
  let offered = $derived.by(() => {
    const out = { ...pat.choices };
    if (out.finish) out.finish = finishesFor(pattern.name, out.finish, meta);
    if (out.glint) out.glint = glintFor(pattern.name, out.glint, meta);
    return out;
  });
  // A finish (or glint) the pattern no longer takes is dropped by the
  // effective state alone (state.js): the choice stays in `pattern` for
  // when the user switches back, unwritten and unpainted meanwhile.
  // The pattern's name as a line of the catalog's title, without its description.
  const shortTitle = (p) => p.title.split(", ")[0];
  // The baked page's project: Article and Book grow on the A4 pages, Beamer
  // on the 16:9 ones; the manifest marks each page with its project.
  let pages = $derived(allPages.filter((p) => project === "beamer" ? (p.project ?? "article") === "beamer" : (p.project ?? "article") !== "beamer"));
  let lettered = $derived(pages.length > 0 && project !== "beamer" && TITLE_PAGES.has(pages[layout].layout));
  // A title page's baked text and layout depend on its lettering's style
  // and arch: one bake of each (just site-bake).
  let curLayout = $derived(pages.length ? pages[layout].layout : "left");
  // The effective state (state.js): the painted layout (the stage
  // counted), the active pattern, and the keys that apply on this page.
  // The line, the job and every shows() answer read it alone; the raw
  // choices above stay as chosen, for when the user switches back.
  let eff = $derived(effectiveState({
    project, expression, layout: curLayout, backdrop, pattern, seed, mix, ornaments,
    palette, spin, gilt, giltenv, giltlook, band, stage, growth, way,
  }, meta));
  // The stage applies to content layouts (the theme stages no title
  // page): their preview is the staged bake (23 right, 24 left) grown as
  // the side layout the stage sets.
  let variant = $derived(pages.length ? (lettered ? `${pages[layout].page}-${letters.style}-${letters.arch}` : eff.staged ? (stage.mode === "right" ? 23 : 24) : `${pages[layout].page}`) : "");
  let letterInk = $derived(meta?.catalog.letters.inks[letters.ink] ?? "#000");
  let line = $derived(meta && pages.length ? setupLine(eff, meta) : "");
  let anyRandom = $derived(eff.randomInk);
  const on = (k) => shows(k, eff.ctx, { patterns: meta?.catalog.patterns });
  // What an untouched pattern role paints: the chosen colourway's role
  // (its :L:share stripped to the ink), or, with no colourway, the ink of
  // the palette part the role derives from (pattern.lua's ROLE_KEYS);
  // band core is the paper and accent gold unless a colourway sets them.
  let wayRoles = $derived(meta ? (meta.catalog?.colourways?.find((c) => c.name === (way === "original" ? "original" : way))?.pattern ?? {}) : {});
  const baseInk = (v) => (typeof v === "string" ? v.split(":")[0] : v);
  const roleInk = (k) => {
    const role = meta?.catalog.pattern_roles.find((r) => r.key === k);
    const fallback = k === "accent" ? "gold" : k === "core" ? "paper" : undefined;
    if (way !== "original") return baseInk(wayRoles[k]) ?? fallback;
    if (role?.part) return baseInk(eff.palette[role.part]);
    return baseInk(wayRoles[k]) ?? fallback;
  };

  onMount(() => contentPending(start()));

  async function start() {
    try {
      const [m, man] = await Promise.all([loadMeta(), fetch(url("bake/manifest.json")).then((r) => r.json())]);
      meta = m;
      allPages = man;
      pattern = patternFromQuery(query, m);
      // A role nobody has picked stands at the colourway's own ("look").
      for (const role of m.catalog.pattern_roles) pattern.roles[role.key] ??= "look";
      // ?pattern= stays only when it names a pattern or a listed group;
      // an unknown one opens on Flora, as it did before Geometry always
      // carried a pattern. Geometry with none named opens on kikko.
      if (pattern.name && !patterns.some((p) => p.name === pattern.name) && !patternGroups.some(([t]) => t === pattern.name)) {
        pattern.name = "";
        expression = "flora";
      } else if (expression === "geometry" && !pattern.name) pattern.name = "kikko";
      mix = Object.fromEntries(m.kinds.map(([k, , , d]) => [k, d]));
      ornaments = Object.fromEntries(m.ornaments.flatMap((s) => s.kinds.map(([k, , d]) => [k, d])));
      // Visitors start on here, so the mixer shows them.
      for (const k of ["bee", "butterfly", "bird", "snail"]) mix[k] = 1;
      palette = { ...Object.fromEntries(m.parts), ...m.colourways[COLOURWAYS[0].key] };
      // ?way=spring opens on that colourway, as its "Use these inks" link
      // asks, and ?layout=wreath on that layout's page.
      const params = new URLSearchParams(location.search);
      const w = COLOURWAYS.findIndex((c) => c.key === params.get("way"));
      const lay = pages.findIndex((p) => p.layout === params.get("layout"));
      // A colourway regrows after its pause, on whatever layout is set by then.
      // ?way= names one (the first included); ?way=original the package's
      // own; without it the panel opens on the first colourway it shows.
      let chose = false;
      // A colourway click resets the roles, but ?way= together with
      // ?patternpalette= asks for both: the link's roles stand.
      const rolesFromLink = { ...pattern.roles };
      if (w >= 0) { useColourway(w); chose = true; }
      else if (params.get("way") === "original") { useColourway(-1); chose = true; }
      // Any other colourway the catalog lists opens too, with its inks;
      // the seed stays the panel's (the seven above carry their own).
      else if (params.get("way") && m.colourways[params.get("way")]) {
        way = params.get("way");
        palette = { ...Object.fromEntries(m.parts), ...m.colourways[way] };
        spin = 0;
        chose = true;
        changed();
      }
      if (chose) pattern.roles = rolesFromLink;
      if (lay >= 0) layout = lay;
      if (!chose) grow();
    } catch (e) {
      status = `The mixer could not start: ${e.message}`;
    }
    loading = false;
  }

  async function spec(p) {
    if (!specs.has(p)) {
      const r = await fetch(url(`bake/spec-${p}.lua`));
      if (!r.ok) throw new Error(`no baked page ${p}`);
      specs.set(p, await r.text());
    }
    return specs.get(p);
  }

  async function grow() {
    if (!meta) return;
    if (busy) { again = true; return; }
    busy = true;
    const pg = pages[layout];
    status = "Growing…";
    progress = 0;
    try {
      const job = { spec: await spec(variant), page: pg.page, px: px(frame.clientWidth), ...jobFromState($state.snapshot(eff), meta) };
      const out = await render(job, (f) => { progress = Math.max(progress, f); });
      await show(out, canvas, frame.clientWidth);
      progress = 1;
      status = `Grown in ${(out.ms / 1000).toFixed(1)} s (${drawnBy(out)})`;
    } catch (e) {
      status = `Something went wrong: ${e.message}`;
    }
    busy = false;
    if (again) { again = false; grow(); }
  }

  function changed() {
    clearTimeout(timer);
    timer = setTimeout(grow, 500);
  }

  // A number field (bounds and wholeness in state.js's NUMERIC_FIELDS,
  // from the theme's and engine's own rules) never puts an invalid
  // entry into the state. While typing, a valid entry applies at once
  // and an invalid one leaves the state alone. Leaving the field (or
  // Enter) with invalid text restores the value the field held when it
  // was focused — not the last valid intermediate digit — in field and
  // state alike, so what the field shows is what the line writes.
  function numFocus(get) {
    return (e) => { e.currentTarget.dataset.origin = String(get()); };
  }
  function numInput(field, apply) {
    return (e) => {
      if (numericOk(field, e.currentTarget.value)) { apply(Number(e.currentTarget.value)); changed(); }
    };
  }
  function numCommit(field, get, apply) {
    return (e) => {
      const el = e.currentTarget;
      if (numericOk(field, el.value)) { apply(Number(el.value)); el.dataset.origin = String(el.value); changed(); }
      else {
        const origin = Number(el.dataset.origin ?? get());
        apply(origin);
        el.value = origin;
        changed();
      }
    };
  }

  // The project keeps every setting but the page: the same layout by name
  // where the new project's pages offer it, else its first page.
  function setProject(k) {
    const name = pages[layout]?.layout;
    project = k;
    const list = allPages.filter((p) => k === "beamer" ? (p.project ?? "article") === "beamer" : (p.project ?? "article") !== "beamer");
    const i = list.findIndex((p) => p.layout === name);
    layout = i >= 0 ? i : 0;
    changed();
  }

  // A colourway's inks and seed on the left-margin page, as baked on the
  // site's opening; i = -1 restores the package's own look.
  function useColourway(i) {
    if (!meta) return;
    const defaults = Object.fromEntries(meta.parts);
    way = i < 0 ? "original" : COLOURWAYS[i].key;
    // A colourway sets every role again: the roles changed by hand go back
    // to the colourway's own.
    pattern.roles = Object.fromEntries(meta.catalog.pattern_roles.map((r) => [r.key, "look"]));
    if (i < 0) {
      palette = defaults;
    } else {
      palette = { ...defaults, ...meta.colourways[way] };
      seed = COLOURWAYS[i].seed;
      layout = Math.max(0, pages.findIndex((p) => p.layout === "left"));
    }
    spin = 0;
    changed();
  }

  // Every part to a random ink, and a new draw of them.
  function randomiseAll() {
    for (const [part] of meta.parts) palette[part] = "random";
    spin += 1;
    changed();
  }

  // New inks for the parts already set to random; the rest stay.
  function spinRandom() {
    spin += 1;
    changed();
  }

  function reroll() {
    seed = Math.floor(Math.random() * 9999) + 1;
    changed();
  }

  // A gilt look key to `v`; at the look's default it is dropped again.
  function setLook(k, v) {
    if (v === k.defaults[giltenv]) delete giltlook[k.key];
    else giltlook[k.key] = v;
    changed();
  }

  // Keys belong to one look, so a new look starts from its own defaults.
  function setEnv(env) {
    giltenv = env;
    giltlook = {};
    changed();
  }

  async function copy(what) {
    const text = what === "document" ? documentFor(line, pages[layout].layout, letters, backdrop === "dark" ? meta.catalog.backdrop.dark : undefined, project) : line;
    await navigator.clipboard.writeText(text);
    copied = what;
    setTimeout(() => (copied = ""), 1600);
  }

  // A colourway shown by the inks of its main parts.
  const swatches = (c) => ["hero", "blooms", "leaves", "sprays"].map((k) => meta.colourways[c.key][k]);
  const swatch = (ink) => (meta?.ramps[ink] ? face(meta.ramps[ink]) : meta?.groupInks[ink] ? face(meta.ramps[meta.groupInks[ink][0]]) : "transparent");
</script>

<div class="mixer">
  <div class="controls">
    <h1>The mixer</h1>
    <p class="note">The package's own Lua, running in your browser on a page
      of the example.</p>
    {#if meta}
      <fieldset class="choices">
        <legend class="sc">Project</legend>
        {#each [["article", "Article"], ["book", "Book"], ["beamer", "Beamer"]] as [k, name]}
          <button type="button" aria-pressed={project === k} onclick={() => setProject(k)}>{name}</button>
        {/each}
      </fieldset>
      <fieldset class="choices">
        <legend class="sc">Expression</legend>
        {#each [["flora", "Flora"], ["geometry", "Geometry"]] as [k, name]}
          <button type="button" aria-pressed={expression === k} onclick={() => { expression = k; if (k === "geometry" && !pattern.name) pattern.name = "kikko"; changed(); }}>{name}</button>
        {/each}
      </fieldset>
      <fieldset class="layouts">
        <legend class="sc">{expression === "geometry" ? "Placement" : "Layout"}</legend>
        {#each pages as p, i}
          <label class:on={layout === i}>
            <input type="radio" name="layout" value={i} checked={layout === i}
              onchange={() => { layout = i; changed(); }}>{p.label}
          </label>
        {/each}
      </fieldset>

      {#if project === "beamer" && !eff.titleLayout}
      <fieldset class="choices">
        <legend class="sc">Stage</legend>
        {#each [["off", "Off"], ["right", "Right"], ["left", "Left"]] as [k, name]}
          <button type="button" aria-pressed={stage.mode === k} onclick={() => { stage.mode = k; changed(); }}>{name}</button>
        {/each}
      </fieldset>
      {#if stage.mode !== "off"}
      <label class="row" title="stage width — The margin on the decorated side (0.39\paperwidth by default)">
        <span>Stage width (mm)</span>
        <input type="number" min={NUMERIC_FIELDS.stageWidth.min} max={NUMERIC_FIELDS.stageWidth.max} step="0.5" value={stage.width} onfocus={numFocus(() => stage.width)} oninput={numInput("stageWidth", (v) => { stage.width = v; })} onchange={numCommit("stageWidth", () => stage.width, (v) => { stage.width = v; })}>
      </label>
      <label class="row" title="stage margin — The text margin on the other side (12mm by default)">
        <span>Stage margin (mm)</span>
        <input type="number" min={NUMERIC_FIELDS.stageMargin.min} max={NUMERIC_FIELDS.stageMargin.max} step="1" value={stage.margin} onfocus={numFocus(() => stage.margin)} oninput={numInput("stageMargin", (v) => { stage.margin = v; })} onchange={numCommit("stageMargin", () => stage.margin, (v) => { stage.margin = v; })}>
      </label>
      <p class="hint">The preview shows the stage at its standard measures (62.4 mm decorated side, 12 mm text margin); other measures apply in your document.</p>
      {/if}
      {/if}

      {#if eff.paintedLayout === "perimeter"}
        {#if on("perimeterwidth")}
        <label class="row" title="perimeterwidth — The width in mm of a perimeter band">
          <span>Perimeter width</span>
          <input type="range" min={NUMERIC_FIELDS.perimeterWidth.min} max={NUMERIC_FIELDS.perimeterWidth.max} step="1" bind:value={band.width} oninput={changed}>
          <output>{band.width}</output>
        </label>
        {/if}
        {#if eff.pageFlora}
        {#if on("perimeterflora")}
        <span class="grouplabel" id="band-flora-h" title="perimeterflora">Band flora</span>
        <div class="choices" role="group" aria-labelledby="band-flora-h">
          {#each ["vine", "pinwheel", "corners"] as v}
            <button type="button" aria-pressed={band.flora === v} onclick={() => { band.flora = v; changed(); }}>{v}</button>
          {/each}
        </div>
        {/if}
        {#if on("perimeterdensity")}
        <span class="grouplabel" id="band-density-h" title="perimeterdensity">Vine density</span>
        <div class="choices" role="group" aria-labelledby="band-density-h">
          {#each ["dense", "open", "sparse"] as v}
            <button type="button" aria-pressed={band.density === v} onclick={() => { band.density = v; changed(); }}>{v}</button>
          {/each}
        </div>
        {/if}
        {/if}
      {/if}

      {#if lettered}
        <h2 class="sc" id="lettering-h">Title lettering</h2>
        <p class="hint">The title is drawn from the font's outlines with
          <code>\floraletters</code>.</p>
        <div class="choices" role="group" aria-labelledby="lettering-h">
          {#each meta.catalog.letters.styles as st}
            <button type="button" title={st.about} aria-pressed={letters.style === st.name}
              onclick={() => { letters.style = st.name; changed(); }}>{st.name}</button>
          {/each}
        </div>
        <div class="choices" role="group" aria-label="Arch">
          {#each ARCHES as [deg, name]}
            <button type="button" aria-pressed={letters.arch === deg}
              onclick={() => { letters.arch = deg; changed(); }}>{name}</button>
          {/each}
        </div>
        <label class="row">
          <span>Ink</span>
          <select bind:value={letters.ink}>
            <option value="black">black</option>
            {#each meta.catalog.inks as ink}<option value={ink}>{ink}</option>{/each}
          </select>
          <i class="chip" style:background={letterInk}></i>
        </label>
      {/if}

      {#if on("colourway")}
      <h2 class="sc" id="colourway-h">Colourway</h2>
      <div class="ways" role="group" aria-labelledby="colourway-h">
        {#each COLOURWAYS as c, i}
          <button type="button" aria-pressed={way === c.key} onclick={() => useColourway(i)}>
            <span class="dots">{#each swatches(c) as ink}<i style:background={swatch(ink)}></i>{/each}</span>
            {c.name}
          </button>
        {/each}
        <button type="button" aria-pressed={way === "original"} onclick={() => useColourway(-1)}>
          <span class="dots original"><i></i><i></i><i></i><i></i></span>
          Original blue
        </button>
        {#if way !== "original" && !COLOURWAYS.some((c) => c.key === way)}
        <p class="hint" data-way-name>Colourway: {way}</p>
        {/if}
      </div>
      <div class="spin">
        {#if eff.randomiseHasEffect}
        <button type="button" class="primary" onclick={randomiseAll}>Randomise all inks</button>
        {/if}
        {#if anyRandom}
        <button type="button" onclick={spinRandom}>Spin random inks</button>
        {/if}
      </div>
      <p class="hint">The shapes stay put; only the inks change.</p>
      {/if}

      {#if expression === "geometry"}
      <details class="pattern" open>
        <summary>Pattern</summary>
        <label class="row">
          <span>Pattern</span>
          <select bind:value={pattern.name} onchange={changed}>
            <optgroup label="Groups">
              {#each patternGroups as [t, m]}<option value={t}>{t.replaceAll("_", " ")} ({m.length})</option>{/each}
            </optgroup>
            <optgroup label="Patterns">
              {#each patterns as p}<option value={p.name} title={p.title}>{shortTitle(p)}</option>{/each}
            </optgroup>
          </select>
        </label>
        <p class="hint">Pick a pattern, or a group to draw one of its patterns per page. Its keys follow below.</p>
        {#if on("seed")}
        <label class="row">
          <span>New pattern</span>
          <input type="number" min={NUMERIC_FIELDS.seed.min} max={NUMERIC_FIELDS.seed.max} step="1" value={seed} onfocus={numFocus(() => seed)} oninput={numInput("seed", (v) => { seed = v; })} onchange={numCommit("seed", () => seed, (v) => { seed = v; })}>
        </label>
        <p class="spin"><button type="button" onclick={reroll}>Reroll pattern</button></p>
        {/if}
        {#if on("density")}
        <label class="row" title={hint("density")}>
          <span>Distance to text</span>
          <input type="range" min="0.2" max="2" step="0.1" bind:value={mix.density} oninput={changed}>
          <output>{mix.density}</output>
        </label>
        {/if}
        {#each pat.keys as k}
          {#if !on(k)}{:else if pat.choices[k]}
            {#if k === "hero"}<p class="hint">Corner motif: one large radial motif at a top corner, which the cells give way to.</p>{/if}
            <span class="grouplabel" id={`pl-${k}`} title={keyTitle(k)}>{patternLabel(k)}</span>
            <div class="choices" role="group" aria-labelledby={`pl-${k}`} data-pattern-key={k}>
              {#each offered[k] as v}
                <button type="button" aria-pressed={(eff.pattern[k] ?? pat.defaults[k]) === v}
                  title={keyTitle(k)} onclick={() => { pattern[k] = v; changed(); }}>{v.replaceAll("_", " ")}</button>
              {/each}
            </div>
          {:else if pat.range[k]}
            <label class="row" title={keyTitle(k)} data-pattern-key={k}>
              <span>{patternLabel(k)}</span>
              <input type="range" min={pat.range[k][0]} max={pat.range[k][1]} step="0.05" bind:value={pattern[k]} oninput={changed}>
              <output>{pattern[k]}</output>
            </label>
          {/if}
        {/each}
      </details>
      {/if}
      {#if on("patternpalette")}
        <h4 title="What paints each part of the pattern">Pattern inks</h4>
        {#each meta.catalog.pattern_roles as role}
          <div class="row">
            <span class="cap">{role.label}</span>
            <InkPicker part={role.key} label={role.label} {meta} isRole lookInk={roleInk(role.key)} bind:value={pattern.roles[role.key]} onchange={changed} />
          </div>
        {/each}
        <p class="hint">A role left alone takes the colourway's own.</p>
      {/if}

      {#if on("palette")}
      <h2 class="sc">Inks</h2>
      {#each meta.parts as [part]}
        <div class="row">
          <span class="cap">{PART_LABEL[part] ?? part}</span>
          <InkPicker {part} label={PART_LABEL[part] ?? part} {meta} bind:value={palette[part]} onchange={changed} />
        </div>
      {/each}
      {/if}

      {#if eff.pageFlora}
      <h2 class="sc">Shapes</h2>
      {#if on("seed")}
      <label class="row">
        <span>Seed</span>
        <input type="number" min={NUMERIC_FIELDS.seed.min} max={NUMERIC_FIELDS.seed.max} step="1" value={seed} onfocus={numFocus(() => seed)} oninput={numInput("seed", (v) => { seed = v; })} onchange={numCommit("seed", () => seed, (v) => { seed = v; })}>
      </label>
      <p class="spin"><button type="button" onclick={reroll}>New shapes</button></p>
      {/if}
      {#if on("density")}
      <label class="row" title={hint("density")}>
        <span>{label("density")}</span>
        <input type="range" min="0.2" max="2" step="0.1" bind:value={mix.density} oninput={changed}>
        <output>{mix.density}</output>
      </label>
      {/if}
      <p class="hint">Weights: 0 none, 1 the usual amount, 2 about double.</p>
      {#if on("mix")}
      {#each groups as g}
        <details>
          <summary>{g.title}</summary>
          {#each g.keys as k}
            <label class="row" title={hint(k)}>
              <span>{label(k)}</span>
              <input type="range" min="0" max="3" step="0.25" bind:value={mix[k]} oninput={changed}>
              <output>{mix[k]}</output>
            </label>
          {/each}
        </details>
      {/each}
      {/if}
      {#if on("ornaments")}
      <details class="ornaments">
        <summary>Ornaments</summary>
        <p class="hint">Each place on the page picks one kind by these weights; 0 never.
          The crest, flourish, tailpiece and corners appear on the title layout;
          flank takes a crest at its foot, and scrollwork a crest and a tailpiece.</p>
        {#each meta.ornaments as s}
          <h4 title={s.desc}>{s.label}</h4>
          {#each s.kinds as [k, name]}
            <label class="row">
              <span>{name}</span>
              <input type="range" min="0" max="5" step="0.5" bind:value={ornaments[k]} oninput={changed}>
              <output>{ornaments[k]}</output>
            </label>
          {/each}
        {/each}
        <p class="hint"><a href={url("ornaments/")}>See every kind on the ornaments page.</a></p>
      </details>
      {/if}
      {/if}
      {#if project === "beamer"}
      <details class="growth">
        <summary id="growth-h">Growth</summary>
        <div class="choices" role="group" aria-labelledby="growth-h">
          {#each [["off", "Off"], ["overlays", "Overlays"], ["timed", "Timed"]] as [k, name]}
            <button type="button" aria-pressed={growth.mode === k} onclick={() => { growth.mode = k; changed(); }}>{name}</button>
          {/each}
        </div>
        {#if growth.mode === "timed"}
        <label class="row">
          <span>Duration (s)</span>
          <input type="number" min={NUMERIC_FIELDS.growthDuration.min} max={NUMERIC_FIELDS.growthDuration.max} step="0.5" value={growth.duration} onfocus={numFocus(() => growth.duration)} oninput={numInput("growthDuration", (v) => { growth.duration = v; })} onchange={numCommit("growthDuration", () => growth.duration, (v) => { growth.duration = v; })}>
        </label>
        <label class="row">
          <span>Frame rate (fps)</span>
          <input type="number" min={NUMERIC_FIELDS.growthFps.min} max={NUMERIC_FIELDS.growthFps.max} step="1" value={growth.fps} onfocus={numFocus(() => growth.fps)} oninput={numInput("growthFps", (v) => { growth.fps = v; })} onchange={numCommit("growthFps", () => growth.fps, (v) => { growth.fps = v; })}>
        </label>
        {/if}
        <p class="hint">Growth is the beamer-floral theme's reveal across overlays;
          the preview shows the finished page.</p>
      </details>
      {/if}
      {#if on("backdrop")}
      <details class="backdrop">
        <summary id="backdrop-h">Backdrop</summary>
        <div class="choices" role="group" aria-labelledby="backdrop-h">
          {#each [["light", "Light paper"], ["dark", "Dark page"]] as [b, name]}
            <button type="button" aria-pressed={backdrop === b} onclick={() => { backdrop = b; changed(); }}>{name}</button>
          {/each}
        </div>
        <p class="hint">On a dark page every ink is painted light, as if lit, over a transparent ground; gold stays gold.</p>
      </details>
      {/if}
      {#if eff.pageFlora}
      {#if on("gilt")}
      <details class="gilt">
        <summary>Gilt</summary>
        <span class="grouplabel" id="gilt-mode-h" title="gilt">Paint</span>
        <div class="choices" role="group" aria-labelledby="gilt-mode-h">
          {#each meta.catalog.gilt.modes as m}
            <button type="button" aria-pressed={gilt === m} onclick={() => { gilt = m; changed(); }}>{m}</button>
          {/each}
        </div>
        <p class="hint">Raster computes the gold per pixel; vector builds it in relief from flat strips.
          The looks below apply to raster gold.</p>
        {#if on("giltenv")}
        <span class="grouplabel" id="gilt-look-h" title="giltenv">Look</span>
        <div class="choices" role="group" aria-labelledby="gilt-look-h">
          {#each meta.catalog.gilt.looks as lk}
            <button type="button" title={lk.about} aria-pressed={giltenv === lk.name}
              disabled={gilt !== "raster"} onclick={() => setEnv(lk.name)}>{lk.label}</button>
          {/each}
        </div>
        {/if}
        {#if on("giltlook")}
        {#each lookKeys as k (k.key)}
          <label class="row" title={k.about}>
            <span>{k.label}</span>
            <input type="range" min={k.min} max={k.max} step={k.step} disabled={gilt !== "raster"}
              value={giltlook[k.key] ?? k.defaults[giltenv]} oninput={(e) => setLook(k, Number(e.currentTarget.value))}>
            <output>{giltlook[k.key] ?? k.defaults[giltenv]}</output>
          </label>
        {/each}
        {/if}
      </details>
      {/if}
      {/if}
      <p class="hint"><a href={url("guide/#g-reference")}>Every setting and value</a> is listed in the guide.</p>
    {/if}
    {#if line}
      <h2 class="sc">LaTeX settings</h2>
      <pre><code>{line}</code></pre>
      <p class="links">
        <button type="button" onclick={() => copy("line")}>{copied === "line" ? "Copied" : "Copy settings"}</button>
        {#if project !== "beamer"}<button type="button" onclick={() => copy("document")}>{copied === "document" ? "Copied" : "Copy complete document"}</button>{/if}
      </p>
      <p class="hint">The document compiles with <code>lualatex</code> beside the unzipped
        <a href={url("tikzflora.zip")} download>tikzflora.zip</a>. Your own text grows its own shapes.</p>
    {/if}
  </div>

  <div class="viewer">
    <div class="sheet paper" bind:this={frame} class:busy class:dark={backdrop === "dark"}
      style={`--ar:${project === "beamer" ? "16 / 9" : "210 / 297"};--arm:${project === "beamer" ? 1.7778 : 0.7071};${backdrop === "dark" && meta ? `background:${meta.catalog.backdrop.dark}` : ""}`}>
      <canvas bind:this={canvas} aria-label="The page's flora"></canvas>
      <div class="bar" class:on={loading || busy} class:loading role="progressbar" aria-label="Growing the page"
        aria-valuemin="0" aria-valuemax="100" aria-valuenow={loading ? undefined : Math.round(progress * 100)}>
        <i style:transform={loading ? undefined : `scaleX(${progress})`}></i>
      </div>
      {#if pages.length}
        <img src={url(`bake/text-${variant}.png`)} alt="The example page's text">
        {#if lettered}
          <div class="letters" aria-hidden="true"
            style={`background:${letterInk};-webkit-mask-image:url(${url(`bake/letters-${variant}.png`)});mask-image:url(${url(`bake/letters-${variant}.png`)})`}></div>
        {/if}
      {/if}
    </div>
    <p class="status" aria-live="polite">{status}</p>
  </div>
</div>

<style>
  /* The controls scroll on their own; the page stays in view. */
  .mixer { display: grid; grid-template-columns: minmax(300px, 410px) minmax(0, 1fr); height: 100%; }
  .controls { overflow-y: auto; overscroll-behavior: contain; padding: 1.5rem 1.5rem 3rem; border-right: 1px solid var(--rule); font-size: 1.05rem; scrollbar-width: thin; scrollbar-color: var(--rule) transparent; }
  h1 { font-size: 2rem; margin: 0 0 .3rem; }
  .note, .hint { color: var(--muted); font-size: .95rem; line-height: 1.45; margin: .2rem 0 .6rem; }
  h2, legend { font-family: var(--body); font-size: 1.08rem; color: var(--rubric); margin: 1.7rem 0 .5rem; padding: 0; }
  legend { margin-top: 0; }
  .row { display: grid; grid-template-columns: 8rem minmax(0, 1fr) 2.4rem; align-items: center; gap: .6rem; min-height: 36px; }
  .row > span { color: var(--muted); }
  output { font-family: var(--mono); font-size: .75rem; text-align: right; }
  input[type="range"] { width: 100%; accent-color: var(--rubric); }
  input[type="number"] { grid-column: 2 / 4; width: 100%; padding: .3rem .45rem; border: 1px solid var(--control); background: transparent; }
  button { border: 1px solid var(--control); background: transparent; padding: .3rem .75rem; cursor: pointer; min-height: 36px; border-radius: 0; }
  button:hover:not(:disabled) { border-color: var(--ink); }
  button:disabled { opacity: .45; cursor: default; }
  button.primary { background: var(--ink); border-color: var(--ink); color: var(--paper); }
  fieldset { border: 0; padding: 0; margin: 1.4rem 0 0; }
  .layouts { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: .35rem; }
  .layouts label { display: flex; align-items: center; justify-content: center; min-height: 36px; border: 1px solid var(--control); cursor: pointer; }
  .layouts label.on { background: var(--ink); border-color: var(--ink); color: var(--paper); }
  .layouts input { position: absolute; opacity: 0; pointer-events: none; }
  .layouts label:has(input:focus-visible) { outline: 2px solid var(--rubric); outline-offset: 2px; }
  .ways { display: grid; grid-template-columns: 1fr 1fr; gap: .35rem; }
  .ways button { display: flex; align-items: center; gap: .5rem; text-align: left; font-size: .98rem; }
  .ways button[aria-pressed="true"] { border-color: var(--ink); box-shadow: inset 0 0 0 1px var(--ink); }
  .dots { display: inline-flex; flex: none; width: 2.6rem; height: 1rem; overflow: hidden; }
  .dots i { flex: 1; }
  .dots.original i:nth-child(1) { background: oklab(0.40 -0.01 -0.19); }
  .dots.original i:nth-child(2) { background: oklab(0.55 -0.04 -0.18); }
  .dots.original i:nth-child(3) { background: oklab(0.62 -0.08 -0.12); }
  .dots.original i:nth-child(4) { background: oklab(0.75 -0.05 -0.09); }
  .spin { display: flex; flex-wrap: wrap; gap: .45rem; margin: .7rem 0 0; }
  details { border-top: 1px solid var(--rule); padding: .35rem 0; }
  details:last-of-type { border-bottom: 1px solid var(--rule); }
  h4 { font-family: var(--body); font-style: italic; font-size: 1rem; margin: .8rem 0 .2rem; }
  summary { cursor: pointer; font-family: var(--display); font-size: 1.15rem; padding: .3rem 0; }
  pre { white-space: pre-wrap; word-break: break-word; margin: .3rem 0 .6rem; font-size: .7rem; }
  .links { display: flex; flex-wrap: wrap; gap: .45rem; align-items: center; }
  .viewer { display: flex; flex-direction: column; align-items: center; justify-content: center; padding: 1.4rem; min-height: 0; overflow: hidden; }
  /* The sheet's width follows the height the viewer offers, its height the
     width: both measures keep the page's proportion in every window. */
  .sheet { position: relative; width: min(100%, calc((100dvh - var(--bar) - 5rem) * var(--arm, 0.7071))); aspect-ratio: var(--ar, 210 / 297); box-shadow: 0 1px 2px oklch(30% 0.02 70 / .12), 0 14px 36px -20px oklch(30% 0.02 70 / .4); }
  .sheet canvas, .sheet img { position: absolute; inset: 0; width: 100%; height: 100%; }
  .sheet img { mix-blend-mode: multiply; }
  /* The title lettering: a baked mask filled with its ink. */
  .sheet .letters { position: absolute; inset: 0; mix-blend-mode: multiply; -webkit-mask-size: 100% 100%; mask-size: 100% 100%; }
  /* On a dark page the baked black text and lettering are turned light. */
  .sheet.dark img { filter: invert(1); mix-blend-mode: screen; }
  .sheet.dark .letters { mix-blend-mode: screen; filter: invert(1) hue-rotate(180deg); }
  .choices { display: flex; flex-wrap: wrap; gap: .35rem; margin: .45rem 0; }
  .grouplabel { display: block; margin-top: .8rem; color: var(--muted); }
  .choices button[aria-pressed="true"] { background: var(--ink); border-color: var(--ink); color: var(--paper); }
  select { grid-column: 2; width: 100%; padding: .3rem .4rem; border: 1px solid var(--control); background: transparent; font: inherit; }
  .chip { width: 1.4rem; height: 1.4rem; justify-self: end; border: 1px solid var(--rule); }
  .sheet.busy canvas { opacity: .45; transition: opacity .3s; }
  /* The grow's progress, along the sheet's foot; it fades once grown. */
  .bar { position: absolute; left: 0; right: 0; bottom: 0; z-index: 1; height: 3px; overflow: hidden; background: oklch(30% 0.02 70 / .08); opacity: 0; transition: opacity .6s .2s; }
  .bar.on { opacity: 1; transition-delay: 0s; }
  .bar i { position: absolute; inset: 0; background: var(--rubric); transform-origin: left; transform: scaleX(0); transition: transform .25s ease-out; }
  .bar.loading i { width: 30%; transform: none; animation: sweep 1.4s ease-in-out infinite; }
  @keyframes sweep { from { translate: -100% 0; } to { translate: 340% 0; } }
  @media (prefers-reduced-motion: reduce) {
    .bar i { transition: none; }
    .bar.loading i { animation: none; width: 100%; opacity: .35; }
  }
  .status { color: var(--muted); font-size: .95rem; font-style: italic; margin: .6rem 0 0; }
  /* Phones: the page scrolls as one, with a small page kept in view. */
  @media (max-width: 860px) {
    .mixer { display: flex; flex-direction: column; height: auto; }
    .viewer { order: -1; position: sticky; top: 0; z-index: 2; height: 36dvh; padding: .5rem; background: var(--paper); border-bottom: 1px solid var(--rule); }
    .sheet { width: min(100%, calc((36dvh - 2.6rem) * var(--arm, 0.7071))); }
    .controls { overflow: visible; border-right: 0; padding-inline: 16px; }
    .row { grid-template-columns: 7rem minmax(0, 1fr) 2.4rem; min-height: 44px; }
    button, .layouts label { min-height: 44px; }
  }
</style>
