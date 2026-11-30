const cors = (origin, env) => ({
  "Access-Control-Allow-Origin": origin && origin === env.ALLOWED_ORIGIN ? origin : "null",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "Authorization, Content-Type",
  "Vary": "Origin"
});

const json = (data, status, headers) =>
  new Response(JSON.stringify(data), { status, headers: { "Content-Type": "application/json", ...headers } });

function b64url(input) {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : input;
  let binary = "";
  bytes.forEach(b => binary += String.fromCharCode(b));
  return btoa(binary).replace(/=/g, "").replace(/\+/g, "-").replace(/\//g, "_");
}

function pemToBytes(pem) {
  const body = pem.replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g, "");
  const binary = atob(body);
  return Uint8Array.from(binary, c => c.charCodeAt(0));
}

async function serviceAccessToken(env) {
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: env.SERVICE_ACCOUNT_EMAIL,
    scope: "https://www.googleapis.com/auth/identitytoolkit https://www.googleapis.com/auth/datastore",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600
  }));
  const unsigned = header + "." + claims;
  const key = await crypto.subtle.importKey(
    "pkcs8", pemToBytes(env.SERVICE_ACCOUNT_PRIVATE_KEY),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]
  );
  const signature = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned));
  const assertion = unsigned + "." + b64url(new Uint8Array(signature));
  const response = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion })
  });
  const data = await response.json();
  if (!response.ok || !data.access_token) throw new Error("تعذر الحصول على صلاحية الخادم");
  return data.access_token;
}

async function googleRequest(url, token, options = {}) {
  const response = await fetch(url, {
    ...options,
    headers: { Authorization: "Bearer " + token, "Content-Type": "application/json", ...(options.headers || {}) }
  });
  const data = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(data.error?.message || "فشل طلب Google");
  return data;
}

export default {
  async fetch(request, env) {
    const origin = request.headers.get("Origin") || "";
    const headers = cors(origin, env);
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers });
    if (origin !== env.ALLOWED_ORIGIN) return json({ error: "origin_not_allowed" }, 403, headers);
    if (request.method !== "POST") return json({ error: "method_not_allowed" }, 405, headers);

    try {
      const authHeader = request.headers.get("Authorization") || "";
      const idToken = authHeader.startsWith("Bearer ") ? authHeader.slice(7) : "";
      if (!idToken) return json({ error: "unauthorized" }, 401, headers);

      const body = await request.json();
      const targetUid = String(body.uid || "");
      const newPassword = String(body.newPassword || "");
      if (!targetUid || newPassword.length < 6 || newPassword.length > 128) {
        return json({ error: "invalid_input", message: "كلمة المرور يجب ألا تقل عن 6 أحرف." }, 400, headers);
      }

      const caller = await fetch("https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=" + encodeURIComponent(env.FIREBASE_API_KEY), {
        method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ idToken })
      });
      const callerData = await caller.json();
      if (!caller.ok || !callerData.users?.[0]?.localId) return json({ error: "unauthorized" }, 401, headers);
      const callerUid = callerData.users[0].localId;

      const accessToken = await serviceAccessToken(env);
      const base = "https://firestore.googleapis.com/v1/projects/" + env.FIREBASE_PROJECT_ID + "/databases/(default)/documents/";
      const adminDoc = await googleRequest(base + "admins/" + encodeURIComponent(callerUid), accessToken);
      const fields = adminDoc.fields || {};
      const role = fields.role?.stringValue || "";
      const active = fields.active?.booleanValue === true;
      if (!active || !["owner", "admin", "manager"].includes(role)) return json({ error: "forbidden" }, 403, headers);

      const employeeDoc = await googleRequest(base + "employees/" + encodeURIComponent(targetUid), accessToken);
      if (role === "manager" && employeeDoc.fields?.managerUid?.stringValue !== callerUid) {
        return json({ error: "forbidden_worker_scope" }, 403, headers);
      }

      await googleRequest("https://identitytoolkit.googleapis.com/v1/projects/" + encodeURIComponent(env.FIREBASE_PROJECT_ID) + "/accounts:update", accessToken, {
        method: "POST", body: JSON.stringify({ localId: targetUid, password: newPassword, returnSecureToken: false })
      });
      return json({ success: true }, 200, headers);
    } catch (error) {
      return json({ error: "server_error", message: error.message || "حدث خطأ بالخادم" }, 500, headers);
    }
  }
};
