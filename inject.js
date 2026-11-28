// Claude video wallpaper. Paste into Claude's DevTools console. Undo: __cvw.off() or restart Claude.
(() => {
  const SRC = "__CVW_SRC__";
  const OPACITY = { light: 0.62, dark: 0.55 }; // how solid panels stay: lower = more video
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
       html, body { background: transparent !important; }`;
  style.textContent += `
    html[data-mode="dark"] #cvw-video { filter: brightness(.75); }`;
  document.head.append(style);

  const play = () => { if (!document.hidden) video.play().catch(() => {}); };
  const attach = () => {
    if (video.isConnected) return;
    if (engine) slot()?.append(video);
    else document.body.prepend(video);
    if (video.isConnected) play();
  };

  // Make opaque surfaces translucent (only without a theme slot). Any element covering a big
  // area with a solid background gets the same color at reduced alpha. Re-run on DOM/theme change.
  const touched = new Set();
  const isDark = () => {
    const m = document.documentElement.dataset.mode;
    return m === "dark" || ((!m || m === "system") && matchMedia("(prefers-color-scheme: dark)").matches);
  };
  const tint = () => {
    attach(); // React may re-render the backdrop slot and drop our node
    if (engine) return;
    const minArea = innerWidth * innerHeight * 0.04;
    const a = isDark() ? OPACITY.dark : OPACITY.light;
    for (const el of document.querySelectorAll("body *")) {
      if (el === video) continue;
      const r = el.getBoundingClientRect();
      if (r.width * r.height < minArea) continue;
      if (el.dataset.cvwRgb === undefined) {
        const bg = getComputedStyle(el).backgroundColor;
        const m = bg.match(/rgba?\(([\d.]+),\s*([\d.]+),\s*([\d.]+)(?:,\s*([\d.]+))?\)/);
        if (!m || (m[4] !== undefined && +m[4] < 0.5)) continue;
        el.dataset.cvwOrig = el.style.backgroundColor;
        el.dataset.cvwRgb = `${m[1]},${m[2]},${m[3]}`;
      }
      el.style.setProperty("background-color", `rgba(${el.dataset.cvwRgb},${a})`, "important");
      touched.add(el);
    }
  };
  const reset = () => {
    for (const el of touched) {
      el.style.removeProperty("background-color");
      if (el.dataset.cvwOrig) el.style.backgroundColor = el.dataset.cvwOrig;
      delete el.dataset.cvwOrig;
      delete el.dataset.cvwRgb;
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
      video.pause(); video.removeAttribute("src"); video.load();
      video.remove(); style.remove();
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
