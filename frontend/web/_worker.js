export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === '/api' || url.pathname.startsWith('/api/')) {
      if (!env.BACKEND_ORIGIN) {
        return new Response('The API origin is not configured.', { status: 503 });
      }
      const backend = new URL(env.BACKEND_ORIGIN);
      backend.pathname = url.pathname;
      backend.search = url.search;
      return fetch(new Request(backend, request));
    }
    if (url.pathname === '/workspace' || url.pathname.startsWith('/workspace/')) {
      const appPath = url.pathname.slice('/workspace'.length) || '/';
      return Response.redirect(new URL(`${appPath}${url.search}`, request.url), 301);
    }

    // Flutter routes are client-side paths. Serve the bootstrap document for
    // extensionless routes, while keeping missing files as real 404s.
    const assetUrl = new URL(request.url);
    const lastSegment = url.pathname.split('/').pop() || '';
    // Pages serves index.html at / and redirects explicit /index.html requests.
    if (!lastSegment.includes('.')) assetUrl.pathname = '/';
    return env.ASSETS.fetch(new Request(assetUrl, request));
  },
};
