// Serve this game's document and its engine workers with the headers required for WebAssembly threads.
self.addEventListener("install", event => event.waitUntil(self.skipWaiting()));
self.addEventListener("activate", event => event.waitUntil(self.clients.claim()));
self.addEventListener("fetch", event => {
  const request = event.request;
  if (!request.url.startsWith(self.registration.scope)) return;
  if (request.mode !== "navigate" && request.destination !== "worker") return;
  event.respondWith((async () => {
    const response = await fetch(request);
    if (!response.ok || response.type === "opaqueredirect") return response;
    const headers = new Headers(response.headers);
    headers.set("Cross-Origin-Opener-Policy", "same-origin");
    headers.set("Cross-Origin-Embedder-Policy", "require-corp");
    return new Response(response.body, { status: response.status, statusText: response.statusText, headers });
  })());
});
