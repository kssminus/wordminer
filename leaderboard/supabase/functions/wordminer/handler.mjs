const encoder = new TextEncoder();
const MAX_BYTES = 2048;
const SESSION = /^Bearer ([a-f0-9]{64})$/i;
const UUID = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const COURSES = new Set(["en", "vi", "ja", "zh"]);
const ACCOUNT_ACTIONS = new Set(["me", "logout", "start", "submit", "delete"]);
const CREDENTIAL_ACTIONS = new Set(["register", "login"]);
const RPC_ERRORS = new Map([
  ["invalid_request", 400], ["invalid_credentials", 401], ["unauthorized", 401],
  ["nickname_taken", 409], ["attempt_not_found", 404], ["attempt_used", 409],
  ["attempt_expired", 410], ["rate_limited", 429], ["quiz_unavailable", 503],
]);

function json(body, status = 200, additionalHeaders = {}) {
  return Response.json(body, { status, headers: {
    "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff", ...additionalHeaders,
  } });
}
function failure(error, status, headers) {
  return json({ ok: false, error }, status, headers);
}

async function body(req) {
  const length = req.headers.get("content-length");
  if (length !== null && (!/^\d+$/.test(length) || Number(length) > MAX_BYTES)) return null;
  if (!req.body) return null;
  const buffer = new Uint8Array(MAX_BYTES);
  const reader = req.body.getReader();
  let used = 0;
  try {
    for (;;) {
      const { value, done } = await reader.read();
      if (done) break;
      if (used + value.length > MAX_BYTES) {
        void reader.cancel().catch(() => {});
        return null;
      }
      buffer.set(value, used);
      used += value.length;
    }
    const result = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(buffer.subarray(0, used)));
    return result && typeof result === "object" && !Array.isArray(result) ? result : null;
  } catch {
    return null;
  }
}

const hex = (array) => Array.from(new Uint8Array(array), (byte) => byte.toString(16).padStart(2, "0")).join("");
const sha256 = async (value) => hex(await crypto.subtle.digest("SHA-256", encoder.encode(value)));
const inRange = (value, low, high) => Number.isInteger(value) && value >= low && value <= high;
const text = (value) => typeof value === "string" && value.length > 0;

function credentials(data) {
  const { nickname, password } = data;
  if (typeof nickname !== "string" || nickname.length > 80 || encoder.encode(nickname).length > 80 ||
      typeof password !== "string" || password.length > 72 || !password.isWellFormed() ||
      password.includes("\0") || [...password].length < 8 || encoder.encode(password).length > 72) return null;
  const display = nickname.normalize("NFKC").trim();
  if (!/^[A-Za-z0-9_가-힣]{2,20}$/u.test(display)) return null;
  return { nickname: display, password };
}

function selectResponse(action, result, issuedToken) {
  switch (action) {
    case "register":
    case "login":
      if (!text(result.nickname)) break;
      return { ok: true, token: issuedToken, nickname: result.nickname };
    case "me":
      if (!text(result.nickname)) break;
      return { ok: true, nickname: result.nickname };
    case "logout":
    case "delete":
      return { ok: true };
    case "rank":
      if (!Array.isArray(result.rows) || result.rows.length > 50 ||
          !result.rows.every((row) => text(row?.nickname) && inRange(row.score, 0, 10))) break;
      return { ok: true, rows: result.rows.map(({ nickname, score }) => ({ nickname, score })) };
    case "start":
      if (typeof result.attemptId !== "string" || !UUID.test(result.attemptId) ||
          !Array.isArray(result.questions) || result.questions.length !== 10 ||
          !result.questions.every((question) => text(question?.prompt) &&
            Array.isArray(question.options) && question.options.length === 4 && question.options.every(text))) break;
      return { ok: true, attemptId: result.attemptId,
        questions: result.questions.map(({ prompt, options }) => ({ prompt, options })) };
    case "submit":
      if (result.total === 10 && inRange(result.score, 0, 10)) {
        return { ok: true, score: result.score, total: result.total };
      }
  }
  return null;
}

export function createHandler({ verifyAppCheck, rpc, passwordKey }) {
  const keyConfigured = typeof passwordKey === "string" && /^[a-f0-9]{64}$/.test(passwordKey);
  let hmac;
  return async (req) => {
    if (!["/wordminer", "/functions/v1/wordminer"].includes(new URL(req.url).pathname)) {
      return failure("not_found", 404);
    }
    if (req.method !== "POST") return failure("method_not_allowed", 405, { Allow: "POST" });
    if (req.headers.has("origin")) return failure("origin_not_allowed", 403);
    if (!verifyAppCheck || !rpc || !keyConfigured) return failure("unavailable", 503);

    try {
      const proof = req.headers.get("X-Firebase-AppCheck");
      if (!proof || !(await verifyAppCheck(proof))) return failure("invalid_app_check", 401);
      if (req.headers.get("content-type")?.split(";")[0].trim().toLowerCase() !== "application/json") {
        return failure("invalid_request", 415);
      }

      const data = await body(req);
      if (!data) return failure("invalid_request", 400);
      const { action } = data;
      let args = {};
      let issuedToken;
      let sessionHash = null;
      if (ACCOUNT_ACTIONS.has(action)) {
        const session = req.headers.get("Authorization")?.match(SESSION)?.[1];
        if (!session) return failure("unauthorized", 401);
        sessionHash = await sha256(session);
      } else if (CREDENTIAL_ACTIONS.has(action)) {
        const login = credentials(data);
        if (!login) return failure("invalid_request", 400);
        hmac ??= crypto.subtle.importKey("raw", Uint8Array.from(passwordKey.match(/../g), (part) => parseInt(part, 16)),
          { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
        const credential = hex(await crypto.subtle.sign("HMAC", await hmac,
          encoder.encode(`wordminer/password/v1\0${login.password}`)));
        issuedToken = hex(crypto.getRandomValues(new Uint8Array(32)));
        args = { nickname: login.nickname, credential, newSessionHash: await sha256(issuedToken) };
      } else if (action !== "rank") {
        return failure("invalid_request", 400);
      }
      if (action === "rank" || action === "start") {
        if (!COURSES.has(data.course)) return failure("invalid_request", 400);
        args = { course: data.course };
      }
      if (action === "submit") {
        if (typeof data.attemptId !== "string" || !UUID.test(data.attemptId) ||
            !Array.isArray(data.answers) || data.answers.length !== 10 ||
            !data.answers.every((answer) => inRange(answer, 0, 3))) return failure("invalid_request", 400);
        args = { attemptId: data.attemptId, answers: data.answers };
      }
      // Signature proof is used only as a rate-limit scope. It is not a device/user ID.
      const result = await rpc({ p_action: action, p_data: args, p_session_hash: sessionHash, p_proof: await sha256(proof) });
      if (result?.ok === true) {
        const safe = selectResponse(action, result, issuedToken);
        if (safe) return json(safe);
      }
      if (result?.ok === false && RPC_ERRORS.has(result.error)) {
        return failure(result.error, RPC_ERRORS.get(result.error));
      }
    } catch {
      // No request, credentials, headers, PostgREST error or exception details are logged or returned.
    }
    return failure("unavailable", 503);
  };
}

export function rpcClient({ url, serviceKey, fetcher = fetch }) {
  if (!url || !serviceKey) return null;
  let endpoint;
  try { endpoint = new URL("/rest/v1/rpc/wordminer_leaderboard", url); } catch { return null; }
  if (endpoint.protocol !== "https:" && endpoint.protocol !== "http:") return null;
  return async (args) => {
    const response = await fetcher(endpoint, {
      method: "POST", redirect: "error", signal: AbortSignal.timeout(8000),
      headers: { "Content-Type": "application/json", apikey: serviceKey, Authorization: `Bearer ${serviceKey}` },
      body: JSON.stringify(args),
    });
    if (!response.ok) throw new Error("RPC request failed");
    return await response.json();
  };
}
