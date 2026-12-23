// Sends waiting notifications through Apple. It takes no input: it only empties the queue that the database fills,
// so it is safe to leave callable without a sign-in.
// Secrets: APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_BUNDLE_ID, APPLE_PRIVATE_KEY (a key with Apple Push Notifications turned on).
import postgres from "npm:postgres@3.4.5";

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { max: 1, prepare: false });
const [team, kid, bundle, pem] = ["APPLE_TEAM_ID", "APPLE_KEY_ID", "APPLE_BUNDLE_ID", "APPLE_PRIVATE_KEY"].map((k) => Deno.env.get(k) ?? "");
const b64 = (b: Uint8Array | string) => btoa(typeof b === "string" ? b : String.fromCharCode(...b)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const reply = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });

let pass = "", passAt = 0; // Apple wants the same token reused for 20 to 60 minutes
async function bearer() {
  if (pass && Date.now() - passAt < 40 * 60_000) return pass;
  const der = Uint8Array.from(atob(pem.replace(/-----[^-]+-----|\\n|\s/g, "")), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const head = b64(JSON.stringify({ alg: "ES256", kid })) + "." + b64(JSON.stringify({ iss: team, iat: Math.floor(Date.now() / 1000) }));
  const sig = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(head));
  passAt = Date.now();
  return pass = head + "." + b64(new Uint8Array(sig));
}

async function send(p: { body: string; tab: string }, d: { token: string; sandbox: boolean }) {
  const r = await fetch(`https://api.${d.sandbox ? "sandbox." : ""}push.apple.com/3/device/${d.token}`, {
    method: "POST",
    headers: {
      authorization: "bearer " + await bearer(), "apns-topic": bundle, "apns-push-type": "alert", "apns-priority": "10",
      ...(p.tab === "answer" ? { "apns-collapse-id": "questions" } : {}), // a newer count replaces the older one
    },
    body: JSON.stringify({ aps: { alert: { body: p.body }, sound: "default", "thread-id": p.tab }, tab: p.tab }),
  });
  if (r.ok) return "sent";
  const why = (await r.json().catch(() => ({}))).reason ?? String(r.status);
  if (r.status === 410 || why === "BadDeviceToken") await sql`delete from wk.devices where token = ${d.token}`;
  return why;
}

Deno.serve(async () => {
  if (!team || !kid || !bundle || !pem) return reply({ sent: 0, why: "not set up" });
  await sql`delete from wk.pushes where created_at < now() - interval '7 days'`;
  const rows = await sql`
    update wk.pushes set sent_at = now() where id in (
      select id from wk.pushes where sent_at is null and created_at > now() - interval '2 hours' order by id limit 200 for update skip locked)
    returning id, user_id, body, tab`;
  await Promise.all(rows.map(async (p) => {
    const devices = await sql`select token, sandbox from wk.devices where user_id = ${p.user_id}`;
    const got = await Promise.all(devices.map((d) => send(p as never, d as never).catch(() => "failed")));
    await sql`update wk.pushes set result = ${got.join(", ") || "no device"} where id = ${p.id}`;
  }));
  return reply({ sent: rows.length });
});
