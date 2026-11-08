/**
 * Base URL of the .NET API service.
 *
 * When running through Aspire, `APISERVICE_HTTP` is injected into the Next.js process.
 * It is not a `NEXT_PUBLIC_*` variable, so it is only available on the server — for the
 * browser we therefore fall back to `NEXT_PUBLIC_APISERVICE_HTTP` and finally to the
 * API's default development URL (see AfinApp.ApiService/Properties/launchSettings.json).
 */
const DEFAULT_API_URL = "http://localhost:5455";

export const APIEndpoint =
    process.env.APISERVICE_HTTP ??
    process.env.NEXT_PUBLIC_APISERVICE_HTTP ??
    DEFAULT_API_URL;
