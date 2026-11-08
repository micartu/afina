"use client";

import { useState } from "react";
import type { Account, TransactionFilters } from "@/lib/api/types";
import { hasActiveFilters, toDayKey } from "@/lib/transactions";

interface FilterPanelProps {
    accounts: Account[];
    value: TransactionFilters;
    resultCount: number;
    onChange: (filters: TransactionFilters) => void;
}

export function FilterPanel({ accounts, value, resultCount, onChange }: FilterPanelProps) {
    const [open, setOpen] = useState(false);
    const active = hasActiveFilters(value);

    const update = (patch: Partial<TransactionFilters>) => {
        onChange({ ...value, ...patch });
    };

    const reset = () => onChange({});

    return (
        <div className="space-y-3">
            <div className="flex flex-wrap items-center gap-3">
                <button
                    type="button"
                    data-testid="filter-toggle"
                    aria-expanded={open}
                    aria-controls="transaction-filter-panel"
                    onClick={() => setOpen((o) => !o)}
                    className="inline-flex items-center gap-2 rounded-md border border-gray-300 bg-white px-4 py-2 text-sm font-medium text-gray-700 shadow-sm transition-colors hover:bg-gray-50"
                >
                    <svg
                        aria-hidden
                        viewBox="0 0 20 20"
                        fill="currentColor"
                        className="h-4 w-4 text-gray-500"
                    >
                        <path d="M2.5 4.5A1 1 0 0 1 3.5 3.5h13a1 1 0 0 1 .78 1.63l-5.03 6.2v4.42a1 1 0 0 1-.55.9l-2.5 1.25A1 1 0 0 1 7.75 17v-5.67l-5.03-6.2a1 1 0 0 1-.22-.63Z" />
                    </svg>
                    Filters
                    {active && (
                        <span className="rounded-full bg-blue-600 px-2 py-0.5 text-xs font-semibold text-white">
                            active
                        </span>
                    )}
                </button>

                {active && (
                    <button
                        type="button"
                        data-testid="filter-reset"
                        onClick={reset}
                        className="text-sm text-blue-600 hover:text-blue-800"
                    >
                        Clear filters
                    </button>
                )}

                <span data-testid="filter-result-count" className="text-sm text-gray-500">
                    {resultCount} transaction{resultCount === 1 ? "" : "s"}
                </span>
            </div>

            {open && (
                <div
                    id="transaction-filter-panel"
                    data-testid="filter-panel"
                    className="grid gap-4 rounded-lg border border-gray-200 bg-white p-4 shadow-sm sm:grid-cols-2 lg:grid-cols-4"
                >
                    <label className="flex flex-col gap-1 text-sm">
                        <span className="font-medium text-gray-700">From date</span>
                        <input
                            type="date"
                            data-testid="filter-from"
                            value={value.from ?? ""}
                            max={value.to ?? undefined}
                            onChange={(e) => update({ from: e.target.value || undefined })}
                            className="rounded-md border border-gray-300 px-3 py-2 text-gray-900 outline-none focus:border-blue-500 focus:ring-2 focus:ring-blue-100"
                        />
                    </label>

                    <label className="flex flex-col gap-1 text-sm">
                        <span className="font-medium text-gray-700">To date</span>
                        <input
                            type="date"
                            data-testid="filter-to"
                            value={value.to ?? ""}
                            min={value.from ?? undefined}
                            onChange={(e) => update({ to: e.target.value || undefined })}
                            className="rounded-md border border-gray-300 px-3 py-2 text-gray-900 outline-none focus:border-blue-500 focus:ring-2 focus:ring-blue-100"
                        />
                    </label>

                    <label className="flex flex-col gap-1 text-sm">
                        <span className="font-medium text-gray-700">Account</span>
                        <select
                            data-testid="filter-account"
                            value={value.accountId ?? ""}
                            onChange={(e) => update({ accountId: e.target.value || undefined })}
                            className="rounded-md border border-gray-300 px-3 py-2 text-gray-900 outline-none focus:border-blue-500 focus:ring-2 focus:ring-blue-100"
                        >
                            <option value="">All accounts</option>
                            {accounts.map((a) => (
                                <option key={a.id} value={a.id}>
                                    {a.name} ({a.currency})
                                </option>
                            ))}
                        </select>
                    </label>

                    <div className="flex flex-col gap-1 text-sm">
                        <span className="font-medium text-gray-700">Quick range</span>
                        <div className="flex gap-2">
                            <button
                                type="button"
                                data-testid="filter-quick-this-month"
                                onClick={() => {
                                    const now = new Date();
                                    const first = new Date(now.getFullYear(), now.getMonth(), 1);
                                    update({ from: toDayKey(first), to: toDayKey(now) });
                                }}
                                className="rounded-md border border-gray-300 px-3 py-2 text-xs font-medium text-gray-700 hover:bg-gray-50"
                            >
                                This month
                            </button>
                            <button
                                type="button"
                                data-testid="filter-quick-last-30"
                                onClick={() => {
                                    const now = new Date();
                                    const past = new Date();
                                    past.setDate(now.getDate() - 30);
                                    update({ from: toDayKey(past), to: toDayKey(now) });
                                }}
                                className="rounded-md border border-gray-300 px-3 py-2 text-xs font-medium text-gray-700 hover:bg-gray-50"
                            >
                                Last 30 days
                            </button>
                        </div>
                    </div>
                </div>
            )}
        </div>
    );
}
