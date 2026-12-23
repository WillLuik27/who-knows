// Tells Apple to forget the "Sign in with Apple" link when someone deletes their account.
// Needs these secrets: APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_BUNDLE_ID, APPLE_PRIVATE_KEY (the .p8 file's text).
const b64 = (b: Uint8Array | string) => btoa(typeof b === "string" ? b : String.fromCharCode(...b)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const reply = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });

async function clientSecret(team: string, kid: string, bundle: string, pem: string) {
  const der = Uint8Array.from(atob(pem.replace(/-----[^-]+-----|\\n|\s/g, "")), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const now = Math.floor(Date.now() / 1000);
  const head = b64(JSON.stringify({ alg: "ES256", kid })) + "." + b64(JSON.stringify({ iss: team, iat: now, exp: now + 300, aud: "https://appleid.apple.com", sub: bundle }));
  const sig = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(head));
  return head + "." + b64(new Uint8Array(sig));
}

Deno.serve(async (req) => {
  const [team, kid, bundle, pem] = ["APPLE_TEAM_ID", "APPLE_KEY_ID", "APPLE_BUNDLE_ID", "APPLE_PRIVATE_KEY"].map((k) => Deno.env.get(k) ?? "");
  // Only for people who are signed in. Checked here because the gateway's own check doesn't know the newer signing keys.
  const who = await fetch(Deno.env.get("SUPABASE_URL") + "/auth/v1/user", { headers: { apikey: req.headers.get("apikey") ?? "", authorization: req.headers.get("authorization") ?? "" } }).catch(() => null);
  if (!who?.ok) return reply({ revoked: false, why: "sign in" }, 401);
  const { code } = await req.json().catch(() => ({}));
  if (!team || !kid || !bundle || !pem) return reply({ revoked: false, why: "not set up" });
  if (typeof code !== "string" || !code) return reply({ revoked: false, why: "no code" }, 400);
  try {
    const secret = await clientSecret(team, kid, bundle, pem);
    const post = (path: string, extra: Record<string, string>) =>
      fetch("https://appleid.apple.com/auth/" + path, { method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" }, body: new URLSearchParams({ client_id: bundle, client_secret: secret, ...extra }) });
    const got = await (await post("token", { code, grant_type: "authorization_code" })).json();
    if (!got.refresh_token) return reply({ revoked: false, why: got.error ?? "no token" }, 502);
    const done = await post("revoke", { token: got.refresh_token, token_type_hint: "refresh_token" });
    return reply({ revoked: done.ok }, done.ok ? 200 : 502);
  } catch {
    return reply({ revoked: false, why: "failed" }, 500);
  }
});
