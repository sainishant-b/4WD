// Builds fourwd's own Godot web engine (a Web export template) without the
// parts of Godot the game never uses, so the post downloads, compiles and
// starts less code (2026-12-01, the user: "the loading time has increased
// again"; Reddit gives every app version a new web address, so each upload
// is a first open with nothing cached).
//
// Everything that draws, sounds or simulates is Godot's own unchanged code,
// built exactly as Godot's official web templates are (Emscripten 4.0.20,
// `production=yes`, release, no threads; godotengine/build-containers
// Dockerfile.web and godot-build-scripts build-web/build.sh for 4.7), so the
// frames, resolution and look stay the same. What goes:
//   - 3D (`disable_3d`): nodes, physics, navigation, XR. The game is 2D.
//   - 2D navigation (`disable_navigation_2d`): nothing finds paths.
//   - The advanced GUI nodes (`disable_advanced_gui`): Tree, TextEdit,
//     RichTextLabel, PopupMenu, OptionButton, SpinBox, colour picker, file
//     dialog, graph and split containers. No screen uses one; it only stops
//     registering them (LineEdit's own menu code stays), so nothing else changes.
//   - Every engine module except the ones listed in KEEP below: video,
//     Ogg/MP3 audio (every sound is a WAV), JPEG/TGA/BMP/HDR/KTX/DDS/Basis
//     textures, regex, noise, TLS, WebSockets/WebRTC/UPnP, visual shaders,
//     MSDF fonts (ours are not), glTF/CSG/grid maps.
// If a script or scene ever uses something left out, it fails to load in the
// browser only (the editor has everything): add it back here and rebuild.
//
// Needs (not in the repo; README "A slimmer engine"):
//   - Godot 4.7-stable's source: FWS_GODOT_SRC, default ~/fourwd-engine/godot
//   - Emscripten 4.0.20 (emsdk): FWS_EMSDK, default ~/fourwd-engine/emsdk
//   - SCons for Python 3 (`py -m pip install --user scons`)
// Writes reddit/engine/web_nothreads_release.zip (git-ignored), which the Web
// preset in export_presets.cfg names as its release template; then run
// `npm run export:godot` as usual.
//
// Usage: node tools/build-engine.mjs [extra scons args, e.g. -j8]

import { spawnSync } from 'node:child_process';
import { copyFileSync, existsSync, mkdirSync, readdirSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { delimiter, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const source = process.env.FWS_GODOT_SRC ?? join(homedir(), 'fourwd-engine', 'godot');
const emsdk = process.env.FWS_EMSDK ?? join(homedir(), 'fourwd-engine', 'emsdk');
const output = join(root, 'engine', 'web_nothreads_release.zip');

/** The engine modules the game needs; every other module is left out. */
const KEEP = {
  gdscript: 'every script',
  freetype: 'the fonts',
  text_server_adv: "the fonts' shaping and kerning, as the official engine draws them",
  svg: "HudStyle.icon(): the line icons are SVG, rasterised at run time",
  webp: 'imported textures (Godot stores lossless imports as WebP)',
  godot_physics_2d: 'the car, walls and gates',
  multiplayer: 'Car.tscn / game.gd: MultiplayerSynchronizer (the hidden multiplayer)',
  enet: 'net.gd: ENetMultiplayerPeer (the hidden multiplayer)',
};

const OPTIONS = [
  // As Godot's official web release templates are built:
  'platform=web',
  'target=template_release',
  'threads=no',
  'production=yes',
  // Left out:
  'disable_3d=yes',
  'disable_navigation_2d=yes',
  'disable_advanced_gui=yes',
  'modules_enabled_by_default=no',
  ...Object.keys(KEEP).map((module) => `module_${module}_enabled=yes`),
];

for (const [what, path] of [
  ['Godot 4.7-stable source (FWS_GODOT_SRC)', join(source, 'SConstruct')],
  ['an activated emsdk with Emscripten 4.0.20 (FWS_EMSDK)', join(emsdk, '.emscripten')],
]) {
  if (!existsSync(path)) throw new Error(`Missing ${what}: ${path}`);
}

// What emsdk_env sets, set here: its script picks its output syntax from the
// calling shell and prints bash syntax under Git Bash, which cmd cannot use.
const exe = process.platform === 'win32' ? '.exe' : '';
const emsdkPython = readdirSync(join(emsdk, 'python'), { withFileTypes: true })
  .filter((entry) => entry.isDirectory())
  .map((entry) => join(emsdk, 'python', entry.name, process.platform === 'win32' ? 'python.exe' : join('bin', 'python3')))
  .find((path) => existsSync(path));
const env = {
  ...process.env,
  EMSDK: emsdk,
  EM_CONFIG: join(emsdk, '.emscripten'),
  ...(emsdkPython ? { EMSDK_PYTHON: emsdkPython } : {}),
  PATH: [emsdk, join(emsdk, 'upstream', 'emscripten'), process.env.PATH ?? process.env.Path ?? ''].join(delimiter),
};
delete env.Path;   // Windows: one PATH only
delete env.PYTHONHOME;
delete env.PYTHONPATH;

const args = [...OPTIONS, ...process.argv.slice(2)];
console.log(`Building in ${source}:\n  scons ${args.join(' ')}`);
const started = Date.now();
// SCons from the Python it was installed for (`py` on Windows), not emsdk's.
const [python, ...pythonArgs] = process.platform === 'win32' ? ['py', '-3'] : ['python3'];
const result = spawnSync(python, [...pythonArgs, '-m', 'SCons', ...args], { cwd: source, stdio: 'inherit', env });
if (result.error) throw result.error;
if (result.status !== 0) throw new Error(`scons failed (${result.status ?? result.signal})`);

const built = join(source, 'bin', 'godot.web.template_release.wasm32.nothreads.zip');
mkdirSync(join(root, 'engine'), { recursive: true });
copyFileSync(built, output);
const minutes = ((Date.now() - started) / 60_000).toFixed(1);
console.log(`Built in ${minutes} min: ${output} (${(statSync(output).size / 1_048_576).toFixed(2)} MB)`);
