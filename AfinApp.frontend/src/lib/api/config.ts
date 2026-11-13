import { PublicApiEndpoint } from '@/constants'

export const config = {
    // `api-client` runs in the browser, so the API URL must come from a NEXT_PUBLIC_* variable;
    // the server-only `APISERVICE_HTTP` is not readable from a client bundle.
    apiUrl: PublicApiEndpoint,
    environment: process.env.NODE_ENV || 'development',
    isDevelopment: process.env.NODE_ENV === 'development',
    isProduction: process.env.NODE_ENV === 'production',
} as const
