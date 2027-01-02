// Runs the exact JavaScript installed in the EPUB WebView. The fixture
// simulates the outer document, a chapter iframe and its native touch bridge.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const dart = fs.readFileSync(path.join(__dirname,
  '../lib/features/reader/application/epub_page_gestures.dart'), 'utf8');
const script = dart.match(/r"""([\s\S]+?)"""/)[1];

function fixture() {
  let clock = 0, nextTimer = 0;
  const timers = new Map(), received = [], hooks = [];
  const target = {closest: () => null};
  const link = {closest: () => true};
  function events() {
    const handlers = new Map();
    return {
      addEventListener(type, fn) {
        if (!handlers.has(type)) handlers.set(type, []);
        handlers.get(type).push(fn);
      },
      dispatch(type, event = {}) {
        for (const fn of handlers.get(type) || []) fn(event);
      },
    };
  }
  function makeDoc(frame = null) {
    const win = {...events(), frameElement: frame};
    const doc = {...events(), defaultView: win, documentElement: {style: {}},
      hasSelection: false,
      getSelection() { return {isCollapsed: !this.hasSelection}; },
      elementFromPoint() { return target; },
      caretRangeFromPoint() { return {startContainer: {nodeType: 3, length: 2}, startOffset: 1}; },
      createRange() {
        return {
          setStart() {}, setEnd() {}, toString: () => 'a',
          getClientRects: () => [{left: 40, right: 50, top: 40, bottom: 50}],
        };
      },
    };
    return doc;
  }
  const top = makeDoc();
  const frame = {getBoundingClientRect: () => ({left: 10, top: 10, right: 310, bottom: 610})};
  const chapter = makeDoc(frame);
  const contents = [{document: chapter}];
  const rendition = {getContents: () => contents,
    hooks: {content: {register: f => hooks.push(f)}}, on() {}};
  const window = top.defaultView;
  window.flutter_inappwebview = {callHandler(name, action) {
    assert.equal(name, 'booklynnPageGesture');
    received.push(action);
  }};
  const context = vm.createContext({
    rendition, document: top, window, innerWidth: 320, innerHeight: 640,
    Date: {now: () => clock},
    console,
    setTimeout(fn, ms) { const id = ++nextTimer; timers.set(id, {fn, at: clock + ms}); return id; },
    clearTimeout(id) { timers.delete(id); },
  });
  function advance(ms) {
    const end = clock + ms;
    while (true) {
      const due = [...timers.entries()].filter(([, t]) => t.at <= end)
        .sort((a, b) => a[1].at - b[1].at)[0];
      if (!due) break;
      clock = due[1].at;
      timers.delete(due[0]);
      due[1].fn();
    }
    clock = end;
  }
  function install() { assert.equal(vm.runInContext(script + '(false)', context), true); }
  function down(doc, x, y, t = target) {
    const touch = {clientX: x, clientY: y, identifier: 1};
    doc.defaultView.dispatch('touchstart', {touches: [touch], target: t});
  }
  function up(doc, x, y, t = target) {
    const touch = {clientX: x, clientY: y, identifier: 1};
    doc.defaultView.dispatch('touchend', {touches: [], changedTouches: [touch], target: t});
  }
  function tap(doc, x, y, t = target) { down(doc, x, y, t); advance(40); up(doc, x, y, t); }
  install();
  return {received, hooks, contents, chapter, top, frame, makeDoc, target, link,
    down, up, tap, advance, install, window};
}

test('one touch on text, blank margin, or outer reading area toggles full screen', () => {
  const f = fixture();
  f.tap(f.chapter, 45, 45);
  f.advance(350);
  f.tap(f.chapter, 120, 120);
  f.advance(350);
  f.tap(f.top, 4, 4);
  f.advance(350);
  assert.deepEqual(f.received, ['single', 'single', 'single']);
});

test('two blank taps emit only one theme change and no single tap', () => {
  const f = fixture();
  f.tap(f.chapter, 120, 120);
  f.advance(100);
  f.tap(f.chapter, 120, 120);
  f.advance(500);
  assert.deepEqual(f.received, ['double']);
});

test('double tap on text, long press, links, and selection leave reader gestures alone', () => {
  const f = fixture();
  f.tap(f.chapter, 45, 45);
  f.advance(80);
  f.tap(f.chapter, 45, 45);
  f.advance(400);
  f.down(f.chapter, 120, 120);
  f.advance(450);
  f.up(f.chapter, 120, 120);
  f.advance(400);
  f.tap(f.chapter, 120, 120, f.link);
  f.advance(400);
  f.chapter.hasSelection = true;
  f.tap(f.chapter, 120, 120);
  f.advance(400);
  assert.deepEqual(f.received, []);
});

test('swipe and scrolling do not toggle reader chrome or theme', () => {
  const f = fixture();
  f.down(f.chapter, 120, 120);
  f.chapter.defaultView.dispatch('touchmove', {touches: [{clientX: 160, clientY: 120, identifier: 1}]});
  f.up(f.chapter, 120, 120);
  f.advance(500);
  f.tap(f.chapter, 120, 120);
  f.chapter.defaultView.dispatch('scroll');
  f.advance(500);
  assert.deepEqual(f.received, []);
});

test('native fallback deduplicates captured touches and handles missing iframe events', () => {
  const f = fixture();
  const bridge = f.window.booklynnGestureFallback;
  // Chapter origin is offset by 10 px in both axes.
  f.down(f.chapter, 120, 120);
  bridge('down', 130 / 320, 130 / 640);
  f.advance(40);
  f.up(f.chapter, 120, 120);
  bridge('up', 130 / 320, 130 / 640);
  f.advance(400);
  assert.deepEqual(f.received, ['single']);
  bridge('down', 130 / 320, 130 / 640);
  f.advance(40);
  bridge('up', 130 / 320, 130 / 640);
  f.advance(100);
  bridge('down', 130 / 320, 130 / 640);
  f.advance(40);
  bridge('up', 130 / 320, 130 / 640);
  f.advance(400);
  assert.deepEqual(f.received, ['single', 'double']);
});

test('new chapters attach once and mouse taps use the same recognizer', () => {
  const f = fixture();
  const doc = f.makeDoc(f.frame);
  f.contents.push({document: doc});
  f.hooks[0]({document: doc});
  f.install();
  const pointer = {pointerType: 'mouse', isPrimary: true, button: 0,
    pointerId: 7, clientX: 150, clientY: 150, target: f.target};
  doc.defaultView.dispatch('pointerdown', pointer);
  f.advance(40);
  doc.defaultView.dispatch('pointerup', pointer);
  f.advance(400);
  assert.deepEqual(f.received, ['single']);
});

test('partial iframe events and native fallback complete one tap without duplicates', () => {
  const f = fixture();
  const bridge = f.window.booklynnGestureFallback;
  const x = 130 / 320, y = 130 / 640;
  f.down(f.chapter, 120, 120);
  f.advance(40);
  bridge('up', x, y);
  // The delayed direct up must not cancel the pending single.
  f.advance(20);
  f.up(f.chapter, 120, 120);
  f.advance(400);
  assert.deepEqual(f.received, ['single']);
  // Missing direct down, but the iframe still sees the up.
  bridge('down', x, y);
  f.advance(40);
  f.up(f.chapter, 120, 120);
  f.advance(400);
  assert.deepEqual(f.received, ['single', 'single']);
});

test('mixed direct/fallback blank double tap does not also change page size', () => {
  const f = fixture();
  const bridge = f.window.booklynnGestureFallback;
  const x = 130 / 320, y = 130 / 640;
  f.down(f.chapter, 120, 120);
  f.advance(40);
  bridge('up', x, y);
  f.advance(100);
  bridge('down', x, y);
  f.advance(40);
  f.up(f.chapter, 120, 120);
  f.advance(400);
  assert.deepEqual(f.received, ['double']);
});

test('a delayed pair of native callbacks does not convert one direct tap into two', () => {
  const f = fixture();
  const bridge = f.window.booklynnGestureFallback;
  f.tap(f.chapter, 120, 120);
  f.advance(20);
  bridge('down', 130 / 320, 130 / 640);
  f.advance(40);
  bridge('up', 130 / 320, 130 / 640);
  f.advance(400);
  assert.deepEqual(f.received, ['single']);
});
