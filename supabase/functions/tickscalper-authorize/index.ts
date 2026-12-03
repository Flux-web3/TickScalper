// Decommissioned by product decision on 2026-12-03.
// TickScalper licensing is offline and file-based. This endpoint performs no DB access.
Deno.serve(() => new Response("REMOTE_AUTH_DISABLED_LOCAL_LICENSE_ONLY", {
  status: 410,
  headers: {
    "Content-Type": "text/plain; charset=utf-8",
    "Cache-Control": "no-store",
  },
}));
