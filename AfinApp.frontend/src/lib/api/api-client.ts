import { config } from './config'
import { getSession } from "next-auth/react";

const API_URL = config.apiUrl

type HttpMethod = 'GET' | 'POST' | 'PUT' | 'DELETE'

async function request<T>(
    method: HttpMethod,
    endpoint: string,
    accessToken: string | null,
    data?: unknown,
    retry = true
): Promise<T> {
    const url = `${API_URL}${endpoint}`

    const headers: Record<string, string> = {
        'Content-Type': 'application/json',
    }

    if (accessToken) {
        headers.Authorization = `Bearer ${accessToken}`
    }

    const response = await fetch(url, {
        method,
        headers,
        body: data ? JSON.stringify(data) : undefined,
        cache: 'no-store',
    })

    if (response.status === 401 && retry) {
        // Ask next-auth for a refreshed token (triggers the jwt callback) and retry once.
        const session = await getSession()

        if (!session?.accessToken) {
            throw new Error("Session expired. Please log in again.")
        }

        return request<T>(method, endpoint, session.accessToken, data, false)
    }

    if (!response.ok) {
        const body = await response.text().catch(() => '')
        throw new Error(
            `API error: ${response.status} ${response.statusText}${body ? ` – ${body}` : ''}`
        )
    }

    // Handle empty responses (e.g. DELETE)
    if (response.status === 204) {
        return undefined as T
    }

    return response.json()
}

export const api = {
    get<T>(endpoint: string, accessToken: string | null): Promise<T> {
        return request<T>('GET', endpoint, accessToken)
    },

    post<T>(endpoint: string, accessToken: string | null, data: unknown): Promise<T> {
        return request<T>('POST', endpoint, accessToken, data)
    },

    put<T>(endpoint: string, accessToken: string | null, data: unknown): Promise<T> {
        return request<T>('PUT', endpoint, accessToken, data)
    },

    delete(endpoint: string, accessToken: string | null): Promise<void> {
        return request<void>('DELETE', endpoint, accessToken)
    },
}
