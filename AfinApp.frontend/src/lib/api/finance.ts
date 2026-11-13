import { api } from './api-client'
import type { Account, Category, Family, ImportResult, Transaction } from './types'

export const endpoints = {
    transactions: '/api/transactions',
    transactionsImport: '/api/transactions/import',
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
    /**
     * Imports the raw CSV export. Posts `ImportTransactionsRequest { csv }` as JSON to
     * `POST /api/transactions/import` (see AfinApp.ApiService/Features/Transactions).
     */
    importCsv(csv: string, accessToken: string | null): Promise<ImportResult> {
        return api.post<ImportResult>(endpoints.transactionsImport, accessToken, { csv })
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
