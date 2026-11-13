/**
 * Base URL of the .NET API service.
 *
 * When running through Aspire, `APISERVICE_HTTP` is injected into the Next.js process, but it
 * is *not* a `NEXT_PUBLIC_*` variable, so it never reaches the browser bundle. Server-side code
 * can read it directly; client components must be handed the resolved value by a server
 * component (or use `NEXT_PUBLIC_APISERVICE_HTTP`, which is inlined at build time).
 *
 * The final fallback is the API's default development URL (see
 * AfinApp.ApiService/Properties/launchSettings.json).
 */
export const DEFAULT_API_URL = "http://localhost:5455";

export const APIEndpoint =
    process.env.APISERVICE_HTTP ??
    process.env.NEXT_PUBLIC_APISERVICE_HTTP ??
    DEFAULT_API_URL;

/**
 * Browser-visible API base URL.
 *
 * Deliberately reads only `NEXT_PUBLIC_*` so that a client bundle can be configured
 * independently of whatever the Next.js server process happens to have in its environment.
 */
export const PublicApiEndpoint =
    process.env.NEXT_PUBLIC_APISERVICE_HTTP ?? DEFAULT_API_URL;
