type Reply = { id: number; result?: unknown; error?: string };
type NativeWebView = {
  postMessage: (message: unknown) => void;
  addEventListener: (type: 'message', listener: (event: MessageEvent<Reply>) => void) => void;
};

const webview = (window as Window & { chrome?: { webview?: NativeWebView } }).chrome?.webview;
const pending = new Map<number, { resolve: (value: unknown) => void; reject: (reason: Error) => void }>();
let nextId = 0;

webview?.addEventListener('message', ({ data }) => {
  const request = pending.get(data.id);
  if (!request) return;
  pending.delete(data.id);
  if (data.error) request.reject(new Error(data.error));
  else request.resolve(data.result);
});

// Reads started with the app. The first page that needs one takes it, and later reads go to Windows again.
const ready = new Map<string, { at: number; reply: Promise<unknown> }>();
const changes = /(Set|Apply|Restore|Group|Run|RunMachine|Remove|Repair|Restart|Close)$/;
let running = 0;
const waiting: (() => void)[] = [];
const name = (action: string, value?: string) => action + ':' + (value ?? '');

export function warm(action: string, value?: string): Promise<unknown> {
  const reply = (async () => {
    // Three at a time keeps an older PC responsive while Barq opens.
    if (running >= 3) await new Promise<void>(next => waiting.push(next));
    else running++;
    try { return await send(action, value); }
    finally { const next = waiting.shift(); if (next) next(); else running--; }
  })();
  const key = name(action, value);
  ready.set(key, { at: Infinity, reply });
  reply.then(() => { const entry = ready.get(key); if (entry?.reply === reply) entry.at = Date.now(); }, () => { if (ready.get(key)?.reply === reply) ready.delete(key); });
  return reply;
}

export async function native<T>(action: string, value?: string, ids?: string[]): Promise<T> {
  if (changes.test(action)) ready.clear();
  const key = name(action, value), early = ids ? undefined : ready.get(key);
  if (early) {
    ready.delete(key);
    // A live sample is worth a few seconds, a settings list a few minutes.
    if (Date.now() - early.at < (action === 'resourceSample' ? 8000 : 600000)) return early.reply as Promise<T>;
  }
  return send<T>(action, value, ids);
}

async function send<T>(action: string, value?: string, ids?: string[]): Promise<T> {
  if (!webview) throw new Error('Open Barq.exe');
  const id = ++nextId;
  return new Promise<T>((resolve, reject) => {
    pending.set(id, { resolve: (result) => resolve(result as T), reject });
    try { webview.postMessage({ id, action, value, ids }); }
    catch (error) { pending.delete(id); reject(error); }
  });
}
