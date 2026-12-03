// This compatibility route used to relay client credentials and mutations to
// an external gateway. Fail closed until a scoped FINAL-only contract exists.
export function onRequest({ request }) {
  const headers = {
    "cache-control": "no-store",
    "content-type": "application/json; charset=utf-8",
    "x-content-type-options": "nosniff",
  };
  const body = request.method === "HEAD" ? null : JSON.stringify({
    success: false,
    error: "zhirox_gateway_unavailable",
    message: "ئەم ڕێگایە ناچالاکە و هیچ داواکارییەک نەنێردرا.",
  });
  return new Response(body, { status: 503, headers });
}
