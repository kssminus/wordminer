import assert from "node:assert/strict";
import { test } from "node:test";
import { appCheckVerifier } from "../supabase/functions/wordminer/app-check.mjs";
import { createHandler, rpcClient } from "../supabase/functions/wordminer/handler.mjs";

const projectNumber = "123456789";
const appId = `1:${projectNumber}:android:123abc`;
const issuer = `https://firebaseappcheck.googleapis.com/${projectNumber}`;
const epoch = 1_800_000_000;
const passwordKey = "04".repeat(32);
const session = "ab".repeat(32);
const attemptId = "12345678-1234-1234-1234-123456789abc";
const path = "https://example.test/functions/v1/wordminer";
const jwksURL = "https://firebaseappcheck.googleapis.com/v1/jwks";

async function keyPair(kid) {
  const pair = await crypto.subtle.generateKey({
    name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]),
    hash: "SHA-256",
  }, true, ["verify", "sign"]);
  const jwk = { ...await crypto.subtle.exportKey("jwk", pair.publicKey), kid, use: "sig", alg: "RS256" };
  return { privateKey: pair.privateKey, jwk };
}

const primary = await keyPair("primary");
const replacement = await keyPair("replacement");
const rogue = await keyPair("rogue");
const base64 = (value) => Buffer.from(JSON.stringify(value)).toString("base64url");

async function signed(claims = {}, header = {}, pair = primary) {
  const head = base64({ typ: "JWT", alg: "RS256", kid: pair.jwk.kid, ...header });
  const data = base64({
    iss: issuer, aud: [`projects/${projectNumber}`], sub: appId, iat: epoch, exp: epoch + 3600, ...claims,
  });
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", pair.privateKey, Buffer.from(`${head}.${data}`));
  return `${head}.${data}.${Buffer.from(sig).toString("base64url")}`;
}

function verifier() {
  let clock = epoch * 1000;
  let keys = [primary.jwk];
  let online = true;
  let gets = 0;
  const verify = appCheckVerifier({
    projectNumber, appId, now: () => clock,
    fetcher: async (url, config) => {
      assert.equal(url, jwksURL);
      assert.equal(config.redirect, "error");
      gets += 1;
      if (!online) throw new Error("offline");
      return Response.json({ keys }, { headers: { "Cache-Control": "public, max-age=120" } });
    },
  });
  return { verify, advance: (delta) => { clock += delta * 1000; }, keys: (value) => { keys = value; },
    count: () => gets, offline: () => { online = false; } };
}

test("App Check verifies RS256, exact project and official Android app only", async () => {
  const { verify, count } = verifier();
  assert.equal(await verify(await signed()), true);
  assert.equal(await verify(await signed({ sub: `1:${projectNumber}:web:123abc` })), false);
  assert.equal(await verify(await signed({ sub: `1:${projectNumber}:android:fedcba` })), false);
  assert.equal(await verify(await signed({ iss: issuer + "0" })), false);
  assert.equal(await verify(await signed({ aud: ["projects/other"] })), false);
  assert.equal(await verify(await signed({ exp: epoch })), false);
  assert.equal(await verify(await signed({ exp: `${epoch + 100}` })), false);
  assert.equal(await verify(await signed({ iat: epoch + 61 })), false);
  assert.equal(await verify(await signed({ nbf: epoch + 1 })), false);
  assert.equal(await verify(await signed({}, { alg: "none" })), false);
  assert.equal(await verify(await signed({}, { typ: "jose" })), false);
  assert.equal(await verify(await signed({}, { crit: ["foo"] })), false);
  assert.equal(await verify(await signed({}, { kid: "primary" }, rogue)), false);
  assert.equal(await verify((await signed()) + "="), false);
  assert.equal(await verify("a.b.c"), false);
  assert.equal(await verify("x".repeat(4097)), false);
  assert.equal(count(), 1);
});

test("JWKS cache rotates at a bounded pace and fails closed when stale", async () => {
  const cache = verifier();
  assert.equal(await cache.verify(await signed()), true);
  cache.keys([replacement.jwk]);
  const newer = await signed({}, {}, replacement);
  assert.equal(await cache.verify(newer), false);
  assert.equal(cache.count(), 1);
  cache.advance(31);
  assert.deepEqual(await Promise.all([cache.verify(newer), cache.verify(newer)]), [true, true]);
  assert.equal(cache.count(), 2);
  assert.equal(await cache.verify(await signed()), false);
  cache.offline();
  cache.advance(121);
  assert.equal(await cache.verify(newer), false);
  assert.equal(cache.count(), 3);
  assert.equal(await cache.verify(newer), false);
  assert.equal(cache.count(), 3);
});

const valid = await signed();
function request(payload, options = {}) {
  const { proof = valid, authorization, headers, method = "POST", url = path } = options;
  return new Request(url, {
    method, body: method === "POST" ? (typeof payload === "string" ? payload : JSON.stringify(payload)) : undefined,
    headers: { "Content-Type": "application/json", ...(proof && { "X-Firebase-AppCheck": proof }),
      ...(authorization && { Authorization: authorization }), ...headers },
  });
}

test("every POST action requires App Check before RPC, with no bypass for configuration gaps", async () => {
  const rpc = () => assert.fail("RPC must not be reached");
  const verifyAppCheck = verifier().verify;
  const handler = createHandler({ verifyAppCheck, passwordKey, rpc });
  for (const action of ["register", "login", "rank", "start", "submit", "me", "logout", "delete"]) {
    for (const proof of [null, "invalid"]) {
      const result = await handler(request({ action }, { proof, authorization: `Bearer ${session}` }));
      assert.equal(result.status, 401);
      assert.deepEqual(await result.json(), { ok: false, error: "invalid_app_check" });
    }
  }
  for (const config of [{ verifyAppCheck: null }, { passwordKey: "" }, { rpc: null }]) {
    const closed = createHandler({ verifyAppCheck, passwordKey, rpc, ...config });
    assert.equal((await closed(request({ action: "rank", course: "en" }))).status, 503);
  }
  assert.equal(appCheckVerifier({ projectNumber, appId: "bad" }), null);
  assert.equal(appCheckVerifier({ appId }), null);
  assert.equal(appCheckVerifier({ projectNumber, appId: `1:${projectNumber}0:android:123abc` }), null);
  assert.equal((await handler(request(null, { method: "GET" }))).status, 405);
  assert.equal((await handler(request(null, { method: "OPTIONS" }))).status, 405);
  const browser = await handler(request({ action: "rank", course: "en" },
    { headers: { Origin: "https://example.test" } }));
  assert.equal(browser.status, 403);
  assert.equal(browser.headers.has("Access-Control-Allow-Origin"), false);
  assert.equal((await handler(request({}, { url: path + "/extra" }))).status, 404);
});

test("request shapes, UTF-8 limits, Bearer auth and server-only fields", async () => {
  const seen = [];
  const handler = createHandler({ verifyAppCheck: verifier().verify, passwordKey, rpc: async (args) => {
    seen.push(args);
    return { ok: true, nickname: "민수A" };
  } });
  const auth = { authorization: `Bearer ${session}` };
  const invalid = [
    [{ action: "rank", course: "__proto__" }, {}, 400],
    [{ action: "__proto__" }, {}, 400],
    [{ action: "start", course: "en" }, {}, 401],
    [{ action: "submit", attemptId, answers: Array(9).fill(0) }, auth, 400],
    [{ action: "submit", attemptId, answers: Array(10).fill("0") }, auth, 400],
    [{ action: "submit", attemptId, answers: Array(10).fill(4) }, auth, 400],
    [{ action: "submit", attemptId: "bad", answers: Array(10).fill(0) }, auth, 400],
    [{ action: "login", nickname: "A\u200bB", password: "a".repeat(8) }, {}, 400],
    [{ action: "login", nickname: "AB", password: "🦊".repeat(19) }, {}, 400],
    [{ action: "login", nickname: "AB", password: "aaaaaaaa\ud800" }, {}, 400],
    [{ action: "login", nickname: "AB", password: "a".repeat(7) }, {}, 400],
    [{ action: "login", nickname: "AB", password: "aaaaaaa\0" }, {}, 400],
    [{ action: "rank", course: "en", x: "A".repeat(2048) }, {}, 400],
    ["{malformed", {}, 400],
    [{ action: "rank", course: "en" }, { headers: { "Content-Type": "text/plain" } }, 415],
  ];
  for (const [input, config, status] of invalid) {
    assert.equal((await handler(request(input, config))).status, status, JSON.stringify(input).slice(0, 100));
  }
  const invalidBytes = new Request(path, { method: "POST", body: new Uint8Array([0xc0, 0xaf]),
    headers: { "Content-Type": "application/json", "X-Firebase-AppCheck": valid } });
  assert.equal((await handler(invalidBytes)).status, 400);
  assert.deepEqual(seen, []);

  const password = "🦊".repeat(18);
  const registered = await handler(request({ action: "register", nickname: "  민수Ａ ", password, score: 999 }));
  const loggedIn = await handler(request({ action: "login", nickname: "민수A", password }));
  const first = await registered.json();
  const second = await loggedIn.json();
  assert.deepEqual(Object.keys(first), ["ok", "token", "nickname"]);
  assert.equal(first.nickname, "민수A");
  assert.match(first.token, /^[a-f0-9]{64}$/);
  assert.notEqual(first.token, second.token);
  assert.equal(seen[0].p_data.nickname, "민수A");
  assert.match(seen[0].p_data.credential, /^[a-f0-9]{64}$/);
  assert.equal(seen[0].p_data.credential, seen[1].p_data.credential);
  assert.notEqual(seen[0].p_data.newSessionHash, first.token);
  assert.deepEqual(Object.keys(seen[0].p_data), ["nickname", "credential", "newSessionHash"]);
  assert.equal(seen[0].p_session_hash, null);
  assert.notEqual(seen[0].p_proof, valid);
  assert.equal(JSON.stringify(seen).includes(password), false);

  const me = await handler(request({ action: "me", owner_id: "B" }, auth));
  assert.deepEqual(await me.json(), { ok: true, nickname: "민수A" });
  assert.deepEqual(seen[2].p_data, {});
  assert.notEqual(seen[2].p_session_hash, session);
  assert.match(seen[2].p_session_hash, /^[a-f0-9]{64}$/);
});

test("response contracts strip all answer metadata and hide internal errors", async () => {
  let args;
  let result;
  const handler = createHandler({ verifyAppCheck: verifier().verify, passwordKey, rpc: async (value) => {
    args = value;
    if (result instanceof Error) throw result;
    return result;
  } });
  result = { ok: true, attemptId, key: [0], questions: Array.from({ length: 10 }, () => ({
    prompt: "prompt", options: ["a", "b", "c", "d"], answer: 0,
  })) };
  const auth = { authorization: `Bearer ${session}` };
  const start = await handler(request({ action: "start", course: "ja" }, auth));
  assert.equal(start.status, 200);
  assert.equal(start.headers.get("Cache-Control"), "no-store");
  assert.deepEqual(await start.json(), {
    ok: true, attemptId, questions: Array.from({ length: 10 }, () => ({ prompt: "prompt", options: ["a", "b", "c", "d"] })),
  });
  result = { ok: true, rows: [{ nickname: "별명", score: 3, owner_id: "A" }] };
  const rank = await handler(request({ action: "rank", course: "zh" }));
  assert.equal(args.p_session_hash, null);
  assert.deepEqual(await rank.json(), { ok: true, rows: [{ nickname: "별명", score: 3 }] });
  result = { ok: true, score: 2, total: 10, key: [0] };
  const answers = Array(10).fill(0);
  assert.deepEqual(await (await handler(request({ action: "submit", attemptId, answers, score: 10 }, auth))).json(),
    { ok: true, score: 2, total: 10 });
  assert.deepEqual(args.p_data, { attemptId, answers });
  for (const action of ["logout", "delete"]) {
    assert.deepEqual(await (await handler(request({ action }, auth))).json(), { ok: true });
  }
  for (const [error, status] of [
    ["invalid_credentials", 401], ["nickname_taken", 409], ["attempt_not_found", 404],
    ["attempt_used", 409], ["attempt_expired", 410], ["rate_limited", 429],
  ]) {
    result = { ok: false, error, extra: "internal" };
    const response = await handler(request({ action: "me" }, auth));
    assert.equal(response.status, status);
    assert.deepEqual(await response.json(), { ok: false, error });
  }
  for (const unexpected of [{ ok: false, error: "privileged details" }, new Error("secret"),
    { ok: true, rows: [{ nickname: "X", score: 1000 }] }]) {
    result = unexpected;
    const response = await handler(request({ action: "rank", course: "vi" }));
    assert.equal(response.status, 503);
    assert.deepEqual(await response.json(), { ok: false, error: "unavailable" });
  }
});

test("only server credential and scoped RPC are used for Data API requests", async () => {
  const rpc = rpcClient({ url: "https://example.test", serviceKey: "test-only", fetcher: async (url, req) => {
    assert.equal(url.href, "https://example.test/rest/v1/rpc/wordminer_leaderboard");
    assert.equal(req.redirect, "error");
    assert.equal(req.headers.Authorization, "Bearer test-only");
    assert.equal(req.headers.apikey, "test-only");
    assert.equal(req.headers["X-Firebase-AppCheck"], undefined);
    assert.deepEqual(JSON.parse(req.body), { p_action: "rank" });
    return Response.json({ ok: true, rows: [] });
  } });
  assert.deepEqual(await rpc({ p_action: "rank" }), { ok: true, rows: [] });
  assert.equal(rpcClient({ url: "https://example.test" }), null);
});
