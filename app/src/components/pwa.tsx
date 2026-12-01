'use client';

import { useEffect, useSyncExternalStore } from 'react';

/**
 * Phase 9 PWA glue:
 *  - Registers /sw.js once per session.
 *  - Renders a persistent offline banner whenever connectivity drops.
 * The floating "Install app" banners were removed at the family's request;
 * installation still works via the browser's own UI (Chrome address-bar icon,
 * iOS Share → Add to Home Screen) because the manifest remains in place.
 * No secrets or data are stored here; caching policy lives in sw.js.
 */

function subscribeOnline(onStoreChange: () => void) {
  window.addEventListener('online', onStoreChange);
  window.addEventListener('offline', onStoreChange);
  return () => {
    window.removeEventListener('online', onStoreChange);
    window.removeEventListener('offline', onStoreChange);
  };
}

function onlineSnapshot() {
  return navigator.onLine;
}

function onlineServerSnapshot() {
  return true;
}

export function useOnline(): boolean {
  return useSyncExternalStore(subscribeOnline, onlineSnapshot, onlineServerSnapshot);
}

export function PwaClient() {
  const online = useOnline();

  useEffect(() => {
    if ('serviceWorker' in navigator) {
      navigator.serviceWorker.register('/sw.js').catch(() => {
        /* SW failure must never break the app */
      });
    }
  }, []);

  return (
    <>
      {!online && (
        <div
          role="status"
          className="fixed top-0 inset-x-0 z-50 bg-amber-600 text-white text-center text-xs font-semibold py-1.5 shadow"
        >
          You are offline — browsing cached pages only. Payments and posts will be blocked until you reconnect.
        </div>
      )}
    </>
  );
}
