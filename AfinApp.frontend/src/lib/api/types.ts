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
    /** Maximum the issuer granted; only a credit card carries one. */
    creditLimit?: number | null;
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

// ---------------------------------------------------------------------------
// Wire-format normalization
// ---------------------------------------------------------------------------

/**
 * The .NET API serializes C# enums as their underlying **numbers** (no
 * `JsonStringEnumConverter` is registered server-side), e.g. `TransactionType`
 * arrives as `0 | 1 | 2`. The iOS app decodes them as `Int` enums; the web
 * client, however, models them as string unions. These helpers map both wire
 * shapes onto the string unions so UI comparisons like `t.type === "Income"`
 * work regardless of which shape the server sends.
 */

const TRANSACTION_TYPE_NAMES: readonly TransactionType[] = ["Income", "Expense", "Transfer"];
const ACCOUNT_TYPE_NAMES: readonly AccountType[] = [
    "Checking",
    "Savings",
    "Cash",
    "CreditCard",
    "Investment",
];

function enumFromWire<T extends string>(names: readonly T[], value: unknown, fallback: T): T {
    if (typeof value === "number" && Number.isInteger(value) && names[value]) {
        return names[value];
    }
    if (typeof value === "string" && (names as readonly string[]).includes(value)) {
        return value as T;
    }
    return fallback;
}

export function normalizeTransactionType(value: unknown): TransactionType {
    return enumFromWire(TRANSACTION_TYPE_NAMES, value, "Transfer");
}

export function normalizeAccountType(value: unknown): AccountType {
    return enumFromWire(ACCOUNT_TYPE_NAMES, value, "Checking");
}

/** Maps a raw API transaction (numeric enum on the wire) onto the typed shape. */
export function normalizeTransaction(raw: Transaction): Transaction {
    return { ...raw, type: normalizeTransactionType(raw.type) };
}

/** Maps a raw API account (numeric enum on the wire) onto the typed shape. */
export function normalizeAccount(raw: Account): Account {
    return { ...raw, type: normalizeAccountType(raw.type) };
}

/** Maps a raw API category (numeric enum on the wire) onto the typed shape. */
export function normalizeCategory(raw: Category): Category {
    return { ...raw, type: normalizeTransactionType(raw.type) };
}
