import { Platform } from "react-native";
import * as Secure from "expo-secure-store";
import type { Answers, State } from "./model";
const web = Platform.OS === "web";
const url = process.env.EXPO_PUBLIC_API_URL || "http://localhost:51482/api/v1";
const key = "booklynn.session";
export const restore = async () =>
  web
    ? localStorage.getItem(key) || ""
    : (await Secure.getItemAsync("booklynn.token")) || "";
export async function remember(token: string) {
  if (web) {
    if (token) localStorage.setItem(key, token);
    else {
      const id = localStorage.getItem(key);
      localStorage.removeItem(key);
      if (id) await api("/browser/logout", id, {}).catch(() => {});
    }
  } else if (token) await Secure.setItemAsync("booklynn.token", token);
  else await Secure.deleteItemAsync("booklynn.token");
}
export async function api<T>(
  path: string,
  token = "",
  body?: object,
  signal?: AbortSignal,
  binary: boolean | "bytes" = false,
  verb?: "DELETE" | "PUT" | "PATCH",
  extraHeaders?: Record<string, string>,
): Promise<T> {
  if (
    !/^https:\/\//.test(url) &&
    !/^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?\//.test(url)
  )
    throw Error("Configure HTTPS for the API.");
  const ctrl = new AbortController(),
    timer = setTimeout(
      () => ctrl.abort(),
      body instanceof FormData || binary
        ? 120000
        : path.endsWith("/edit")
          ? 45000
          : 12000,
    );
  const cancel = () => ctrl.abort();
  signal?.addEventListener("abort", cancel);
  try {
    const res = await fetch(url + path, {
      credentials: web ? "include" : "omit",
      cache: "no-store",
      signal: ctrl.signal,
      method: verb ?? (body ? (path === "/setup" ? "PUT" : "POST") : "GET"),
      headers: {
        Accept: binary ? "*/*" : "application/json",
        ...(body instanceof FormData
          ? {}
          : { "Content-Type": "application/json" }),
        ...(token
          ? web
            ? { "X-Booklynn-Session": token }
            : { Authorization: "Bearer " + token }
          : {}),
        ...(extraHeaders || {}),
      },
      body:
        body instanceof FormData
          ? body
          : body
            ? JSON.stringify(body)
            : undefined,
    }).catch(() => {
      throw new OfflineError("Connection unavailable. Please retry.");
    });
    if (!res.ok)
      throw Error(
        res.status === 401 || res.status === 403
          ? token
            ? "Session expired. Sign in again."
            : "Check your email and password."
          : res.status === 422
            ? path.includes("/jacket/")
              ? "Check the crop. Use a narrow spine or portrait back, at least 160 px tall and no more than 24 megapixels."
              : "This file could not be read. Check for damage or encryption."
            : res.status === 409
              ? "A newer save or duplicate entry exists. Check your details or reload."
              : res.status === 429
                ? "Too many attempts. Please try later."
                : res.status >= 500
                  ? "The library service is unavailable. Try again."
                  : "Request declined. Check your details and try again.",
      );
    if (binary === "bytes") return (await res.arrayBuffer()) as T;
    if (binary) return (await res.blob()) as T;
    const raw = await res.text();
    return raw ? JSON.parse(raw) : (undefined as T);
  } finally {
    signal?.removeEventListener("abort", cancel);
    clearTimeout(timer);
  }
}
export async function schedule(a: Answers) {
  if (web) return;
  const n = await import("expo-notifications");
  for (const item of await n.getAllScheduledNotificationsAsync())
    if (item.content.data?.booklynn)
      await n.cancelScheduledNotificationAsync(item.identifier);
  if (a.reminder !== "On") return;
  const p = await n.getPermissionsAsync();
  if (
    !p.granted &&
    (!p.canAskAgain || !(await n.requestPermissionsAsync()).granted)
  )
    throw Error("Reminders disabled. Enable notifications in device settings.");
  const [hour, minute] = a.time.split(":").map(Number);
  for (const day of a.days.split("|")) {
    const weekday =
      ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"].indexOf(day) + 1;
    await n.scheduleNotificationAsync({
      content: {
        title: "Booklynn",
        body: "Time for a few pages?",
        data: { booklynn: true },
      },
      trigger: {
        type: n.SchedulableTriggerInputTypes.WEEKLY,
        weekday,
        hour,
        minute,
      },
    });
  }
}
export class OfflineError extends Error {}
export async function pending(
  owner: string,
  value?: State | null,
): Promise<State | undefined> {
  if (!owner) return;
  const k = "booklynn.pending." + owner;
  if (value === undefined) {
    const raw = web ? sessionStorage.getItem(k) : await Secure.getItemAsync(k);
    return raw ? JSON.parse(raw) : undefined;
  }
  if (web) {
    if (value) sessionStorage.setItem(k, JSON.stringify(value));
    else sessionStorage.removeItem(k);
  } else if (value) await Secure.setItemAsync(k, JSON.stringify(value));
  else await Secure.deleteItemAsync(k);
}
