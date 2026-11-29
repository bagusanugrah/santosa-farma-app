function waitForSnapPayReady(timeoutMs = 4000): Promise<any> {
  return new Promise((resolve, reject) => {
    const start = Date.now();

    const check = () => {
      const snap = (window as any).snap;
      if (snap && typeof snap.pay === 'function') {
        // Give mobile JS runtime one short settle tick before calling snap.pay()
        setTimeout(() => resolve((window as any).snap), 120);
        return;
      }
      if (Date.now() - start >= timeoutMs) {
        reject(new Error('Midtrans Snap script loaded but window.snap.pay is unavailable.'));
        return;
      }
      setTimeout(check, 50);
    };

    check();
  });
}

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
        if ((window as any).snap && typeof (window as any).snap.pay === 'function') {
          return resolve((window as any).snap);
        }
        existing.addEventListener(
          'load',
          () => {
            waitForSnapPayReady().then(resolve).catch(reject);
          },
          { once: true }
        );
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
    script.onload = () => {
      waitForSnapPayReady().then(resolve).catch(reject);
    };
    script.onerror = (e) => {
      script.remove();
      reject(e);
    };
    document.body.appendChild(script);
  });
}
