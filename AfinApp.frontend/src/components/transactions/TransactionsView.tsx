"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import { useSession } from "next-auth/react";
import { accountsApi, categoriesApi, transactionsApi } from "@/lib/api/finance";
import type { Account, Category, Transaction, TransactionFilters } from "@/lib/api/types";
import { filterTransactions, sortByDateDesc } from "@/lib/transactions";
import { FilterPanel } from "./FilterPanel";
import { TransactionsTable } from "./TransactionsTable";

interface TransactionsViewProps {
    /** Access token from the server session used for first paint. */
    initialAccessToken?: string | null;
}

export function TransactionsView({ initialAccessToken }: TransactionsViewProps) {
    const { data: session, status } = useSession();
    const accessToken = session?.accessToken ?? initialAccessToken ?? null;

    const [transactions, setTransactions] = useState<Transaction[]>([]);
    const [accounts, setAccounts] = useState<Account[]>([]);
    const [categories, setCategories] = useState<Category[]>([]);
    const [filters, setFilters] = useState<TransactionFilters>({});
    const [loading, setLoading] = useState(true);
    const [error, setError] = useState<string | null>(null);

    const load = useCallback(async () => {
        if (status === "loading") return;

        try {
            setLoading(true);
            setError(null);

            const [tx, acc, cats] = await Promise.all([
                transactionsApi.getAll(accessToken),
                accountsApi.getAll(accessToken),
                categoriesApi.getAll(accessToken).catch(() => [] as Category[]),
            ]);

            setTransactions(tx);
            setAccounts(acc);
            setCategories(cats);
        } catch (e) {
            setError(e instanceof Error ? e.message : "Could not load your transactions.");
        } finally {
            setLoading(false);
        }
    }, [accessToken, status]);

    useEffect(() => {
        void load();
    }, [load]);

    const visible = useMemo(
        () => sortByDateDesc(filterTransactions(transactions, filters)),
        [transactions, filters]
    );

    const currency = useMemo(() => {
        if (filters.accountId) {
            const acc = accounts.find((a) => a.id === filters.accountId);
            if (acc) return acc.currency;
        }
        return accounts[0]?.currency ?? "USD";
    }, [accounts, filters.accountId]);

    const totals = useMemo(() => {
        let income = 0;
        let expense = 0;
        for (const t of visible) {
            if (t.type === "Income") income += Math.abs(t.amount);
            if (t.type === "Expense") expense += Math.abs(t.amount);
        }
        return { income, expense };
    }, [visible]);

    return (
        <div className="space-y-6">
            <section className="grid gap-4 sm:grid-cols-3">
                <StatCard
                    label="Transactions"
                    value={`${visible.length}`}
                    hint={`${transactions.length} total loaded`}
                />
                <StatCard
                    label="Income"
                    value={new Intl.NumberFormat("en-US", {
                        style: "currency",
                        currency,
                    }).format(totals.income)}
                    tone="positive"
                />
                <StatCard
                    label="Expenses"
                    value={new Intl.NumberFormat("en-US", {
                        style: "currency",
                        currency,
                    }).format(totals.expense)}
                    tone="negative"
                />
            </section>

            <section className="space-y-4">
                <FilterPanel
                    accounts={accounts}
                    value={filters}
                    resultCount={visible.length}
                    onChange={setFilters}
                />

                {loading && (
                    <div
                        data-testid="transactions-loading"
                        className="rounded-lg border border-gray-200 bg-white p-12 text-center text-sm text-gray-500"
                    >
                        Loading your transactions…
                    </div>
                )}

                {error && !loading && (
                    <div
                        data-testid="transactions-error"
                        role="alert"
                        className="flex flex-col gap-3 rounded-lg border border-rose-200 bg-rose-50 p-4 text-sm text-rose-700 sm:flex-row sm:items-center sm:justify-between"
                    >
                        <span>
                            <strong className="font-semibold">Failed to load transactions.</strong>{" "}
                            {error}
                        </span>
                        <button
                            type="button"
                            onClick={() => void load()}
                            className="self-start rounded-md bg-rose-600 px-3 py-1.5 font-medium text-white hover:bg-rose-700"
                        >
                            Retry
                        </button>
                    </div>
                )}

                {!loading && !error && (
                    <TransactionsTable
                        transactions={visible}
                        accounts={accounts}
                        categories={categories}
                        currency={currency}
                    />
                )}
            </section>
        </div>
    );
}

function StatCard({
    label,
    value,
    hint,
    tone = "neutral",
}: {
    label: string;
    value: string;
    hint?: string;
    tone?: "neutral" | "positive" | "negative";
}) {
    const toneClass =
        tone === "positive"
            ? "text-emerald-600"
            : tone === "negative"
              ? "text-rose-600"
              : "text-gray-900";

    return (
        <div className="rounded-lg border border-gray-200 bg-white p-4 shadow-sm">
            <p className="text-xs font-semibold uppercase tracking-wide text-gray-500">{label}</p>
            <p className={`mt-1 text-2xl font-bold tabular-nums ${toneClass}`}>{value}</p>
            {hint && <p className="mt-1 text-xs text-gray-400">{hint}</p>}
        </div>
    );
}
