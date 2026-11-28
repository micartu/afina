import { auth } from "@/auth";
import { NextResponse } from "next/server";
import { authConfig } from "@/config/auth.config";

export default auth((req) => {
  const { auth, nextUrl } = req;
  const isLoggedIn = !!auth?.user;
  const isOnLogin = nextUrl.pathname === "/login";
  const isOnRoot = nextUrl.pathname === "/";

  // Not logged in → send everyone to the login page.
  if (!isLoggedIn && !isOnLogin) {
    const url = new URL("/login", nextUrl);
    url.searchParams.set("callbackUrl", nextUrl.pathname + nextUrl.search);
    return NextResponse.redirect(url);
  }

  // Logged in → skip the login page / landing page.
  if (isLoggedIn && (isOnLogin || isOnRoot)) {
    return NextResponse.redirect(new URL("/dashboard", nextUrl));
  }

  // Auto-redirect to Keycloak if enabled
  if (authConfig.autoRedirectToKeycloak && isOnLogin && !isLoggedIn) {
    return Response.redirect(new URL("/api/auth/signin?callbackUrl=/dashboard", nextUrl));
  }

  const response = NextResponse.next();

  // `connect-src` must list the API URL the *browser* fetches. `APISERVICE_HTTP` may hold an
  // internal container hostname (http://apiservice:8080) that resolves only inside the compose
  // network; allowing it does not help and silently breaks every API call from the page.
  const apiBaseUrl =
    process.env.APISERVICE_PUBLIC_HTTP ??
    process.env.NEXT_PUBLIC_APISERVICE_HTTP ??
    process.env.APISERVICE_HTTP ??
    'http://localhost:5455';

  // Content Security Policy
  const csp = [
    "default-src 'self'",
    "script-src 'self' 'unsafe-inline' 'unsafe-eval'",
    "style-src 'self' 'unsafe-inline'",
    "img-src 'self' data: https:",
    "font-src 'self'",
    `connect-src 'self' ${process.env.KEYCLOAK_BASE_URL || 'http://localhost:8081'} ${apiBaseUrl} ${process.env.NEXT_PUBLIC_BASE_URL || 'http://localhost:3000'}`,
    `frame-src 'self' ${process.env.KEYCLOAK_BASE_URL || 'http://localhost:8081'}`,
  ].join("; ");

  response.headers.set("Content-Security-Policy", csp);

  return response;
});

export const config = {
  matcher: ["/((?!api|_next/static|_next/image|favicon.ico).*)"],
};
