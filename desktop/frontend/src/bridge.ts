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

export async function native<T>(action: string, value?: string, ids?: string[]): Promise<T> {
  if (!webview) throw new Error('Open Barq.exe');
  const id = ++nextId;
  return new Promise<T>((resolve, reject) => {
    pending.set(id, { resolve: (result) => resolve(result as T), reject });
    try { webview.postMessage({ id, action, value, ids }); }
    catch (error) { pending.delete(id); reject(error); }
  });
}
