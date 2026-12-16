// Static asset server for the exported Godot web build.
// The wasm file is stored gzipped (index.wasm.gz) because single site assets
// are limited to 25 MiB. Requests for /index.wasm are decompressed here and
// streamed to the browser as a normal application/wasm response.
export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/index.wasm") {
      const asset = await env.ASSETS.fetch(new Request(new URL("/index.wasm.gz", url), request));
      if (!asset.ok) return asset;
      const stream = asset.body.pipeThrough(new DecompressionStream("gzip"));
      return new Response(stream, {
        status: 200,
        headers: {
          "Content-Type": "application/wasm",
          "Cache-Control": "public, max-age=0, must-revalidate",
        },
      });
    }
    return env.ASSETS.fetch(request);
  },
};
