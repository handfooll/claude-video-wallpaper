// Claude video wallpaper. Paste into Claude's DevTools console. Undo: __cvw.off() or restart Claude.
(() => {
  const SRC = "__CVW_SRC__";
  const SCRIM = 0.55; // full-window mode: how much of Claude's own surface colour covers the video (lower = more video)
  window.__cvw?.off();

  const video = document.createElement("video");
  Object.assign(video, { muted: true, loop: true, autoplay: true, playsInline: true });
  video.id = "cvw-video";
  video.setAttribute("aria-hidden", "true");

  // Preferred home: the app's own theme-backdrop slot (present when a theme/mod backdrop is on).
  // The app already keeps panels readable over it. Otherwise: full window + our own translucency.
  const slot = () => document.querySelector("[data-engine-backdrop]");
  const engine = !!slot();
  const style = document.createElement("style");
  style.id = "cvw-style";
  style.textContent = engine
    ? `#cvw-video { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover;
         pointer-events: none; }`
    : `#cvw-video { position: fixed; inset: 0; width: 100vw; height: 100vh; object-fit: cover;
         z-index: -1; pointer-events: none; }
       #cvw-scrim { position: fixed; inset: 0; z-index: -1; pointer-events: none;
         background: color-mix(in srgb, var(--cds-surface-1, #1f1e1d) ${SCRIM * 100}%, transparent); }
       html, body { background: transparent !important; }
       /* approval cards rely on a wide solid slab behind them; give the card its own surface instead */
       div:has(.epitaxy-approval-card)::before { background: transparent !important; }
       .epitaxy-approval-card { background: color-mix(in srgb, var(--cds-surface-1, #1f1e1d) 90%, transparent) !important;
         -webkit-backdrop-filter: blur(14px) !important; backdrop-filter: blur(14px) !important; }`;
  style.textContent += `
    html[data-mode="dark"] #cvw-video { filter: brightness(.75); }`;
  document.head.append(style);

  const play = () => { if (!document.hidden) video.play().catch(() => {}); };
  // one scrim over the video keeps text readable; it follows light/dark through Claude's own colour
  const scrim = document.createElement("div");
  scrim.id = "cvw-scrim";
  const attach = () => {
    if (video.isConnected) return;
    if (engine) slot()?.append(video);
    else document.body.prepend(video, scrim);
    if (video.isConnected) play();
  };

  // Full-window mode: large solid panels become transparent so the video shows through; the
  // scrim above supplies the contrast. Small surfaces (cards, the message box) keep their colour.
  const touched = new Map(); // element -> its original inline background-color
  const tint = () => {
    attach(); // React may re-render the backdrop slot and drop our node
    fade();
    if (engine) return;
    const minArea = innerWidth * innerHeight * 0.04;
    for (const el of document.querySelectorAll("body *")) {
      if (el === video || el === scrim || touched.has(el)) continue;
      if (el.closest('[role="dialog"],[role="menu"],[role="listbox"],[data-radix-popper-content-wrapper]')) continue;
      const r = el.getBoundingClientRect();
      const cs = getComputedStyle(el);
      // big panels, plus wide frosted bars (the title bar): those keep their blur over the video
      const frosted = cs.backdropFilter !== "none" && r.width > innerWidth * 0.3;
      if (r.width * r.height < minArea && !frosted) continue;
      const bg = cs.backgroundColor; // any CSS colour format
      if (bg === "transparent" || /^rgba\(.*,\s*0\)$/.test(bg)) continue;
      touched.set(el, el.style.getPropertyValue("background-color"));
      el.style.setProperty("background-color", "transparent", "important");
    }
  };
  // Fade the conversation out before it slides under the message box (and the title bar), instead
  // of showing through them. shortcut: keyed to Claude's current class names; re-check after updates.
  const masked = new Map(); // scroller -> its original inline mask-image
  const docks = new ResizeObserver(() => schedule());
  const fade = () => {
    for (const panel of document.querySelectorAll(".epitaxy-chat-panel")) {
      const dock = panel.querySelector('[class*="group/approval-dock"]');
      const sc = [...panel.querySelectorAll(".overflow-y-auto")].find(
        (d) => d.clientHeight > 300 && !(dock && d.contains(dock)),
      );
      if (!sc) continue;
      const r = sc.getBoundingClientRect();
      let cut = dock ? dock.getBoundingClientRect().top : r.bottom;
      // an open approval card sits at the bottom of the conversation: never fade its buttons
      const card = [...sc.querySelectorAll(".epitaxy-approval-card")].pop();
      if (card) cut = Math.max(cut, Math.min(r.bottom, card.getBoundingClientRect().bottom + 8));
      const bottom = Math.max(0, r.bottom - cut);
      const top = 45; // title bar height
      const m = `linear-gradient(to bottom, transparent ${top - 15}px, #000 ${top + 25}px, #000 calc(100% - ${bottom + 64}px), transparent calc(100% - ${bottom}px))`;
      if (!masked.has(sc)) masked.set(sc, sc.style.getPropertyValue("mask-image"));
      sc.style.setProperty("mask-image", m);
      sc.style.setProperty("-webkit-mask-image", m);
      if (dock) docks.observe(dock);
    }
  };
  const unfade = () => {
    docks.disconnect();
    for (const [sc, orig] of masked) {
      sc.style.removeProperty("-webkit-mask-image");
      sc.style.removeProperty("mask-image");
      if (orig) sc.style.setProperty("mask-image", orig);
    }
    masked.clear();
  };
  const reset = () => {
    for (const [el, orig] of touched) {
      el.style.removeProperty("background-color");
      if (orig) el.style.setProperty("background-color", orig);
    }
    touched.clear();
  };
  let timer;
  const schedule = () => { clearTimeout(timer); timer = setTimeout(tint, 400); };
  const retheme = () => { reset(); schedule(); };
  const mo = new MutationObserver(schedule);
  mo.observe(document.body, { childList: true, subtree: true });
  const themeMo = new MutationObserver(retheme);
  themeMo.observe(document.documentElement, { attributes: true, attributeFilter: ["class", "data-mode", "data-theme"] });
  const mq = matchMedia("(prefers-color-scheme: dark)");
  mq.addEventListener("change", retheme);
  addEventListener("resize", schedule);
  // Save CPU/GPU: pause while the window is hidden or minimized.
  const onVis = () => (document.hidden ? video.pause() : play());
  document.addEventListener("visibilitychange", onVis);

  // Register the undo handle before any async work, so a second run (or off) always finds it.
  let blobUrl;
  let dead = false;
  const abort = new AbortController();
  window.__cvw = {
    video,
    off() {
      dead = true;
      abort.abort();
      mo.disconnect(); themeMo.disconnect(); clearTimeout(timer);
      mq.removeEventListener("change", retheme);
      removeEventListener("resize", schedule);
      document.removeEventListener("visibilitychange", onVis);
      reset();
      unfade();
      video.pause(); video.removeAttribute("src"); video.load();
      video.remove(); scrim.remove(); style.remove();
      if (blobUrl) URL.revokeObjectURL(blobUrl);
      if (window.__cvw?.video === video) delete window.__cvw;
    },
  };
  tint();

  // Load the video directly; claude.ai's CSP blocks 127.0.0.1 media, so fall back to a blob URL.
  (async () => {
    video.src = SRC;
    const ok = await new Promise((res) => {
      video.addEventListener("canplay", () => res(true), { once: true });
      video.addEventListener("error", () => res(false), { once: true });
      setTimeout(() => res(video.readyState >= 2), 4000);
    });
    if (dead) return;
    if (!ok) {
      try {
        const blob = await (await fetch(SRC, { signal: abort.signal })).blob();
        if (dead) return;
        blobUrl = URL.createObjectURL(blob);
        video.src = blobUrl;
      } catch (e) {
        if (!dead) console.warn("[cvw] could not load video:", e);
        return;
      }
    }
    play();
    console.log("[cvw] wallpaper on. Undo with __cvw.off()");
  })();
})();
