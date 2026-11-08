import type { Account, Transaction, TransactionFilters } from './api/types'

/** Local calendar day of an ISO timestamp / date string, as YYYY-MM-DD. */
export function toDayKey(date: string | Date): string {
    const d = typeof date === 'string' ? new Date(date) : date
    if (Number.isNaN(d.getTime())) return ''
    const month = `${d.getMonth() + 1}`.padStart(2, '0')
    const day = `${d.getDate()}`.padStart(2, '0')
    return `${d.getFullYear()}-${month}-${day}`
}

export function filterTransactions(
    transactions: Transaction[],
    filters: TransactionFilters
): Transaction[] {
    const { from, to, accountId } = filters

    return transactions.filter((t) => {
        if (accountId) {
            // A transfer touches both the source and the target account.
            const matchesAccount = t.accountId === accountId || t.targetAccountId === accountId
            if (!matchesAccount) return false
        }

        if (from || to) {
            const day = toDayKey(t.date)
            if (!day) return false
            if (from && day < from) return false
            if (to && day > to) return false
        }

        return true
    })
}

export function sortByDateDesc(transactions: Transaction[]): Transaction[] {
    return [...transactions].sort(
        (a, b) => new Date(b.date).getTime() - new Date(a.date).getTime()
    )
}

export function accountName(accounts: Account[], id: string | null): string | null {
    if (!id) return null
    return accounts.find((a) => a.id === id)?.name ?? null
}

export function formatMoney(amount: number, currency: string): string {
    try {
        return new Intl.NumberFormat('en-US', {
            style: 'currency',
            currency: currency || 'USD',
            minimumFractionDigits: 2,
        }).format(amount)
    } catch {
        return `${amount.toFixed(2)} ${currency}`
    }
}

export function formatDate(date: string): string {
    const d = new Date(date)
    if (Number.isNaN(d.getTime())) return '—'
    return new Intl.DateTimeFormat('en-GB', {
        year: 'numeric',
        month: 'short',
        day: '2-digit',
    }).format(d)
}

export function signedAmount(transaction: Transaction): number {
    switch (transaction.type) {
        case 'Income':
            return Math.abs(transaction.amount)
        case 'Expense':
            return -Math.abs(transaction.amount)
        default:
            return transaction.amount
    }
}

export function hasActiveFilters(filters: TransactionFilters): boolean {
    return Boolean(filters.from || filters.to || filters.accountId)
}
