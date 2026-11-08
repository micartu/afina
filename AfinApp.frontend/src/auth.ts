import NextAuth from "next-auth";
import Keycloak from "next-auth/providers/keycloak";
import { DrizzleAdapter } from "@auth/drizzle-adapter";
import { db } from "@/lib/db";
import { JWTToken, refreshAccessToken } from "./refreshAccessToken";

export const { handlers, auth, signIn, signOut } = NextAuth({
    adapter: DrizzleAdapter(db),
    providers: [
        Keycloak({
            clientId: process.env.KEYCLOAK_CLIENT_ID as string,
            clientSecret: process.env.KEYCLOAK_CLIENT_SECRET as string,
            issuer: `${process.env.KEYCLOAK_URL}/realms/${process.env.KEYCLOAK_REALM}`,
        }),
    ],
    debug: process.env.NODE_ENV === "development",
    callbacks: {
        authorized({ auth, request: { nextUrl } }) {
            const isLoggedIn = !!auth?.user;
            const isOnLogin = nextUrl.pathname === "/login";
            const isOnRoot = nextUrl.pathname === "/";
            const isOnDashboard = nextUrl.pathname.startsWith("/dashboard");

            if (isLoggedIn) {
                // Logged-in users never need the login page (or the bare root).
                if (isOnLogin || isOnRoot) {
                    return Response.redirect(new URL("/dashboard", nextUrl));
                }
                return true;
            }

            // Not logged in: only the login page is public.
            if (isOnLogin) {
                return true;
            }

            if (isOnRoot || isOnDashboard) {
                return Response.redirect(new URL("/login", nextUrl));
            }

            return Response.redirect(new URL("/login", nextUrl));
        },
        jwt: async ({ token, account }) => {
            if (account) {
                token.idToken = account.id_token;
                token.accessToken = account.access_token;
                token.refreshToken = account.refresh_token;

                token.accessTokenExpires = Date.now() + (account.expires_in ?? 0) * 1000;
            }

            const kTimeOffset = 60 * 1000 // 1 minute

            // If token still valid → return it
            if (Date.now() < (token.accessTokenExpires as number ?? 0) - kTimeOffset) {
                return token;
            }

            // Token expired → refresh it
            return await refreshAccessToken(token as JWTToken);
        },
        session({ session, token }) {
            if (token.sub && session.user) {
                session.user.id = token.sub;
            }
            if (token.idToken) {
                session.idToken = token.idToken as string;
            }
            if (token.accessToken) {
                session.accessToken = token.accessToken as string;
            }
            if (token.refreshToken) {
                session.refreshToken = token.refreshToken as string;
            }
            return session;
        },
    },
    pages: {
        signIn: "/login",
        error: "/",
    },
    session: {
        strategy: "jwt",
    },
});

