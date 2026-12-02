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
    if (url.pathname === '/index.html') {
      return Response.redirect(new URL('/workspace/', request.url), 302);
    }
    const pages = {
      '/': '/site/index.html',
      '/about': '/site/about.html',
      '/contact': '/site/contact.html',
      '/login': '/site/login.html',
      '/register': '/site/register.html',
      '/profile': '/site/profile.html',
    };
    const assetUrl = new URL(request.url);
    if (pages[url.pathname]) {
      assetUrl.pathname = pages[url.pathname];
    } else if (url.pathname === '/workspace' || url.pathname === '/workspace/') {
      assetUrl.pathname = '/index.html';
    } else if (url.pathname.startsWith('/workspace/')) {
      assetUrl.pathname = url.pathname.slice('/workspace'.length) || '/';
    }
    return env.ASSETS.fetch(new Request(assetUrl, request));
  },
};
