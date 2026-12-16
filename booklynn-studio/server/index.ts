import http from "node:http";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";

const PORT = Number(process.env.BOOKLYNN_STUDIO_PORT || 51490);
const HOST = process.env.BOOKLYNN_STUDIO_HOST || "127.0.0.1";
const DATA_DIR = path.join(process.cwd(), "server", ".data");
const STORE_PATH = path.join(DATA_DIR, "dev-store.json");
const JWT_SECRET = process.env.BOOKLYNN_JWT_SECRET || crypto.randomBytes(32).toString("hex");
const GEMINI_API_KEY = process.env.GEMINI_API_KEY || "";
const SPRING_BRIDGE_URL = process.env.BOOKLYNN_SPRING_API_URL || "";

interface StoredUser {
  id: string;
  email: string;
  displayName: string;
  passwordHash: string;
  salt: string;
  recoveryCode?: string;
  createdAt: string;
}

interface StoredSession {
  id: string;
  userId: string;
  deviceName: string;
  platform: string;
  lastActiveAt: string;
  revoked: boolean;
}

interface DevStore {
  users: StoredUser[];
  sessions: StoredSession[];
  snapshotsByUser: Record<string, { revision: number; data: Record<string, unknown>; updatedAt: string }>;
  processedOpIds: string[];
  jobs: Array<Record<string, unknown>>;
}

function loadStore(): DevStore {
  try {
    if (fs.existsSync(STORE_PATH)) {
      return JSON.parse(fs.readFileSync(STORE_PATH, "utf8")) as DevStore;
    }
  } catch {
    // fallback fresh store
  }
  return { users: [], sessions: [], snapshotsByUser: {}, processedOpIds: [], jobs: [] };
}

function saveStore(store: DevStore) {
  fs.mkdirSync(DATA_DIR, { recursive: true });
  fs.writeFileSync(STORE_PATH, JSON.stringify(store, null, 2), "utf8");
}

function hashPassword(password: string, salt: string): string {
  return crypto.scryptSync(password, salt, 64).toString("hex");
}

function signToken(payload: { sub: string; sid: string; email: string }): string {
  const header = Buffer.from(JSON.stringify({ alg: "HS256", typ: "JWT" })).toString("base64url");
  const body = Buffer.from(JSON.stringify({ ...payload, iat: Date.now() })).toString("base64url");
  const sig = crypto.createHmac("sha256", JWT_SECRET).update(`${header}.${body}`).digest("base64url");
  return `${header}.${body}.${sig}`;
}

function verifyToken(token: string): { sub: string; sid: string; email: string } | null {
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  const expected = crypto.createHmac("sha256", JWT_SECRET).update(`${parts[0]}.${parts[1]}`).digest("base64url");
  if (!crypto.timingSafeEqual(Buffer.from(parts[2]), Buffer.from(expected))) return null;
  try {
    return JSON.parse(Buffer.from(parts[1], "base64url").toString("utf8"));
  } catch {
    return null;
  }
}

let cachedGeminiModel: string | null = null;
let cachedModelsList: string[] = [];

async function discoverGeminiModel(): Promise<{ configured: boolean; model: string | null; availableModels: string[] }> {
  if (!GEMINI_API_KEY) {
    return { configured: false, model: null, availableModels: [] };
  }
  if (cachedGeminiModel) {
    return { configured: true, model: cachedGeminiModel, availableModels: cachedModelsList };
  }
  try {
    const res = await fetch(`https://generativelanguage.googleapis.com/v1beta/models?key=${encodeURIComponent(GEMINI_API_KEY)}`);
    if (!res.ok) return { configured: true, model: null, availableModels: [] };
    const json = (await res.json()) as {
      models?: Array<{ name: string; supportedGenerationMethods?: string[] }>;
    };
    const usable = (json.models || [])
      .filter((m) => m.supportedGenerationMethods?.includes("generateContent"))
      .map((m) => m.name.replace(/^models\//, ""));
    cachedModelsList = usable;
    // Prefer flash or pro model from actually returned list
    cachedGeminiModel =
      usable.find((n) => /gemini-2\.5-flash|gemini-2\.0-flash/i.test(n)) ||
      usable.find((n) => /gemini.*flash|gemini.*pro/i.test(n)) ||
      usable[0] ||
      null;
    return { configured: true, model: cachedGeminiModel, availableModels: usable };
  } catch {
    return { configured: true, model: null, availableModels: [] };
  }
}

function jsonResponse(res: http.ServerResponse, status: number, body: unknown) {
  res.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Access-Control-Allow-Origin": "http://127.0.0.1:51491",
    "Access-Control-Allow-Headers": "Content-Type, Authorization",
    "Access-Control-Allow-Methods": "GET, POST, PUT, PATCH, DELETE, OPTIONS",
  });
  res.end(JSON.stringify(body));
}

async function readBody(req: http.IncomingMessage): Promise<Record<string, unknown>> {
  const chunks: Buffer[] = [];
  for await (const chunk of req) chunks.push(chunk as Buffer);
  const raw = Buffer.concat(chunks).toString("utf8");
  return raw ? (JSON.parse(raw) as Record<string, unknown>) : {};
}

const server = http.createServer(async (req, res) => {
  if (req.method === "OPTIONS") {
    jsonResponse(res, 204, {});
    return;
  }

  const url = new URL(req.url || "/", `http://${HOST}:${PORT}`);
  const store = loadStore();

  const authHeader = req.headers.authorization || "";
  const bearer = authHeader.startsWith("Bearer ") ? authHeader.slice(7) : "";
  const claims = bearer ? verifyToken(bearer) : null;
  const activeSession = claims ? store.sessions.find((s) => s.id === claims.sid && !s.revoked) : null;

  try {
    if (req.method === "GET" && url.pathname === "/api/health") {
      const gemini = await discoverGeminiModel();
      jsonResponse(res, 200, {
        ok: true,
        service: "booklynn-studio-dev-gateway",
        isolatedEnvironment: true,
        productionRailwayOrNeonTouched: false,
        springBridgeConfigured: Boolean(SPRING_BRIDGE_URL),
        geminiConfigured: gemini.configured,
        geminiSelectedModel: gemini.model,
      });
      return;
    }

    if (req.method === "GET" && url.pathname === "/api/ai/status") {
      const gemini = await discoverGeminiModel();
      jsonResponse(res, 200, {
        providerConfigured: gemini.configured,
        providerName: gemini.configured ? "Google Gemini (Server-Side)" : "Unconfigured (Local deterministic tools active)",
        selectedModel: gemini.model,
        availableModels: gemini.availableModels.slice(0, 12),
        credentialsExposedToClient: false,
      });
      return;
    }

    if (req.method === "POST" && url.pathname === "/api/auth/register") {
      const body = await readBody(req);
      const email = String(body.email || "").trim().toLowerCase();
      const password = String(body.password || "");
      const displayName = String(body.displayName || "").trim();
      if (!email.includes("@") || password.length < 8 || !displayName) {
        jsonResponse(res, 400, { error: "Provide valid display name, email, and password (8+ chars)." });
        return;
      }
      if (store.users.some((u) => u.email === email)) {
        jsonResponse(res, 409, { error: "An account with this email already exists." });
        return;
      }
      const salt = crypto.randomBytes(16).toString("hex");
      const user: StoredUser = {
        id: `usr-${crypto.randomUUID()}`,
        email,
        displayName,
        salt,
        passwordHash: hashPassword(password, salt),
        createdAt: new Date().toISOString(),
      };
      const session: StoredSession = {
        id: `sess-${crypto.randomUUID()}`,
        userId: user.id,
        deviceName: String(body.deviceName || "Browser PWA"),
        platform: String(body.platform || "PWA Web"),
        lastActiveAt: new Date().toISOString(),
        revoked: false,
      };
      store.users.push(user);
      store.sessions.push(session);
      saveStore(store);
      const token = signToken({ sub: user.id, sid: session.id, email: user.email });
      jsonResponse(res, 201, {
        token,
        user: { id: user.id, email: user.email, displayName: user.displayName },
        session,
      });
      return;
    }

    if (req.method === "POST" && url.pathname === "/api/auth/login") {
      const body = await readBody(req);
      const email = String(body.email || "").trim().toLowerCase();
      const password = String(body.password || "");
      const user = store.users.find((u) => u.email === email);
      if (!user || hashPassword(password, user.salt) !== user.passwordHash) {
        jsonResponse(res, 401, { error: "Invalid email or password." });
        return;
      }
      const session: StoredSession = {
        id: `sess-${crypto.randomUUID()}`,
        userId: user.id,
        deviceName: String(body.deviceName || "Browser PWA"),
        platform: String(body.platform || "PWA Web"),
        lastActiveAt: new Date().toISOString(),
        revoked: false,
      };
      store.sessions.push(session);
      saveStore(store);
      const token = signToken({ sub: user.id, sid: session.id, email: user.email });
      jsonResponse(res, 200, {
        token,
        user: { id: user.id, email: user.email, displayName: user.displayName },
        session,
      });
      return;
    }

    if (req.method === "POST" && url.pathname === "/api/auth/recovery-request") {
      // Honest password recovery: never claims an email was sent when SMTP is unconfigured
      const body = await readBody(req);
      const email = String(body.email || "").trim().toLowerCase();
      const user = store.users.find((u) => u.email === email);
      if (!user) {
        jsonResponse(res, 200, {
          emailDeliveryConfigured: false,
          message: "No email delivery service is configured in local dev. Use an existing local recovery code if generated.",
        });
        return;
      }
      jsonResponse(res, 200, {
        emailDeliveryConfigured: false,
        message: "Email delivery is disabled in isolated local mode (never simulated). Use your saved recovery code.",
      });
      return;
    }

    if (req.method === "GET" && url.pathname === "/api/auth/sessions") {
      if (!claims || !activeSession) {
        jsonResponse(res, 401, { error: "Authentication required." });
        return;
      }
      const sessions = store.sessions
        .filter((s) => s.userId === claims.sub && !s.revoked)
        .map((s) => ({ ...s, current: s.id === claims.sid }));
      jsonResponse(res, 200, { sessions });
      return;
    }

    if (req.method === "DELETE" && url.pathname.startsWith("/api/auth/sessions/")) {
      if (!claims || !activeSession) {
        jsonResponse(res, 401, { error: "Authentication required." });
        return;
      }
      const targetId = url.pathname.split("/").pop() || "";
      const target = store.sessions.find((s) => s.id === targetId && s.userId === claims.sub);
      if (!target) {
        jsonResponse(res, 404, { error: "Session not found." });
        return;
      }
      target.revoked = true;
      saveStore(store);
      jsonResponse(res, 200, { revoked: targetId });
      return;
    }

    if (req.method === "GET" && url.pathname === "/api/sync/snapshot") {
      if (!claims || !activeSession) {
        jsonResponse(res, 401, { error: "Authentication required." });
        return;
      }
      const snap = store.snapshotsByUser[claims.sub] || { revision: 0, data: {}, updatedAt: new Date().toISOString() };
      jsonResponse(res, 200, snap);
      return;
    }

    if (req.method === "POST" && url.pathname === "/api/sync/push") {
      if (!claims || !activeSession) {
        jsonResponse(res, 401, { error: "Authentication required." });
        return;
      }
      const body = await readBody(req);
      const opId = String(body.opId || "");
      const baseRevision = Number(body.baseRevision ?? 0);
      const current = store.snapshotsByUser[claims.sub] || { revision: 0, data: {}, updatedAt: new Date().toISOString() };

      if (opId && store.processedOpIds.includes(opId)) {
        jsonResponse(res, 200, { idempotent: true, revision: current.revision, updatedAt: current.updatedAt });
        return;
      }
      if (baseRevision < current.revision && !body.forceMerge) {
        jsonResponse(res, 409, {
          error: "Revision conflict detected.",
          serverRevision: current.revision,
          serverData: current.data,
        });
        return;
      }
      const nextRev = current.revision + 1;
      store.snapshotsByUser[claims.sub] = {
        revision: nextRev,
        data: (body.data as Record<string, unknown>) || current.data,
        updatedAt: new Date().toISOString(),
      };
      if (opId) store.processedOpIds.push(opId);
      saveStore(store);
      jsonResponse(res, 200, { revision: nextRev, updatedAt: store.snapshotsByUser[claims.sub].updatedAt });
      return;
    }

    if (req.method === "POST" && url.pathname === "/api/ai/orchestrate") {
      const body = await readBody(req);
      const gemini = await discoverGeminiModel();
      if (!gemini.configured || !gemini.model) {
        jsonResponse(res, 503, {
          ok: false,
          code: "PROVIDER_UNAVAILABLE",
          message:
            "Gemini API is not configured on the server (GEMINI_API_KEY not set). Deterministic Booklynn AI tools remain active locally.",
        });
        return;
      }

      const prompt = String(body.prompt || "");
      const systemInstruction = String(
        body.systemInstruction ||
          "You are Booklynn AI, a Warm Academia literary sanctuary assistant. Propose validated function calls and never invent books, opinions, or spoilers beyond the user's reading progress."
      );
      const tools = Array.isArray(body.functionDeclarations) && body.functionDeclarations.length > 0
        ? [{ functionDeclarations: body.functionDeclarations }]
        : undefined;

      const geminiRes = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(gemini.model)}:generateContent?key=${encodeURIComponent(GEMINI_API_KEY)}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            systemInstruction: { parts: [{ text: systemInstruction }] },
            contents: [{ role: "user", parts: [{ text: prompt }] }],
            tools,
            generationConfig: { temperature: 0.4 },
          }),
        }
      );

      if (!geminiRes.ok) {
        const errText = await geminiRes.text();
        jsonResponse(res, 502, { ok: false, code: "GEMINI_UPSTREAM_ERROR", message: errText.slice(0, 300) });
        return;
      }

      const geminiJson = (await geminiRes.json()) as {
        candidates?: Array<{
          content?: { parts?: Array<{ text?: string; functionCall?: { name: string; args: Record<string, unknown> } }> };
        }>;
      };
      const parts = geminiJson.candidates?.[0]?.content?.parts || [];
      const text = parts.map((p) => p.text).filter(Boolean).join("\n");
      const functionCalls = parts.map((p) => p.functionCall).filter(Boolean);

      jsonResponse(res, 200, {
        ok: true,
        model: gemini.model,
        text,
        functionCalls,
      });
      return;
    }

    jsonResponse(res, 404, { error: "Endpoint not found." });
  } catch (err) {
    jsonResponse(res, 500, { error: err instanceof Error ? err.message : "Internal server error" });
  }
});

server.listen(PORT, HOST, () => {
  console.log(`Booklynn Studio Dev Gateway listening on http://${HOST}:${PORT}`);
});
