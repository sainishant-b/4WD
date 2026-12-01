// Serves the Godot engine's two big downloads (index.wasm and index.pck) to its
// loader in index.js faster than the plain files would:
//
// - index.wasm comes from index.wasm.gz (about 6 MB instead of 24 MB) and is
//   unzipped in the browser as it arrives, so the engine still compiles while
//   it downloads and the loading bar (which counts unzipped bytes against the
//   sizes in GODOT_CONFIG) still fills.
// - Both files are kept in the Cache API, so a player who comes back for
//   tomorrow's circuit starts without downloading them again. Each has its own
//   cache, named by a hash of that file alone: the engine (index.wasm.gz) only
//   changes with the Godot version, so a new build of the game downloads just
//   index.pck again (~1 MB), not the engine (~6 MB). Older caches are deleted.
//   That only holds on one web address (e.g. `npm run local`): Reddit serves
//   each app version from its own (`<app>-<sub>-<version>-webview.devvit.net`),
//   whose storage starts empty, so there the first start of every new version
//   downloads both, and the old version's caches stay behind on its address.
//
// Godot's loader fetches both files with the global fetch, so this wraps
// window.fetch for exactly those two names. Whatever fails (no
// DecompressionStream, storage blocked in the web view, a failed download)
// falls back to the plain file, which is what the loader would have fetched
// anyway.

const CACHE_PREFIX = 'fws-engine-';      // + the engine's hash: holds index.wasm.gz
const GAME_CACHE_PREFIX = 'fws-game-';   // + the game's hash: holds index.pck
const WASM = 'index.wasm';
const WASM_GZ = 'index.wasm.gz';
const PCK = 'index.pck';

type Chunk = Uint8Array<ArrayBuffer>;
type Bytes = ReadableStream<Chunk>;

/**
 * `engineVersion` names the cache of index.wasm.gz (a hash of the engine),
 * `gameVersion` the cache of index.pck (a hash of the game's files).
 */
export function serveEngineFiles(engineVersion: string, gameVersion: string = engineVersion): void {
  const plainFetch = window.fetch.bind(window);
  const cacheNames: Record<string, string> = {
    [WASM_GZ]: CACHE_PREFIX + engineVersion,
    [PCK]: GAME_CACHE_PREFIX + gameVersion,
  };
  const opened = new Map<string, Promise<Cache | null>>();

  /** The cache that keeps `path`. */
  function openCache(path: string): Promise<Cache | null> {
    const name = cacheNames[path] ?? CACHE_PREFIX + engineVersion;
    let promise = opened.get(name);
    if (!promise) {
      promise = (async () => {
        try {
          return await caches.open(name);
        } catch {
          return null;   // no Cache API here (or storage is blocked): download every time
        }
      })();
      opened.set(name, promise);
    }
    return promise;
  }

  /** `path` from its cache, else from the network (and then cached). */
  async function cachedFetch(path: string): Promise<Response> {
    const cache = await openCache(path);
    if (cache) {
      try {
        const hit = await cache.match(path);
        if (hit) {
          console.info(`[engine] ${path} from the cache`);
          return hit;
        }
      } catch {
        // A broken cache is just a miss.
      }
    }
    const response = await plainFetch(path);
    if (cache && response.ok) {
      // Stored once the whole body has arrived; an interrupted download stores nothing.
      cache.put(path, response.clone()).catch(() => undefined);
    }
    return response;
  }

  /** Forgets a cached file that turned out to be broken, so the next start downloads it. */
  function forget(path: string): void {
    void openCache(path).then((cache) => cache?.delete(path)).catch(() => undefined);
  }

  async function fetchWasm(): Promise<Response> {
    let zipped: Response;
    try {
      zipped = await cachedFetch(WASM_GZ);
    } catch {
      return plainFetch(WASM);
    }
    if (!zipped.ok || !zipped.body) return plainFetch(WASM);
    const body = await unzipIfNeeded(zipped.body, () => forget(WASM_GZ));
    // instantiateStreaming insists on this type; the loader copies these headers.
    return new Response(body, { headers: { 'Content-Type': 'application/wasm' } });
  }

  void dropOtherVersions(Object.values(cacheNames));

  const canUnzip = typeof DecompressionStream === 'function';
  window.fetch = (input, init) => {
    if (init === undefined && input === WASM && canUnzip) return fetchWasm();
    if (init === undefined && input === PCK) return cachedFetch(PCK);
    return plainFetch(input, init);
  };
}

/**
 * The body unzipped if it starts with the gzip signature, else unchanged (in
 * case a server already undid the gzip on the way). `onError` runs if the
 * unzip fails partway, e.g. on a damaged cached copy.
 */
async function unzipIfNeeded(body: Bytes, onError: () => void): Promise<Bytes> {
  const reader = body.getReader();
  const first = await reader.read();
  const head = first.value;
  const whole: Bytes = new ReadableStream<Chunk>({
    start(controller) {
      if (head) controller.enqueue(head);
      if (first.done) controller.close();
    },
    async pull(controller) {
      const { done, value } = await reader.read();
      if (done) controller.close();
      else controller.enqueue(value);
    },
    cancel(reason) {
      return reader.cancel(reason);
    },
  });
  const gzipped = head !== undefined && head[0] === 0x1f && head[1] === 0x8b;
  return gzipped ? watchErrors(whole.pipeThrough(new DecompressionStream('gzip')), onError) : whole;
}

/** Passes `stream` through, calling `onError` if reading it fails. */
function watchErrors(stream: Bytes, onError: () => void): Bytes {
  const reader = stream.getReader();
  return new ReadableStream<Chunk>({
    async pull(controller) {
      try {
        const { done, value } = await reader.read();
        if (done) controller.close();
        else controller.enqueue(value);
      } catch (error) {
        onError();
        controller.error(error);
      }
    },
    cancel(reason) {
      return reader.cancel(reason);
    },
  });
}

/** Deletes the caches older builds left (an engine one holds ~6 MB). */
async function dropOtherVersions(keep: readonly string[]): Promise<void> {
  try {
    for (const name of await caches.keys()) {
      const ours = name.startsWith(CACHE_PREFIX) || name.startsWith(GAME_CACHE_PREFIX);
      if (ours && !keep.includes(name)) await caches.delete(name);
    }
  } catch {
    // No Cache API: nothing was stored.
  }
}
