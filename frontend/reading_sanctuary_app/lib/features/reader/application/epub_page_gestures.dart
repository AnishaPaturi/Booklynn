/// A separate EPUB gesture bridge, installed in the outer viewer document
/// and every chapter iframe. Native touch events matter on iOS, where
/// iframe pointer events may be omitted or cancelled by WebKit.
const epubPageGestureScript = r"""(function (continuousScroll) {
  if (typeof rendition === 'undefined' || !rendition) return false;
  if (rendition.booklynnPageGestures) {
    rendition.booklynnPageGestures.refresh();
    return true;
  }

  const installed = new WeakSet();
  let active = null, pending = null, timer = null;
  const lastDirect = {};
  let fallbackCompletion = null;
  const controls = 'a,button,input,select,textarea,audio,video,[role=button],[contenteditable=true],[data-epubcfi],.epubjs-hl,.epubjs-ul';
  const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
  const selected = doc => {
    try { return doc.getSelection()?.isCollapsed === false; }
    catch (_) { return true; }
  };
  const interactive = target => !!target?.closest?.(controls);
  function clearPending() {
    if (timer !== null) clearTimeout(timer);
    timer = null;
    pending = null;
  }
  function emit(action) {
    try {
      // Use the outer WebView bridge, not the chapter iframe's window.
      window.flutter_inappwebview.callHandler('booklynnPageGesture', action);
    } catch (e) { console.warn('Booklynn EPUB gesture delivery:', e); }
  }
  function globalPoint(doc, x, y) {
    const frame = doc === document ? null : doc.defaultView?.frameElement;
    const rect = frame?.getBoundingClientRect();
    return { x: x + (rect?.left ?? 0), y: y + (rect?.top ?? 0) };
  }
  function isBlank(doc, x, y, target) {
    if (interactive(target) || target?.closest?.('img,svg')) return false;
    try {
      const caret = doc.caretRangeFromPoint?.(x, y);
      const pos = caret ? null : doc.caretPositionFromPoint?.(x, y);
      const node = caret?.startContainer ?? pos?.offsetNode;
      if (node?.nodeType !== 3 || !node.length) return true;
      // A caret in a margin may snap to nearby text; check glyph rectangles.
      const offset = caret?.startOffset ?? pos?.offset ?? 0;
      for (const i of [offset - 1, offset]) {
        if (i < 0 || i >= node.length) continue;
        const range = doc.createRange();
        range.setStart(node, i);
        range.setEnd(node, i + 1);
        if (!range.toString().trim()) continue;
        for (const r of range.getClientRects()) {
          if (x >= r.left - 1 && x <= r.right + 1 &&
              y >= r.top - 1 && y <= r.bottom + 1) return false;
        }
      }
      return true;
    } catch (_) { return false; }
  }
  function begin(doc, x, y, id, target) {
    if (interactive(target) || selected(doc)) {
      active = null;
      clearPending();
      return;
    }
    active = { doc, x, y, id, time: Date.now() };
  }
  function move(doc, x, y, id) {
    if (active && active.doc === doc && active.id === id &&
        dist(active, {x, y}) > 12) {
      active = null;
      clearPending();
    }
  }
  function finish(doc, x, y, id, target) {
    const start = active;
    active = null;
    if (!start || start.doc !== doc || start.id !== id ||
        Date.now() - start.time > 380 || dist(start, {x, y}) > 12 ||
        interactive(target) || selected(doc)) {
      clearPending();
      return;
    }
    const point = globalPoint(doc, x, y);
    const blank = isBlank(doc, x, y, target);
    if (pending && Date.now() - pending.time <= 340 &&
        dist(pending.point, point) <= 32) {
      const bothBlank = pending.blank && blank;
      clearPending();
      // Double taps on text belong to native word selection.
      if (bothBlank) emit('double');
      return;
    }
    if (pending) {
      const previous = pending;
      clearPending();
      if (!selected(previous.doc)) emit('single');
    }
    pending = { doc, point, blank, time: Date.now() };
    timer = setTimeout(() => {
      const previous = pending;
      clearPending();
      if (previous && !selected(previous.doc)) emit('single');
    }, 340);
  }
  function finishDirect(doc, x, y, id, target) {
    // iOS can deliver the down and up through different routes. A partial
    // native event pair must still complete exactly one physical tap.
    if (!active && fallbackCompletion &&
        Date.now() - fallbackCompletion.time < 220 &&
        dist(fallbackCompletion.point, globalPoint(doc, x, y)) < 36) {
      return;
    }
    finish(doc, x, y, active?.id === 'fallback' ? 'fallback' : id, target);
  }
  function cancel() { active = null; clearPending(); }
  function recordDirect(phase, doc, x, y) {
    lastDirect[phase] = { point: globalPoint(doc, x, y), time: Date.now() };
  }
  function attach(doc) {
    if (!doc?.defaultView || installed.has(doc)) return;
    installed.add(doc);
    const win = doc.defaultView;
    const options = { capture: true, passive: true };
    if (doc.documentElement) {
      doc.documentElement.style.touchAction = continuousScroll
        ? 'pan-y pinch-zoom' : 'manipulation';
    }
    // Capture at the window before epub.js document handlers can consume it.
    win.addEventListener('touchstart', e => {
      if (e.touches.length !== 1) { cancel(); return; }
      const t = e.touches[0];
      recordDirect('down', doc, t.clientX, t.clientY);
      begin(doc, t.clientX, t.clientY, t.identifier, e.target);
    }, options);
    win.addEventListener('touchmove', e => {
      if (e.touches.length !== 1) { cancel(); return; }
      const t = e.touches[0];
      move(doc, t.clientX, t.clientY, active?.id === 'fallback' ? 'fallback' : t.identifier);
    }, options);
    win.addEventListener('touchend', e => {
      if (e.touches.length || e.changedTouches.length !== 1) {
        cancel(); return;
      }
      const t = e.changedTouches[0];
      recordDirect('up', doc, t.clientX, t.clientY);
      finishDirect(doc, t.clientX, t.clientY, t.identifier, e.target);
    }, options);
    win.addEventListener('touchcancel', cancel, options);
    win.addEventListener('pointerdown', e => {
      if (e.pointerType === 'touch') return;
      if (!e.isPrimary || e.button !== 0) { cancel(); return; }
      recordDirect('down', doc, e.clientX, e.clientY);
      begin(doc, e.clientX, e.clientY, e.pointerId, e.target);
    }, options);
    win.addEventListener('pointermove', e => {
      if (e.pointerType !== 'touch') move(doc, e.clientX, e.clientY, active?.id === 'fallback' ? 'fallback' : e.pointerId);
    }, options);
    win.addEventListener('pointerup', e => {
      if (e.pointerType === 'touch') return;
      recordDirect('up', doc, e.clientX, e.clientY);
      finishDirect(doc, e.clientX, e.clientY, e.pointerId, e.target);
    }, options);
    win.addEventListener('pointercancel', e => {
      if (e.pointerType !== 'touch') cancel();
    }, options);
    win.addEventListener('scroll', cancel, options);
    doc.addEventListener('selectionchange', () => {
      if (selected(doc)) cancel();
    }, options);
  }
  function refresh() {
    attach(document);
    for (const contents of rendition.getContents()) attach(contents.document);
  }

  // The package exposes normalized native touch callbacks. Forward them
  // only if the direct event was not observed, to cover iOS iframe gaps.
  window.booklynnGestureFallback = function(phase, nx, ny) {
    const point = {x: nx * innerWidth, y: ny * innerHeight};
    if (!Number.isFinite(point.x) || !Number.isFinite(point.y)) return;
    const direct = lastDirect[phase];
    // Suppress a matching delivery only for the same active gesture. A
    // new tap can legitimately arrive less than 220ms after the last one.
    const recentDirectEnd = lastDirect.up && direct &&
        lastDirect.up.time >= direct.time &&
        Date.now() - lastDirect.up.time < 80;
    if (direct && Date.now() - direct.time < 220 &&
        dist(direct.point, point) < 36 &&
        (phase === 'down' ? !!active || recentDirectEnd : !active)) {
      delete lastDirect[phase];
      return;
    }
    let doc = document, x = point.x, y = point.y;
    for (const contents of rendition.getContents()) {
      const candidate = contents.document;
      const rect = candidate?.defaultView?.frameElement?.getBoundingClientRect();
      if (rect && x >= rect.left && x <= rect.right && y >= rect.top && y <= rect.bottom) {
        doc = candidate;
        x -= rect.left;
        y -= rect.top;
        break;
      }
    }
    const target = doc.elementFromPoint(x, y);
    if (phase === 'down') {
      if (active) return;
      begin(doc, x, y, 'fallback', target);
    } else if (phase === 'up' && active) {
      fallbackCompletion = {point, time: Date.now()};
      delete lastDirect.down;
      finish(doc, x, y, active.id, target);
    }
  };
  rendition.hooks.content.register(contents => attach(contents.document));
  rendition.on('rendered', refresh);
  refresh();
  rendition.booklynnPageGestures = {refresh};
  return true;
})""";
