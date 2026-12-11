import { api } from './api-client'
import {
    normalizeAccount,
    normalizeCategory,
    normalizeTransaction,
    type Account,
    type Category,
    type Family,
    type ImportResult,
    type Transaction,
} from './types'

export const endpoints = {
    transactions: '/api/transactions',
    transactionsImport: '/api/transactions/import',
    accounts: '/api/accounts',
    categories: '/api/categories',
    families: '/api/families',
} as const

export const transactionsApi = {
    getAll(accessToken: string | null): Promise<Transaction[]> {
        // The API serializes C# enums as numbers; normalize onto the string unions.
        return api.get<Transaction[]>(endpoints.transactions, accessToken).then((items) => items.map(normalizeTransaction))
    },
    getById(id: string, accessToken: string | null): Promise<Transaction> {
        return api
            .get<Transaction>(`${endpoints.transactions}/${id}`, accessToken)
            .then(normalizeTransaction)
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
        return api.get<Account[]>(endpoints.accounts, accessToken).then((items) => items.map(normalizeAccount))
    },
}

export const categoriesApi = {
    getAll(accessToken: string | null): Promise<Category[]> {
        return api.get<Category[]>(endpoints.categories, accessToken).then((items) => items.map(normalizeCategory))
    },
}

export const familiesApi = {
    getAll(accessToken: string | null): Promise<Family[]> {
        return api.get<Family[]>(endpoints.families, accessToken)
    },
}
