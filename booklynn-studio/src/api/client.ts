export interface ApiHealthStatus {
  ok: boolean;
  service: string;
  isolatedEnvironment: boolean;
  productionRailwayOrNeonTouched: boolean;
  springBridgeConfigured: boolean;
  geminiConfigured: boolean;
  geminiSelectedModel: string | null;
}

const TOKEN_KEY = "booklynn.studio.jwt";

export function getAuthToken(): string {
  try {
    return localStorage.getItem(TOKEN_KEY) || "";
  } catch {
    return "";
  }
}

export function setAuthToken(token: string) {
  try {
    if (token) localStorage.setItem(TOKEN_KEY, token);
    else localStorage.removeItem(TOKEN_KEY);
  } catch {
    // ignore
  }
}

export async function apiRequest<T>(
  path: string,
  options: { method?: string; body?: unknown } = {}
): Promise<T> {
  const token = getAuthToken();
  const res = await fetch(path, {
    method: options.method || (options.body ? "POST" : "GET"),
    headers: {
      "Content-Type": "application/json",
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: options.body ? JSON.stringify(options.body) : undefined,
  });
  const text = await res.text();
  const data = text ? JSON.parse(text) : {};
  if (!res.ok) {
    const err = new Error(data.error || data.message || `HTTP ${res.status}`) as Error & {
      status?: number;
      serverData?: unknown;
      serverRevision?: number;
    };
    err.status = res.status;
    err.serverData = data.serverData;
    err.serverRevision = data.serverRevision;
    throw err;
  }
  return data as T;
}
