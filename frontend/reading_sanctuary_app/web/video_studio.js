'use strict';

const get = (id) => document.getElementById(id);
const canvas = get('preview');
const ctx = canvas.getContext('2d');
const maxAssetBytes = 50 * 1024 * 1024;
const maxPackageBytes = 100 * 1024 * 1024;
const maxScenes = 100;
const dubbingEndpoint = 'http://127.0.0.1:11435';
const minDuration = 0.5;
const maxDuration = 120;
const scenes = [];
const comments = [];
const sounds = { narration: null, music: null };
const editing = Array.from(document.querySelectorAll('button, input, select, textarea'))
  .filter((element) => element.id !== 'stop');
let selected = null;
let audioContext;
let destination;
let operation = null;

function limit(value, min, max, fallback = min) {
  const number = Number(value);
  return Number.isFinite(number) ? Math.min(max, Math.max(min, number)) : fallback;
}

function formatTime(seconds) {
  const whole = Math.floor(seconds);
  return Math.floor(whole / 60) + ':' + String(whole % 60).padStart(2, '0');
}

function totalDuration() {
  return scenes.reduce((sum, scene) => sum + scene.duration, 0);
}

function status(message) {
  get('status').textContent = message;
}

function updateTransport(seconds = 0) {
  get('playhead').textContent = formatTime(seconds) + ' / ' + formatTime(totalDuration());
  get('play').disabled = !!operation || !scenes.length;
  get('export').disabled = !!operation || !scenes.length;
  get('stop').disabled = !operation?.playback;
}

function loading(element, event) {
  return new Promise((resolve, reject) => {
    function cleanup() {
      clearTimeout(timeout);
      element.removeEventListener(event, ready);
      element.removeEventListener('error', failed);
    }
    function ready() { cleanup(); resolve(); }
    function failed() { cleanup(); reject(new Error('The browser could not open this media.')); }
    const timeout = setTimeout(failed, 15000);
    element.addEventListener(event, ready, {once:true});
    element.addEventListener('error', failed, {once:true});
  });
}

async function asset(file, expected) {
  const kind = file.type.split('/')[0];
  if (!expected.includes(kind) || !file.size || file.size > maxAssetBytes) {
    throw new Error('Choose a supported media file under 50 MB.');
  }
  const url = URL.createObjectURL(file);
  const element = kind === 'image' ? new Image() : document.createElement(kind);
  if (kind !== 'image') {
    element.preload = 'auto';
    element.playsInline = true;
  }
  try {
    const ready = loading(element, kind === 'image' ? 'load' : 'loadeddata');
    element.src = url;
    await ready;
    return { file, url, element, kind, gain: null };
  } catch (error) {
    URL.revokeObjectURL(url);
    throw error;
  }
}

function release(item) {
  if (!item) return;
  item.source?.disconnect();
  item.gain?.disconnect();
  item.element.pause?.();
  item.element.removeAttribute('src');
  if (item.kind !== 'image') item.element.load();
  URL.revokeObjectURL(item.url);
}

function textLines(text, maxWidth) {
  const words = text.trim().split(/\s+/);
  const lines = [];
  let line = '';
  for (const word of words) {
    const next = line ? line + ' ' + word : word;
    if (line && ctx.measureText(next).width > maxWidth) {
      lines.push(line);
      line = word;
    } else line = next;
  }
  if (line) lines.push(line);
  return lines;
}

function draw(scene) {
  const gradient = ctx.createLinearGradient(0, 0, canvas.width, canvas.height);
  gradient.addColorStop(0, '#221736');
  gradient.addColorStop(1, '#66469b');
  ctx.fillStyle = gradient;
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  const item = scene?.media;
  if (item && (item.kind === 'image' || item.element.readyState >= 2)) {
    const {element} = item;
    const width = element.naturalWidth || element.videoWidth;
    const height = element.naturalHeight || element.videoHeight;
    if (width && height) {
      const scale = Math.min(canvas.width / width, canvas.height / height);
      ctx.drawImage(element, (canvas.width - width * scale) / 2,
        (canvas.height - height * scale) / 2, width * scale, height * scale);
    }
  }
  const caption = scene ? scene.caption : 'Video Studio';
  if (!caption) return;
  ctx.font = item ? '600 43px system-ui' : '700 65px system-ui';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  const lines = textLines(caption, 1110).slice(0, item ? 3 : 7);
  const gap = item ? 56 : 78;
  const top = item ? 650 - (lines.length - 1) * gap
    : canvas.height / 2 - (lines.length - 1) * gap / 2;
  if (item) {
    ctx.fillStyle = 'rgba(20,12,34,.78)';
    ctx.fillRect(0, top - 38, canvas.width, canvas.height - top + 38);
  }
  ctx.fillStyle = '#fff';
  lines.forEach((line, index) => ctx.fillText(line, canvas.width / 2, top + index * gap, 1110));
}

function drawSelection() {
  const media = selected?.media;
  if (media?.kind === 'video' && Math.abs(media.element.currentTime - selected.start) > .01) {
    const scene = selected;
    media.element.addEventListener('seeked', () => {
      if (!operation?.playback && selected === scene) draw(scene);
    }, {once:true});
    media.element.currentTime = selected.start;
  }
  draw(selected);
}

function node(tag, text, className) {
  const value = document.createElement(tag);
  if (text) value.textContent = text;
  if (className) value.className = className;
  return value;
}

function button(label, action, disabled = false) {
  const result = node('button', label);
  result.type = 'button';
  result.disabled = disabled || !!operation;
  result.addEventListener('click', action);
  return result;
}

function field(label, input, className) {
  const holder = node('label', label, className);
  holder.append(input);
  return holder;
}

function sceneInput(scene, name, type, onChange, settings = {}) {
  const input = node('input');
  input.type = type;
  Object.assign(input, settings);
  input.value = scene[name];
  input.disabled = !!operation;
  input.addEventListener('change', () => {
    onChange(input.value);
    input.value = scene[name];
    render();
  });
  return input;
}

function render() {
  const timeline = get('timeline');
  timeline.replaceChildren();
  let start = 0;
  scenes.forEach((scene, index) => {
    const row = node('li', '', 'scene');
    row.dataset.selected = scene === selected;
    const source = node('div');
    source.append(button(formatTime(start), () => { selected = scene; render(); }));
    source.append(node('small', scene.media?.file.name || 'Title'));
    if (scene.dub) source.append(node('small', 'Dub: ' + scene.dub.file.name.replace(/\.wav$/, '')));
    const caption = sceneInput(scene, 'caption', 'text',
      (value) => { scene.caption = value.slice(0, 300); }, {maxLength:300});
    const duration = sceneInput(scene, 'duration', 'number',
      (value) => {
        const duration = limit(value, minDuration, maxDuration, 4);
        if (scene.duration !== duration) invalidateDub(scene);
        scene.duration = duration;
      },
      {min:minDuration, max:maxDuration, step:.1});
    const startInput = sceneInput(scene, 'start', 'number', (value) => {
      const start = limit(value, 0, Math.max(0, scene.media.element.duration - .1));
      if (scene.start !== start) invalidateDub(scene);
      scene.start = start;
    }, {min:0, step:.1});
    startInput.disabled ||= scene.media?.kind !== 'video';
    const volume = sceneInput(scene, 'volume', 'range',
      (value) => { scene.volume = limit(value, 0, 1); }, {min:0, max:1, step:.05});
    volume.disabled ||= scene.media?.kind !== 'video';
    const actions = node('div', '', 'actions');
    function move(offset) {
      scenes.splice(index + offset, 0, scenes.splice(index, 1)[0]);
      render();
    }
    actions.append(button('↑', () => move(-1), index === 0),
      button('↓', () => move(1), index === scenes.length - 1),
      button('Remove', () => {
        release(scene.media);
        release(scene.dub);
        scenes.splice(index, 1);
        if (selected === scene) selected = scenes[Math.min(index, scenes.length - 1)] || null;
        render();
      }));
    actions.children[0].ariaLabel = 'Move scene earlier';
    actions.children[1].ariaLabel = 'Move scene later';
    row.append(source, field('Caption', caption, 'caption'), field('Length (s)', duration),
      field('Trim from (s)', startInput), field('Clip volume', volume), actions);
    timeline.append(row);
    start += scene.duration;
  });
  get('empty').hidden = scenes.length !== 0;
  get('comments').replaceChildren(...comments.map((comment) =>
    node('li', comment.author + ': ' + comment.text)));
  for (const name of Object.keys(sounds)) {
    get(name + '-name').textContent = sounds[name]?.file.name || '';
    get('remove-' + name).hidden = !sounds[name];
  }
  get('dub-generate').disabled = !!operation || selected?.media?.kind !== 'video' || !get('dub-voice').value;
  get('dub-remove').hidden = !selected?.dub;
  if (!operation?.playback) drawSelection();
  updateTransport();
}

function newScene(media = null, caption = '') {
  if (scenes.length >= maxScenes) throw new Error('A project can have up to 100 scenes.');
  const duration = media?.kind === 'video' ? limit(media.element.duration, minDuration, maxDuration, 4) : 4;
  const scene = { media, caption, duration, start:0, volume:1, dub:null };
  scenes.push(scene);
  selected = scene;
}

async function run(action, playback = false) {
  if (operation) return;
  const task = { playback, stopped:false };
  operation = task;
  editing.forEach((element) => { element.disabled = true; });
  render();
  status('');
  try {
    await action(task);
  } catch (error) {
    status(error?.message || 'Could not complete this action.');
  } finally {
    operation = null;
    editing.forEach((element) => { element.disabled = false; });
    render();
  }
}

function connect(item, gain) {
  if (!item.gain) {
    item.source = audioContext.createMediaElementSource(item.element);
    item.gain = audioContext.createGain();
    item.source.connect(item.gain);
    item.gain.connect(audioContext.destination);
    item.gain.connect(destination);
  }
  item.gain.gain.value = gain;
}

function seekMedia(item, time) {
  if (Math.abs(item.element.currentTime - time) < .01) return Promise.resolve();
  const ready = loading(item.element, 'seeked');
  item.element.currentTime = time;
  return ready;
}

const extensionFor = (mime) => mime.includes('mp4') ? 'mp4' : 'webm';
function filename() {
  return get('title').value.trim().replace(/[^a-z0-9_-]+/gi, '-').slice(0, 80) || 'reading-sanctuary-video';
}

function download(blob, name) {
  const link = node('a');
  link.download = name;
  link.href = URL.createObjectURL(blob);
  document.body.append(link);
  link.click();
  setTimeout(() => { URL.revokeObjectURL(link.href); link.remove(); }, 30000);
}

async function playTimeline(task, record) {
  if (!scenes.length) return;
  if (record && (!window.MediaRecorder || !canvas.captureStream)) {
    throw new Error('Video export is unavailable in this browser. Open the studio in Chrome or Edge.');
  }
  audioContext ??= new AudioContext();
  destination ??= audioContext.createMediaStreamDestination();
  await audioContext.resume();
  const videos = scenes.filter((scene) => scene.media?.kind === 'video');
  const playingSounds = Object.entries(sounds).filter(([, item]) => item);
  let recorder;
  let recording;
  let stream;
  let active;
  try {
    await Promise.all([
      ...videos.map(async (scene) => {
        connect(scene.media, scene.dub ? 0 : scene.volume);
        if (scene.dub) {
          connect(scene.dub, scene.volume);
          await seekMedia(scene.dub, 0);
        }
        await seekMedia(scene.media, scene.start);
      }),
      ...playingSounds.map(async ([name, item]) => {
        connect(item, Number(get(name + '-volume').value));
        await seekMedia(item, 0);
      }),
    ]);
    if (task.stopped) return;
    draw(scenes[0]);
    if (record) {
      status('Exporting in real time. Keep this tab visible.');
      stream = canvas.captureStream(30);
      stream.addTrack(destination.stream.getAudioTracks()[0]);
      const mimeType = ['video/webm;codecs=vp8,opus', 'video/webm', 'video/mp4']
        .find((type) => MediaRecorder.isTypeSupported(type));
      recorder = new MediaRecorder(stream, mimeType ? {mimeType, videoBitsPerSecond:4000000} : {});
      const chunks = [];
      recorder.ondataavailable = (event) => { if (event.data.size) chunks.push(event.data); };
      recording = new Promise((resolve) => {
        recorder.onstop = () => resolve(new Blob(chunks, {type:recorder.mimeType}));
        recorder.onerror = () => { task.stopped = true; task.failed = true; resolve(null); };
      });
      recorder.start(500);
    }
    const onPlaybackError = () => { task.failed = true; task.stopped = true; };
    for (const [, item] of playingSounds) item.element.play().catch(onPlaybackError);
    const total = totalDuration();
    const began = performance.now();
    await new Promise((resolve) => {
      let frameId;
      task.finish = () => {
        cancelAnimationFrame(frameId);
        task.finish = null;
        resolve();
      };
      function frame(now) {
        const elapsed = (now - began) / 1000;
        if (task.stopped || elapsed >= total) return task.finish();
        let start = 0;
        let scene = scenes.at(-1);
        for (const next of scenes) {
          if (elapsed < start + next.duration) { scene = next; break; }
          start += next.duration;
        }
        if (active !== scene) {
          active?.media?.element.pause?.();
          active?.dub?.element.pause();
          active = scene;
          if (scene.media?.kind === 'video') scene.media.element.play().catch(onPlaybackError);
          if (scene.dub) scene.dub.element.play().catch(onPlaybackError);
        }
        draw(scene);
        updateTransport(elapsed);
        frameId = requestAnimationFrame(frame);
      }
      frameId = requestAnimationFrame(frame);
    });
  } finally {
    for (const scene of videos) {
      scene.media.element.pause();
      scene.dub?.element.pause();
    }
    for (const [, item] of playingSounds) item.element.pause();
    if (recorder?.state === 'recording') recorder.stop();
    const blob = recording ? await recording : null;
    stream?.getVideoTracks().forEach((track) => track.stop());
    if (task.failed) throw new Error('The browser could not play or record one of the source files.');
    if (record && !task.stopped && blob?.size) {
      download(blob, filename() + '.' + extensionFor(blob.type));
      status('Video downloaded.');
    } else if (record && task.stopped) status('Export canceled.');
  }
}

function readDataURL(file) {
  const reader = new FileReader();
  return new Promise((resolve, reject) => {
    reader.onload = () => resolve({name:file.name, data:reader.result});
    reader.onerror = () => reject(new Error('Could not save a project media file.'));
    reader.readAsDataURL(file);
  });
}

async function saveProject() {
  const files = [...scenes.flatMap((scene) => [scene.media, scene.dub]), ...Object.values(sounds)].filter(Boolean);
  if (files.reduce((size, item) => size + item.file.size, 0) > maxPackageBytes * .7) {
    throw new Error('Reduce your media size before packaging this project.');
  }
  const pack = {
    version:1, title:get('title').value,
    scenes:await Promise.all(scenes.map(async ({media, caption, duration, start, volume, dub}) =>
            ({
        caption, duration, start, volume,
        media:media ? await readDataURL(media.file) : null,
        dub:dub ? await readDataURL(dub.file) : null,
      }))),
    comments,
    tracks:{},
  };
  for (const [name, item] of Object.entries(sounds)) {
    pack.tracks[name] = { volume:Number(get(name + '-volume').value),
      media:item ? await readDataURL(item.file) : null };
  }
  download(new Blob([JSON.stringify(pack)], {type:'application/json'}), filename() + '.studio.json');
  status('Project saved with media and comments.');
}

async function unpackMedia(record, kinds) {
  if (record == null) return null;
  if (typeof record.name !== 'string' || typeof record.data !== 'string' ||
      !/^data:(image|audio|video)\/[\w.+-]+;base64,/.test(record.data)) {
    throw new Error('The project contains invalid media.');
  }
  const bytes = await (await fetch(record.data)).blob();
  return asset(new File([bytes], record.name.slice(0, 250), {type:bytes.type}), kinds);
}

async function openProject(file) {
  if (file.size > maxPackageBytes) throw new Error('This project is larger than 100 MB.');
  const pack = JSON.parse(await file.text());
  if (pack?.version !== 1 || !Array.isArray(pack.scenes) || pack.scenes.length > maxScenes) {
    throw new Error('Select a Booklynn Studio project file.');
  }
  const nextScenes = [];
  const nextSounds = {};
  try {
    for (const item of pack.scenes) {
      const media = await unpackMedia(item.media, ['image', 'video']);
      nextScenes.push({
        media, dub:null, caption:String(item.caption ?? '').slice(0, 300),
        duration:limit(item.duration, minDuration, maxDuration, 4),
        start:media?.kind === 'video' ? limit(item.start, 0, Math.max(0, media.element.duration - .1)) : 0,
        volume:limit(item.volume, 0, 1, 1),
      });
      if (media?.kind === 'video') nextScenes.at(-1).dub = await unpackMedia(item.dub, ['audio']);
    }
    for (const name of Object.keys(sounds)) {
      nextSounds[name] = await unpackMedia(pack.tracks?.[name]?.media, ['audio']);
    }
  } catch (error) {
    nextScenes.forEach((scene) => { release(scene.media); release(scene.dub); });
    Object.values(nextSounds).forEach(release);
    throw error;
  }
  scenes.forEach((scene) => { release(scene.media); release(scene.dub); });
  scenes.splice(0, scenes.length, ...nextScenes);
  for (const name of Object.keys(sounds)) {
    release(sounds[name]);
    sounds[name] = nextSounds[name];
    get(name + '-volume').value = limit(pack.tracks?.[name]?.volume, 0, 1, name === 'music' ? .25 : 1);
  }
  get('title').value = String(pack.title ?? 'Untitled video').slice(0, 100);
  const entries = Array.isArray(pack.comments) ? pack.comments.slice(0, 500) : [];
  comments.splice(0, comments.length, ...entries.filter((item) => item && typeof item.text === 'string')
    .map((item) => ({author:String(item.author || 'Guest').slice(0, 80), text:item.text.slice(0, 600)})));
  selected = scenes[0] || null;
  status('Project opened.');
}

async function importStock() {
  const url = new URL(get('stock-url').value);
  if (url.protocol !== 'https:') throw new Error('Use an HTTPS link to the media file.');
  const response = await fetch(url, {credentials:'omit', signal:AbortSignal.timeout(20000)});
  if (!response.ok) throw new Error('Could not fetch media from this URL.');
  const size = Number(response.headers.get('content-length'));
  if (size > maxAssetBytes) throw new Error('Choose a media file under 50 MB.');
  const reader = response.body.getReader();
  const chunks = [];
  let bytes = 0;
  try {
    for (;;) {
      const chunk = await reader.read();
      if (chunk.done) break;
      bytes += chunk.value.length;
      if (bytes > maxAssetBytes) throw new Error('Choose a media file under 50 MB.');
      chunks.push(chunk.value);
    }
  } finally {
    await reader.cancel();
  }
  const type = (response.headers.get('content-type') || '').split(';')[0];
  const name = url.pathname.split('/').at(-1) || 'Stock media';
  const file = new File(chunks, name, {type});
  if (get('stock-target').value === 'scene') {
    if (scenes.length >= maxScenes) throw new Error('A project can have up to 100 scenes.');
    newScene(await asset(file, ['image','video']));
  } else {
    const track = await asset(file, ['audio']);
    release(sounds.music);
    sounds.music = track;
  }
  status('Stock media imported.');
}

function invalidateDub(scene) {
  if (!scene.dub) return;
  release(scene.dub);
  scene.dub = null;
  status('Clip timing changed. Generate a new dub for this cut.');
}

async function dubbingRequest(path, options) {
  let response;
  try {
    response = await fetch(dubbingEndpoint + path, options);
  } catch {
    throw new Error('The local dubbing worker is unavailable. Start tools/dubbing_server.py, then reload voices.');
  }
  if (!response.ok) {
    const result = await response.json().catch(() => ({}));
    throw new Error(result.error || 'The local dubbing worker could not complete the request.');
  }
  return response;
}

async function loadDubVoices() {
  const response = await dubbingRequest('/voices', {signal:AbortSignal.timeout(10000)});
  const voices = await response.json();
  const picker = get('dub-voice');
  picker.replaceChildren(new Option('Choose a language or accent', ''));
  for (const [code, name] of Object.entries(voices).sort((a,b) => a[1].localeCompare(b[1]))) {
    picker.add(new Option(name + ' (' + code + ')', code));
  }
  status('Loaded ' + (picker.options.length - 1) + ' local languages and accents.');
}

async function dubSelectedScene() {
  const scene = selected;
  const voice = get('dub-voice').value;
  if (scene?.media?.kind !== 'video' || !voice) return;
  status('Transcribing, translating, and rendering locally. This can take a few minutes.');
  const parameters = new URLSearchParams({
    voice, start:String(scene.start), duration:String(scene.duration),
    matchPitch:get('dub-pitch').checked ? '1' : '0',
  });
  const response = await dubbingRequest('/dub?' + parameters, {
    method:'POST',
    headers:{'Content-Type':'application/octet-stream', 'X-Dub-Request':'1'},
    body:scene.media.file,
    signal:AbortSignal.timeout(480000),
  });
  const blob = await response.blob();
  const track = await asset(new File([blob], voice + '.wav', {type:'audio/wav'}), ['audio']);
  release(scene.dub);
  scene.dub = track;
  status('Dub added to the selected scene. Play the timeline or export the video.');
}

function updateVoiceFields() {
  const mode = get('voice-mode').value;
  get('voice-change-fields').hidden = mode !== 'change';
  get('voice-narration-fields').hidden = mode === 'change';
  get('voice-catalog-fields').hidden = mode !== 'narrate';
  get('voice-clone-fields').hidden = mode !== 'clone';
}

async function connectVoiceStudio() {
  const response = await dubbingRequest('/voice/options', {signal:AbortSignal.timeout(10000)});
  const options = await response.json();
  const catalog = get('voice-catalog');
  catalog.replaceChildren(new Option('Choose a voice', ''));
  for (const [code, name] of Object.entries(options.voices).sort((a,b) => a[1].localeCompare(b[1]))) {
    catalog.add(new Option(name + ' (' + code + ')', code));
  }
  get('voice-clone-mode').disabled = !options.cloning;
  if (!options.cloning && get('voice-mode').value === 'clone') get('voice-mode').value = 'change';
  get('voice-availability').textContent = options.cloning
    ? 'Reference-voice generation is configured on this computer.'
    : 'Cloning requires a configured local F5-TTS checkpoint.';
  updateVoiceFields();
  status('Local voice tools connected.');
}

async function generateVoice() {
  const mode = get('voice-mode').value;
  let path = '/voice/' + mode;
  let contentType = 'application/json';
  let body;
  if (mode === 'change') {
    const source = get('voice-source').files[0];
    if (!source || source.size > maxAssetBytes) throw new Error('Choose a recording under 50 MB.');
    const pitch = get('voice-pitch').value;
    const speed = get('voice-speed').value;
    path += '?' + new URLSearchParams({pitch, speed});
    contentType = 'application/octet-stream';
    body = source;
  } else {
    const text = get('voice-script').value.trim();
    if (!text) throw new Error('Enter a narration script.');
    if (mode === 'clone') {
      const sample = get('voice-reference').files[0];
      const referenceText = get('voice-reference-text').value.trim();
      if (!sample || sample.size > 8 * 1024 * 1024 || !referenceText || !get('voice-authorized').checked) {
        throw new Error('Choose an authorized voice recording under 8 MB and enter its transcript.');
      }
      const encoded = await readDataURL(sample);
      body = JSON.stringify({text, referenceText, authorized:true, reference:encoded.data.split(',')[1]});
    } else {
      const voice = get('voice-catalog').value;
      if (!voice) throw new Error('Connect local voice tools and choose a voice.');
      body = JSON.stringify({text, voice});
    }
  }
  status('Generating your voiceover locally…');
  const response = await dubbingRequest(path, {
    method:'POST',
    headers:{'Content-Type':contentType, 'X-Dub-Request':'1'},
    body,
    signal:AbortSignal.timeout(mode === 'clone' ? 450000 : 90000),
  });
  const rendered = new File([await response.blob()], 'voice-studio-' + mode + '.wav', {type:'audio/wav'});
  const track = await asset(rendered, ['audio']);
  release(sounds.narration);
  sounds.narration = track;
  get('voice-save').hidden = false;
  get('voice-save').onclick = () => download(rendered, rendered.name);
  status('Voiceover added. Play the timeline or download the WAV.');
}

async function storyboard() {
  const prompt = get('prompt').value.trim();
  if (!prompt) return;
  status('Generating scenes with the local model…');
  let response;
  try {
    response = await fetch('http://127.0.0.1:11434/api/chat', {
      method:'POST', headers:{'Content-Type':'application/json'},
      signal:AbortSignal.timeout(90000),
      body:JSON.stringify({
        model:get('model').value.trim(), stream:false, format:'json',
        messages:[
          {role:'system', content:'Return a JSON object with a scenes array of 4 to 6 objects. Each object contains caption (a short scene title of at most 24 words) and duration (seconds, 3 to 15).'},
          {role:'user', content:prompt},
        ],
      }),
    });
  } catch {
    throw new Error('Start Ollama on this computer and allow this site origin in OLLAMA_ORIGINS, then retry.');
  }
  if (!response.ok) throw new Error('Ollama could not generate scenes. Check the model name and allowed origins.');
  const payload = JSON.parse((await response.json()).message.content);
  const ideas = Array.isArray(payload.scenes) ? payload.scenes.slice(0, 8)
    .filter((item) => typeof item?.caption === 'string' && item.caption.trim()) : [];
  if (!ideas.length) throw new Error('The model did not return usable scenes. Try another prompt.');
  if (scenes.length + ideas.length > maxScenes) throw new Error('A project can have up to 100 scenes.');
  for (const idea of ideas) {
    newScene(null, idea.caption.trim().slice(0, 300));
    selected.duration = limit(idea.duration, 3, 15, 6);
  }
  status('Storyboard added to the timeline.');
}

get('add-title').onclick = () => run(async () => newScene(null, 'New title'));
get('add-media').onclick = () => get('media-files').click();
get('media-files').onchange = (event) => {
  const files = Array.from(event.target.files);
  event.target.value = '';
  run(async () => {
    if (scenes.length + files.length > maxScenes) throw new Error('A project can have up to 100 scenes.');
    const loaded = [];
    try {
      for (const file of files) loaded.push(await asset(file, ['image', 'video']));
      loaded.forEach((item) => newScene(item));
    } catch (error) {
      loaded.forEach(release);
      throw error;
    }
  });
};
for (const name of Object.keys(sounds)) get(name).onchange = (event) => {
  const file = event.target.files[0];
  event.target.value = '';
  if (file) run(async () => {
    const next = await asset(file, ['audio']);
    release(sounds[name]);
    sounds[name] = next;
  });
};
get('play').onclick = () => run((task) => playTimeline(task, false), true);
get('export').onclick = () => run((task) => playTimeline(task, true), true);
function stopTimeline() {
  if (!operation?.playback) return;
  operation.stopped = true;
  operation.finish?.();
}
get('stop').onclick = stopTimeline;
for (const name of Object.keys(sounds)) get('remove-' + name).onclick = () => {
  release(sounds[name]);
  sounds[name] = null;
  render();
};
document.addEventListener('visibilitychange', () => {
  if (document.hidden) stopTimeline();
});
get('save-project').onclick = () => run(saveProject);
get('open-project').onclick = () => get('project-file').click();
get('project-file').onchange = (event) => {
  const file = event.target.files[0];
  event.target.value = '';
  if (file) run(() => openProject(file));
};
get('voice-connect').onclick = () => run(connectVoiceStudio);
get('voice-mode').onchange = updateVoiceFields;
get('voice-form').onsubmit = (event) => { event.preventDefault(); run(generateVoice); };
get('dub-voices').onclick = () => run(loadDubVoices);
get('dub-voice').onchange = render;
get('dub-form').onsubmit = (event) => { event.preventDefault(); run(dubSelectedScene); };
get('dub-remove').onclick = () => {
  if (!selected?.dub) return;
  release(selected.dub);
  selected.dub = null;
  status('The clip now uses its original audio.');
  render();
};
get('stock-form').onsubmit = (event) => { event.preventDefault(); run(importStock); };
get('ai-form').onsubmit = (event) => { event.preventDefault(); run(storyboard); };
get('comment-form').onsubmit = (event) => {
  event.preventDefault();
  const text = get('comment-text').value.trim();
  if (!text || operation) return;
  if (comments.length >= 500) { status('This project already has 500 comments.'); return; }
  comments.push({author:get('comment-author').value.trim() || 'Guest', text});
  get('comment-text').value = '';
  render();
};
render();
