export type TransactionType = "Income" | "Expense" | "Transfer";

export type AccountType = "Checking" | "Savings" | "Cash" | "CreditCard" | "Investment";

export interface Transaction {
    id: string;
    /** Keycloak subject of the user who owns the row; always the signed-in user. */
    ownerId: string;
    accountId: string;
    categoryId: string | null;
    actorUserId: string | null;
    amount: number;
    date: string;
    description: string;
    type: TransactionType;
    targetAccountId: string | null;
}

export interface Account {
    id: string;
    familyId: string;
    /** Keycloak subject of the user who owns the row; always the signed-in user. */
    ownerId: string;
    name: string;
    type: AccountType;
    currency: string;
    initialBalance: number;
}

export interface Category {
    id: string;
    /** Keycloak subject of the user who owns the row; always the signed-in user. */
    ownerId: string;
    name: string;
    type: TransactionType;
    hexColor: string;
}

export interface Family {
    id: string;
    /** Keycloak subject of the user who owns the row; always the signed-in user. */
    ownerId: string;
    name: string;
}

export interface TransactionFilters {
    /** Inclusive lower bound (YYYY-MM-DD) */
    from?: string;
    /** Inclusive upper bound (YYYY-MM-DD) */
    to?: string;
    accountId?: string;
}

/** Mirrors AfinApp.ApiService/Features/Transactions/TransactionImportBuilder.cs `ImportResult`. */
export interface ImportResult {
    imported: number;
    skipped: number;
    transfers: number;
    errors: string[];
}

export const TRANSACTION_TYPE_LABELS: Record<TransactionType, string> = {
    Income: "Income",
    Expense: "Expense",
    Transfer: "Transfer",
};
