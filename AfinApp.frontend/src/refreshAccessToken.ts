export interface JWTToken {
    idToken?: string;
    accessToken?: string;
    accessTokenExpires?: number;
    refreshToken?: string;
    error?: "RefreshAccessTokenError";
    // Session payload – must be preserved, otherwise the user ends up logged out.
    sub?: string;
    name?: string | null;
    email?: string | null;
    picture?: string | null;
    [key: string]: unknown;
}

export async function refreshAccessToken(token: JWTToken) {
    try {
        const response = await fetch(
            `${process.env.KEYCLOAK_URL}/realms/${process.env.KEYCLOAK_REALM}/protocol/openid-connect/token`,
            {
                method: "POST",
                headers: {
                    "Content-Type": "application/x-www-form-urlencoded",
                },
                body: new URLSearchParams({
                    client_id: process.env.KEYCLOAK_CLIENT_ID!,
                    client_secret: process.env.KEYCLOAK_CLIENT_SECRET!,
                    grant_type: "refresh_token",
                    refresh_token: token.refreshToken ?? '',
                }),
            }
        );

        const refreshedTokens = await response.json();

        if (!response.ok) throw refreshedTokens;

        if (!refreshedTokens.access_token) {
            throw new Error("Token endpoint returned no access_token");
        }

        // Spread the previous token first: sub/email/name and the id token must survive,
        // they are what auth() uses to consider the user logged in.
        return {
            ...token,
            accessToken: refreshedTokens.access_token,
            accessTokenExpires: Date.now() + (refreshedTokens.expires_in ?? 300) * 1000,
            refreshToken: refreshedTokens.refresh_token ?? token.refreshToken,
            idToken: refreshedTokens.id_token ?? token.idToken,
            error: undefined,
        };
    } catch (error) {
        console.error("RefreshAccessTokenError", error);

        // Keep the rest of the payload intact – Auth.js encodes whatever we return.
        return {
            ...token,
            error: "RefreshAccessTokenError" as const,
        };
    }
}
