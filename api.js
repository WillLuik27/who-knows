// Talks to the database. Each browser gets an anonymous sign-in; the private key from Profile can move an account.
const api = (() => {
  const K = 'whoknows-session', KEY = 'whoknows-key';
  const get = k => { try { return JSON.parse(localStorage.getItem(k)); } catch { return null; } };
  const set = (k, v) => { try { v == null ? localStorage.removeItem(k) : localStorage.setItem(k, JSON.stringify(v)); } catch {} };
  let mem = get(K);
  const keep = s => { mem = { a: s.access_token, r: s.refresh_token, x: s.expires_at || Date.now() / 1000 + (s.expires_in || 3600) }; set(K, mem); return mem.a; };
  async function post(path, body, token) {
    let r;
    try { r = await fetch(API.url + path, { method: 'POST', headers: { apikey: API.key, 'content-type': 'application/json', ...(token && { authorization: 'Bearer ' + token }) }, body: JSON.stringify(body) }); }
    catch { throw Object.assign(new Error("Can't reach the server. Check your connection."), { offline: true }); }
    const text = await r.text(); let j = null; try { j = text ? JSON.parse(text) : null; } catch {}
    if (!r.ok) throw Object.assign(new Error(j?.message || j?.msg || 'Something went wrong. Try again.'), { status: r.status, code: j?.code || j?.error_code });
    return j;
  }
  const lock = f => navigator.locks ? navigator.locks.request('whoknows-auth', f) : f();
  let busy = null;
  function token(force) {
    const now = Date.now() / 1000;
    if (!force && mem && mem.x - now > 60) return Promise.resolve(mem.a);
    return busy ??= lock(async () => {
      const other = get(K), old = mem; if (other) mem = other;                     // another tab may have renewed it already
      if (mem && mem.x - Date.now() / 1000 > 60 && (!force || mem.a !== old?.a)) return mem.a;
      if (mem) try { return keep(await post('/auth/v1/token?grant_type=refresh_token', { refresh_token: mem.r })); }
        catch (e) { if (e.offline || e.status >= 500 || e.status === 429) throw e; }
      const t = keep(await post('/auth/v1/signup', {})), secret = get(KEY);          // sign-in was lost: start a new one and reclaim the account
      if (secret) await post('/rest/v1/rpc/restore_me', { secret }, t).catch(e => { if (e.offline) throw e; });
      return t;
    }).finally(() => busy = null);
  }
  async function rpc(fn, args = {}) {
    try { return await post('/rest/v1/rpc/' + fn, args, await token()); }
    catch (e) { if (e.status !== 401) throw e; return post('/rest/v1/rpc/' + fn, args, await token(true)); }
  }
  return { rpc, has: () => !!(mem || get(KEY)), remember: k => { if (get(KEY) !== k) set(KEY, k); }, forget: () => { mem = null; set(K, null); set(KEY, null); } };
})();
