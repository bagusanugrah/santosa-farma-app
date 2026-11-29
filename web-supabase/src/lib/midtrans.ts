export function loadSnapScript(clientKey: string, isProduction: boolean): Promise<any> {
  return new Promise((resolve, reject) => {
    if (typeof window === 'undefined') return resolve(null);

    const snapScriptUrl = isProduction
      ? 'https://app.midtrans.com/snap/snap.js'
      : 'https://app.sandbox.midtrans.com/snap/snap.js';
    const scriptId = 'midtrans-snap-script';

    const existing = document.getElementById(scriptId) as HTMLScriptElement | null;
    if (existing) {
      const sameEnv = existing.src === snapScriptUrl;
      const sameKey = !clientKey || existing.getAttribute('data-client-key') === clientKey;
      if (sameEnv && sameKey) {
        if ((window as any).snap) {
          return resolve((window as any).snap);
        }
        existing.addEventListener('load', () => resolve((window as any).snap), { once: true });
        existing.addEventListener('error', (e) => reject(e), { once: true });
        return;
      }
      existing.remove();
      try {
        delete (window as any).snap;
      } catch (_) {
        (window as any).snap = undefined;
      }
    }

    const script = document.createElement('script');
    script.id = scriptId;
    script.src = snapScriptUrl;
    if (clientKey) {
      script.setAttribute('data-client-key', clientKey);
    }
    script.async = true;
    script.onload = () => resolve((window as any).snap);
    script.onerror = (e) => {
      script.remove();
      reject(e);
    };
    document.body.appendChild(script);
  });
}
