// lib/cookies.ts

// Define the shape of cookie options
interface CookieOptions {
  expires?: number; // Number of days
  secure?: boolean;
  sameSite?: "strict" | "lax" | "none" | "Strict" | "Lax" | "None";
  path?: string;
}

// Set a cookie with the given name, value, and options
export function setCookie<T>(
  name: string,
  value: T,
  options: CookieOptions = {}
): void {
  if (typeof document === "undefined") return;

  const defaultOptions: CookieOptions = {
    expires: 365,
    sameSite: "Strict",
    path: "/",
  };

  const opts = { ...defaultOptions, ...options };

  let cookieString = `${encodeURIComponent(name)}=${encodeURIComponent(
    JSON.stringify(value)
  )}`;

  if (opts.expires) {
    const date = new Date();
    date.setDate(date.getDate() + opts.expires);
    cookieString += `; expires=${date.toUTCString()}`;
  }

  if (opts.path) {
    cookieString += `; path=${opts.path}`;
  }

  const isHttps =
    typeof window !== "undefined" && window.location.protocol === "https:";
  if (opts.secure || isHttps) {
    cookieString += "; Secure";
  }

  const sameSite = opts.sameSite
    ? opts.sameSite.charAt(0).toUpperCase() + opts.sameSite.slice(1).toLowerCase()
    : "Strict";
  cookieString += `; SameSite=${sameSite}`;

  document.cookie = cookieString;
}

// Get a cookie by name, with type inference
export function getCookie<T>(name: string): T | null {
  // If running on the server, return null — there is no document.cookie
  if (typeof document === "undefined") return null;

  const cookies = document.cookie
    .split(";")
    .reduce((acc: { [key: string]: string }, cookie: string) => {
      const [key, value] = cookie.trim().split("=");
      acc[key] = value;
      return acc;
    }, {});
  try {
    return cookies[name] ? JSON.parse(decodeURIComponent(cookies[name])) : null;
  } catch {
    return null;
  }
}

// Delete a cookie by name
export function deleteCookie(name: string): void {
  if (typeof document === "undefined") return;
  document.cookie = `${encodeURIComponent(
    name
  )}=; expires=Thu, 01 Jan 1970 00:00:00 GMT; path=/`;
}
