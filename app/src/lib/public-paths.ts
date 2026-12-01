/**
 * Paths that must be reachable without a session. The service worker, web
 * manifest, icons, and other files in `public/` are static. Sending them to
 * /login breaks the installed PWA.
 */
export function isPublicAsset(pathname: string): boolean {
  if (
    pathname === '/sw.js' ||
    pathname === '/robots.txt' ||
    pathname === '/manifest.webmanifest' ||
    pathname === '/favicon.ico'
  ) {
    return true;
  }
  if (pathname.startsWith('/icons/')) return true;
  if (pathname.startsWith('/_next/static/') || pathname.startsWith('/_next/image')) return true;
  return /\.(?:svg|png|jpg|jpeg|gif|webp|ico)$/i.test(pathname);
}

/** Pages that render for signed-out visitors. /setup has no member data. */
export function isPublicPage(pathname: string): boolean {
  return (
    pathname === '/login' ||
    pathname.startsWith('/login/') ||
    pathname === '/auth' ||
    pathname.startsWith('/auth/') ||
    pathname === '/setup' ||
    pathname.startsWith('/setup/')
  );
}
