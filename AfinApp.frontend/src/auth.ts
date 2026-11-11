import NextAuth from "next-auth";
import Keycloak from "next-auth/providers/keycloak";
import { DrizzleAdapter } from "@auth/drizzle-adapter";
import { authDb } from "@/lib/db";
import { JWTToken, refreshAccessToken } from "./refreshAccessToken";

export const { handlers, auth, signIn, signOut } = NextAuth({
    // The adapter must use the Auth.js schema (account.provider/providerAccountId,
    // session.sessionToken, verificationToken.token, user.emailVerified as timestamp).
    adapter: DrizzleAdapter(authDb),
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
                token.accessTokenExpires = account.expires_in
                    ? Date.now() + account.expires_in * 1000
                    : undefined;

                // Fresh sign-in: the tokens we just received are valid, never refresh here.
                // (Refreshing would rebuild the token and drop sub/email/name.)
                return token;
            }

            // No expiry information -> treat the token as valid rather than losing the session.
            if (!token.accessTokenExpires) {
                return token;
            }

            const kTimeOffset = 60 * 1000 // 1 minute

            // If token still valid → return it
            if (Date.now() < (token.accessTokenExpires as number) - kTimeOffset) {
                return token;
            }

            // Token expired → refresh it (keeps sub/email/name so the session survives)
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
