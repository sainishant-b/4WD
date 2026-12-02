// Exports the Godot project (the parent folder) with its "Web" preset and
// installs the result into public/ for the Devvit web view. Then writes the
// circuits' shapes into src/client/tracks.ts for the post's start screen.
//
// Godot's own index.html is thrown away: it boots the engine from an inline
// <script>, which Reddit's CSP blocks. Only the engine settings are lifted out
// of it, into public/godot-config.js; public/game.html + src/client/game.ts
// are the replacement shell.
//
// The Web preset's engine is fourwd's own slimmer build (tools/build-engine.mjs;
// this script stops if it is missing). It (index.wasm, ~24 MB) is also written
// gzipped as index.wasm.gz (~6 MB): Devvit uploads web-view files as they are,
// so this is the only way to be sure players download the small one. game.ts unzips it in the browser
// and keeps it in the Cache API under ENGINE_VERSION (a hash of the build), so
// a returning player downloads nothing. The raw index.wasm stays as the
// fallback for browsers without DecompressionStream.
//
// Godot's audio worklet is patched to ask the main thread for audio in batches
// (see ASK_IN_BATCHES below: the mixer there only ever mixes silence here),
// and its index.js so a looping sound loops without a gap (LOOP_NATIVELY) and
// a sound's volume glides to a new level instead of jumping (GLIDE).
//
// Usage: node tools/export-godot.mjs
//   GODOT=<path to a Godot 4 editor binary> overrides the lookup below.
//
// Godot 4.7 on Windows can finish an export and then never exit (seen
// 2026-11-22, on older commits too: it prints its exit warnings and hangs), so
// each Godot run here is watched: once its output is all there it gets a grace
// period, then that Godot (and only it) is stopped and the script carries on.

import { spawn, spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { constants as zlib, gzipSync } from 'node:zlib';

const root = fileURLToPath(new URL('..', import.meta.url));
const project = join(root, '..');
const exportDir = join(root, '.export');
const publicDir = join(root, 'public');

/** Engine files the web view needs; everything else in the export is unused. */
const ENGINE_FILES = [
  'index.js',
  'index.wasm',
  'index.pck',
  'index.audio.worklet.js',
  'index.audio.position.worklet.js',
];

function findGodot() {
  if (process.env.GODOT) return process.env.GODOT;

  // The official Windows zip unpacks to a folder holding
  // Godot_v4.x-stable_win64.exe and a _console.exe twin; prefer the console
  // build so export errors reach this terminal.
  const downloads = join(homedir(), 'Downloads');
  const found = [];
  const visit = (dir, depth) => {
    for (const name of readdirSync(dir)) {
      const path = join(dir, name);
      const isDir = statSync(path, { throwIfNoEntry: false })?.isDirectory() ?? false;
      if (isDir && depth > 0 && /^Godot_v4/i.test(name)) visit(path, depth - 1);
      else if (!isDir && /^Godot_v4.*\.exe$/i.test(name)) found.push(path);
    }
  };
  if (existsSync(downloads)) visit(downloads, 1);
  found.sort((a, b) => Number(/_console\.exe$/i.test(b)) - Number(/_console\.exe$/i.test(a)));
  return found[0] ?? 'godot';
}

const godot = findGodot();
console.log(`Godot: ${godot}`);

/**
 * Runs Godot with `args` and waits for it to exit. If `finished()` has been
 * true for `graceMs` and Godot is still running, its process tree is stopped
 * and the run counts as a success (see the note at the top).
 */
function runGodot(args, finished, graceMs = 20_000) {
  return new Promise((resolve, reject) => {
    const child = spawn(godot, args, { stdio: 'inherit' });
    let finishedAt = 0;
    let stopped = false;
    const watch = setInterval(() => {
      if (!finished()) return;
      finishedAt ||= Date.now();
      if (stopped || Date.now() - finishedAt < graceMs) return;
      stopped = true;
      console.warn('Godot finished its work but has not exited; stopping it.');
      if (process.platform === 'win32') {
        spawnSync('taskkill', ['/PID', String(child.pid), '/T', '/F'], { stdio: 'ignore' });
      } else {
        child.kill('SIGKILL');
      }
    }, 1000);
    child.on('error', (error) => {
      clearInterval(watch);
      reject(error);
    });
    child.on('exit', (code, signal) => {
      clearInterval(watch);
      if (code === 0 || stopped) resolve();
      else reject(new Error(`Godot exited with ${code ?? signal}`));
    });
  });
}

// The Web preset's release template is fourwd's own slimmer engine
// (tools/build-engine.mjs), named in export_presets.cfg. It is a build output
// kept out of git, so say how to make it rather than let Godot fail vaguely.
const presets = readFileSync(join(project, 'export_presets.cfg'), 'utf8');
const webOptions = presets.slice(presets.indexOf('name="Web"'));
const template = /custom_template\/release="([^"]*)"/.exec(webOptions)?.[1] ?? '';
if (template.startsWith('res://') && !existsSync(join(project, template.slice('res://'.length)))) {
  throw new Error(
    `The Web preset's engine ${template} is missing. Build it with \`npm run build:engine\` ` +
      '(README "A slimmer engine"), or clear custom_template/release to export with Godot\'s own.',
  );
}
console.log(`Engine: ${template || "Godot's official web template"}`);

rmSync(exportDir, { recursive: true, force: true });
mkdirSync(exportDir, { recursive: true });

await runGodot(
  ['--headless', '--path', project, '--export-release', 'Web', join(exportDir, 'index.html')],
  () => ['index.html', ...ENGINE_FILES].every((file) => existsSync(join(exportDir, file))),
);

for (const file of ENGINE_FILES) {
  const from = join(exportDir, file);
  if (!existsSync(from)) throw new Error(`Godot export did not produce ${file}`);
  copyFileSync(from, join(publicDir, file));
}

// Godot's audio mixer, in a build without threads, runs on the page's main
// thread: the audio worklet asks it for more after every 128 frames it plays
// (~375 times a second), and each ask is a message, a call into the engine and
// a copy back (2026-11-30, the user: frame drops on phones; it was ~9% of a
// throttled main thread). Every sound in this game is a WAV played as a Web
// Audio sample (Godot's default on the web), which the mixer skips, so all it
// ever mixes is silence. The worklet is patched to ask in batches of half its
// buffer: about 8x fewer round trips, and an answer that comes late can only
// drop silence. It must match exactly; a Godot update that changes the
// worklet stops the export here, to be looked at again.
const WORKLET = 'index.audio.worklet.js';
const ASK_EVERY_QUANTUM = /if \(!this\.threads\) \{\s*this\.port\.postMessage\(\{ 'cmd': 'read', 'data': chunk \}\);\s*\}/;
const ASK_IN_BATCHES =
  "if (!this.threads) { // fourwd: asks in batches (reddit/tools/export-godot.mjs)\n" +
  '\t\t\t\t\tthis.unasked = (this.unasked || 0) + chunk;\n' +
  '\t\t\t\t\tif (this.unasked >= this.output.buffer.length >> 1) {\n' +
  "\t\t\t\t\t\tthis.port.postMessage({ 'cmd': 'read', 'data': this.unasked });\n" +
  '\t\t\t\t\t\tthis.unasked = 0;\n' +
  '\t\t\t\t\t}\n' +
  '\t\t\t\t}';
const worklet = readFileSync(join(publicDir, WORKLET), 'utf8');
if (!ASK_EVERY_QUANTUM.test(worklet)) {
  throw new Error(`${WORKLET} has changed since this script was written: re-check its batching patch.`);
}
writeFileSync(join(publicDir, WORKLET), worklet.replace(ASK_EVERY_QUANTUM, ASK_IN_BATCHES));

// Godot's web samples (every sound here) don't use Web Audio's own looping: a
// looping sample plays to its end, then the page's main thread hears "ended"
// and starts a new copy from the top. Each time round that leaves a gap, as
// long as the main thread takes to notice (2026-12-01, the user: the engine
// "break[s] every second"; its loops are ~1 s), and the new copy plays at
// the normal pitch until the game next changes it. Patched so a forward
// loop sets the source's own `loop` (the whole buffer, from the top, as
// Godot's restart did; seamless, on the audio thread) and every new source
// takes the current pitch. Same exact-match rule as the worklet's patch.
const ENGINE_JS = 'index.js';
const NEW_SOURCE = 'this._source.buffer=this.getSample().getAudioBuffer();';
const SYNC_RATE = '_syncPlaybackRate(){';
const RESTART_AT_END = 'case"forward":case"backward":self.restart();break;';
// It also loops only from the sound's `loop_begin` (Web Audio's `loopStart`):
// a web build makes each sound's browser buffer by running it through Godot's
// resampler from silence (audio_driver_web.cpp register_sample), so its first
// few samples come out wrong, and looping from the very start repeated them,
// a click every time round (2026-12-02, the user: "static clicking" in the
// engine). Our looping sounds start with a lead-in for that (PRE_ROLL in
// tools/generate_sfx.py). A loop must run to the sound's last sample: the loop
// is the buffer's last (loop_end - loop_begin) / loop_end of its length,
// rounded to whole samples (Godot cuts the buffer to whole samples itself).
const LOOP_NATIVELY =
  '/* fourwd: loops natively (reddit/tools/export-godot.mjs) */' +
  '_loopNatively(){const sample=this.getSample();if(sample.loopMode==="forward"){this._source.loop=true;' +
  'const buffer=this._source.buffer;if(buffer!=null&&sample.loopBegin>0&&sample.loopEnd>sample.loopBegin){' +
  'const period=Math.round(buffer.length*(sample.loopEnd-sample.loopBegin)/sample.loopEnd);' +
  'if(period>0&&period<buffer.length){this._source.loopStart=(buffer.length-period)/buffer.sampleRate;' +
  'this._source.loopEnd=buffer.length/buffer.sampleRate}}}this._syncPlaybackRate()}';
const engineJs = readFileSync(join(publicDir, ENGINE_JS), 'utf8');
const occurrences = (text, part) => text.split(part).length - 1;
if (
  occurrences(engineJs, NEW_SOURCE) !== 2 ||
  occurrences(engineJs, SYNC_RATE) !== 1 ||
  occurrences(engineJs, RESTART_AT_END) !== 1
) {
  throw new Error(`${ENGINE_JS} has changed since this script was written: re-check its sample-looping patch.`);
}

// Godot's web samples take every volume change as an instant jump of the
// browser's gain (SampleNodeBus.setVolume sets each channel's `gain.value`),
// where Godot's own mixer ramps it. The engine's loops change volume nearly
// every frame while it revs (the rev, the load and the crossfade between
// loops), so those jumps came out as a zipper of tiny clicks over the engine
// (2026-12-02, the user: "static clicking noise with the car engine noise").
// Patched so a sample's first volume is set at once (it starts at its own
// level) and every later one glides there (`setTargetAtTime`, 12 ms). Same
// exact-match rule as the patches above.
const SET_VOLUME = 'setVolume(volume){if(volume.length!==GodotAudio.MAX_VOLUME_CHANNELS)';
const SET_GAIN = /this\._(l|r|sl|sr|c|lfe)\.gain\.value=(volume\[GodotAudio\.GodotChannel\.CHANNEL_(?:L|R|SL|SR|C|LFE)\]\?\?0)/g;
const GLIDE =
  '/* fourwd: volume glides (reddit/tools/export-godot.mjs) */' +
  '_fwsGlide(param,value){if(!param.fwsSet){param.fwsSet=true;param.value=value;return}' +
  'const now=GodotAudio.ctx.currentTime;param.cancelScheduledValues(now);param.setTargetAtTime(value,now,0.012)}';
if (occurrences(engineJs, SET_VOLUME) !== 1 || (engineJs.match(SET_GAIN) ?? []).length !== 6) {
  throw new Error(`${ENGINE_JS} has changed since this script was written: re-check its volume-glide patch.`);
}
writeFileSync(
  join(publicDir, ENGINE_JS),
  engineJs
    .replaceAll(NEW_SOURCE, `${NEW_SOURCE}this._loopNatively();`)
    .replace(SYNC_RATE, `${LOOP_NATIVELY}${SYNC_RATE}`)
    .replace(SET_VOLUME, `${GLIDE}${SET_VOLUME}`)
    .replace(SET_GAIN, 'this._fwsGlide(this._$1.gain,$2)'),
);

const html = readFileSync(join(exportDir, 'index.html'), 'utf8');
const config = /const GODOT_CONFIG = (\{.*\});/.exec(html)?.[1];
if (!config) throw new Error('GODOT_CONFIG not found in the exported index.html');
if (/const GODOT_THREADS_ENABLED = true/.test(html)) {
  throw new Error('The Web preset has thread support on; Reddit web views cannot run threaded builds.');
}
// The engine gzipped (see the top of this file), and the names of the
// browser's two caches: one for the engine (changes only with the Godot
// version), one for the game (changes with every build), so on one web address
// a new build of the game does not make players download the 6 MB engine
// again. (On Reddit each upload gets a new web address and so empty caches
// anyway: see engine-files.ts.)
const wasm = readFileSync(join(publicDir, 'index.wasm'));
writeFileSync(
  join(publicDir, 'index.wasm.gz'),
  gzipSync(wasm, { level: zlib.Z_BEST_COMPRESSION, memLevel: 9 }),
);
const hashOf = (bytes) => createHash('sha256').update(bytes).digest('hex').slice(0, 16);
const engineVersion = hashOf(wasm);
const gameVersion = hashOf(readFileSync(join(publicDir, 'index.pck')));

writeFileSync(
  join(publicDir, 'godot-config.js'),
  '// Generated by tools/export-godot.mjs. Do not edit.\n' +
    `const GODOT_CONFIG = ${config};\n` +
    '// Name the browser caches of index.wasm.gz and of index.pck (src/client/engine-files.ts).\n' +
    `const ENGINE_VERSION = ${JSON.stringify(engineVersion)};\n` +
    `const GAME_VERSION = ${JSON.stringify(gameVersion)};\n`,
);

for (const file of [...ENGINE_FILES, 'index.wasm.gz', 'godot-config.js']) {
  const megabytes = statSync(join(publicDir, file)).size / 1_048_576;
  console.log(`  public/${file}  ${megabytes.toFixed(2)} MB`);
}

// The circuits' shapes for the post's start screen, straight from the game, so
// the splash's track picture always matches the road (src/client/tracks.ts).
const tracksFile = join(root, 'src', 'client', 'tracks.ts');
const shapesFrom = Date.now();
await runGodot(
  ['--headless', '--path', project, '-s', join(root, 'tools', 'track-shapes.gd'), '--', tracksFile],
  () => (statSync(tracksFile, { throwIfNoEntry: false })?.mtimeMs ?? 0) >= shapesFrom,
  5_000,
);
