import { api } from './api-client'
import type { Account, Category, Family, Transaction } from './types'

export const endpoints = {
    transactions: '/api/transactions',
    accounts: '/api/accounts',
    categories: '/api/categories',
    families: '/api/families',
} as const

export const transactionsApi = {
    getAll(accessToken: string | null): Promise<Transaction[]> {
        return api.get<Transaction[]>(endpoints.transactions, accessToken)
    },
    getById(id: string, accessToken: string | null): Promise<Transaction> {
        return api.get<Transaction>(`${endpoints.transactions}/${id}`, accessToken)
    },
}

export const accountsApi = {
    getAll(accessToken: string | null): Promise<Account[]> {
        return api.get<Account[]>(endpoints.accounts, accessToken)
    },
}

export const categoriesApi = {
    getAll(accessToken: string | null): Promise<Category[]> {
        return api.get<Category[]>(endpoints.categories, accessToken)
    },
}

export const familiesApi = {
    getAll(accessToken: string | null): Promise<Family[]> {
        return api.get<Family[]>(endpoints.families, accessToken)
    },
}
