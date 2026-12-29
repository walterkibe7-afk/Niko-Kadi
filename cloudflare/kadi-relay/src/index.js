export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (url.pathname === "/health") {
      return Response.json({
        ok: true,
        service: "kadi-relay",
        r2: Boolean(env["KADI-DATA"]),
        apiKeyConfigured: Boolean(env.API_KEY),
      });
    }

    return new Response("Kadi relay Worker is running.\n", {
      status: 200,
      headers: { "content-type": "text/plain; charset=utf-8" },
    });
  },
};
