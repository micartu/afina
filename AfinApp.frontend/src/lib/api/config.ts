import { APIEndpoint } from '@/constants'

export const config = {
    apiUrl: APIEndpoint,
    environment: process.env.NODE_ENV || 'development',
    isDevelopment: process.env.NODE_ENV === 'development',
    isProduction: process.env.NODE_ENV === 'production',
} as const
