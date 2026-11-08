"use client";

import type { Account, Category, Transaction } from "@/lib/api/types";
import {
    accountName,
    formatDate,
    formatMoney,
    signedAmount,
} from "@/lib/transactions";

interface TransactionsTableProps {
    transactions: Transaction[];
    accounts: Account[];
    categories: Category[];
    /** Currency used for the totals row (defaults to the first account's currency). */
    currency: string;
}

const TYPE_STYLES: Record<Transaction["type"], string> = {
    Income: "bg-emerald-50 text-emerald-700 ring-emerald-200",
    Expense: "bg-rose-50 text-rose-700 ring-rose-200",
    Transfer: "bg-sky-50 text-sky-700 ring-sky-200",
};

export function TransactionsTable({
    transactions,
    accounts,
    categories,
    currency,
}: TransactionsTableProps) {
    const categoryById = new Map(categories.map((c) => [c.id, c]));

    const income = transactions
        .filter((t) => t.type === "Income")
        .reduce((sum, t) => sum + Math.abs(t.amount), 0);
    const expense = transactions
        .filter((t) => t.type === "Expense")
        .reduce((sum, t) => sum + Math.abs(t.amount), 0);

    if (transactions.length === 0) {
        return (
            <div
                data-testid="transactions-empty"
                className="rounded-lg border border-dashed border-gray-300 bg-white p-12 text-center"
            >
                <p className="text-sm font-medium text-gray-900">No transactions found</p>
                <p className="mt-1 text-sm text-gray-500">
                    Try widening the date range or clearing the account filter.
                </p>
            </div>
        );
    }

    return (
        <div
            data-testid="transactions-table"
            className="overflow-x-auto rounded-lg border border-gray-200 bg-white shadow-sm"
        >
            <table className="min-w-full divide-y divide-gray-200 text-sm">
                <thead className="bg-gray-50">
                    <tr>
                        <th scope="col" className="px-4 py-3 text-left font-semibold text-gray-600">
                            Date
                        </th>
                        <th scope="col" className="px-4 py-3 text-left font-semibold text-gray-600">
                            Description
                        </th>
                        <th scope="col" className="px-4 py-3 text-left font-semibold text-gray-600">
                            Account
                        </th>
                        <th scope="col" className="px-4 py-3 text-left font-semibold text-gray-600">
                            Category
                        </th>
                        <th scope="col" className="px-4 py-3 text-left font-semibold text-gray-600">
                            Type
                        </th>
                        <th scope="col" className="px-4 py-3 text-right font-semibold text-gray-600">
                            Amount
                        </th>
                    </tr>
                </thead>
                <tbody className="divide-y divide-gray-100">
                    {transactions.map((t) => {
                        const category = t.categoryId ? categoryById.get(t.categoryId) : undefined;
                        const source = accountName(accounts, t.accountId);
                        const target = accountName(accounts, t.targetAccountId);
                        const signed = signedAmount(t);

                        return (
                            <tr
                                key={t.id}
                                data-testid="transaction-row"
                                data-transaction-id={t.id}
                                className="hover:bg-gray-50"
                            >
                                <td className="whitespace-nowrap px-4 py-3 text-gray-700">
                                    {formatDate(t.date)}
                                </td>
                                <td className="px-4 py-3 font-medium text-gray-900">
                                    {t.description || "—"}
                                </td>
                                <td className="px-4 py-3 text-gray-700">
                                    {source ?? "Unknown account"}
                                    {target ? (
                                        <span className="text-gray-400"> → {target}</span>
                                    ) : null}
                                </td>
                                <td className="px-4 py-3 text-gray-700">
                                    {category ? (
                                        <span className="inline-flex items-center gap-2">
                                            <span
                                                aria-hidden
                                                className="h-2.5 w-2.5 rounded-full"
                                                style={{ backgroundColor: category.hexColor }}
                                            />
                                            {category.name}
                                        </span>
                                    ) : (
                                        <span className="text-gray-400">—</span>
                                    )}
                                </td>
                                <td className="px-4 py-3">
                                    <span
                                        className={`inline-flex rounded-full px-2 py-0.5 text-xs font-medium ring-1 ring-inset ${TYPE_STYLES[t.type]}`}
                                    >
                                        {t.type}
                                    </span>
                                </td>
                                <td
                                    className={`whitespace-nowrap px-4 py-3 text-right font-semibold tabular-nums ${
                                        signed < 0
                                            ? "text-rose-600"
                                            : signed > 0
                                              ? "text-emerald-600"
                                              : "text-gray-700"
                                    }`}
                                >
                                    {signed > 0 ? "+" : ""}
                                    {formatMoney(signed, currency)}
                                </td>
                            </tr>
                        );
                    })}
                </tbody>
                <tfoot className="bg-gray-50">
                    <tr>
                        <td colSpan={5} className="px-4 py-3 text-right font-semibold text-gray-600">
                            Income {formatMoney(income, currency)} · Expenses{" "}
                            {formatMoney(expense, currency)} · Balance
                        </td>
                        <td
                            data-testid="transactions-balance"
                            className={`whitespace-nowrap px-4 py-3 text-right font-bold tabular-nums ${
                                income - expense < 0 ? "text-rose-600" : "text-emerald-600"
                            }`}
                        >
                            {formatMoney(income - expense, currency)}
                        </td>
                    </tr>
                </tfoot>
            </table>
        </div>
    );
}
