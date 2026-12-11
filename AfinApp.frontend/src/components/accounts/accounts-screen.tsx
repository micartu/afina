"use client";

import Link from "next/link";
import { useMemo, useState } from "react";
import type { AccountType } from "@/lib/api/types";
import { useFinanceData } from "@/components/dashboard/finance-data";
import { EmptyState, ErrorState, LoadingState } from "@/components/dashboard/states";
import { ChevronRightIcon, CreditCardIcon, CashIcon } from "@/components/dashboard/icons";
import {
    availableCredit,
    buildAccountSummaries,
    creditCardPosition,
    formatNumber,
    isOverLimit,
    usedFraction,
    type AccountSummary,
} from "@/lib/finance-stats";

const ACCOUNT_KIND_LABEL: Record<AccountType, string> = {
    Checking: "Checking",
    Savings: "Savings",
    Cash: "Cash",
    CreditCard: "Credit card",
    Investment: "Investment",
};

function AccountIcon({ type, className }: { type: AccountType; className?: string }) {
    if (type === "Cash") return <CashIcon className={className} />;
    return <CreditCardIcon className={className} />;
}

/**
 * The "Accounts" tab: every account with its type, operation count and running
 * balance — mirroring `ios/Afina/Scene/Accounts/AccountsView.swift`. Tapping a
 * row opens the account detail screen with its transactions and, for credit
 * cards, the limit position.
 */
export function AccountsScreen() {
    const { accounts, transactions, loading, error, reload } = useFinanceData();
    const [showEmpty, setShowEmpty] = useState(false);

    const summaries = useMemo(
        () => buildAccountSummaries(accounts, transactions),
        [accounts, transactions],
    );

    // Accounts with a zero balance are hidden unless the checkbox is ticked.
    const visibleSummaries = useMemo(
        () => (showEmpty ? summaries : summaries.filter((s) => Math.abs(s.balance) >= 0.001)),
        [summaries, showEmpty],
    );

    if (loading) {
        return <LoadingState label="Loading your accounts…" />;
    }

    if (error) {
        return <ErrorState message={error} onRetry={reload} />;
    }

    if (summaries.length === 0) {
        return (
            <EmptyState
                title="No accounts"
                description="Accounts appear here once they have been created or imported."
                Icon={CreditCardIcon}
            />
        );
    }

    if (visibleSummaries.length === 0) {
        return (
            <EmptyState
                title="No accounts with a balance"
                description="Every account is empty. Tick “Show empty accounts” to list them anyway."
                Icon={CreditCardIcon}
            />
        );
    }

    return (
        <div className="space-y-3">
            <label className="inline-flex cursor-pointer items-center gap-2 px-1 text-[14px] text-ios-label2">
                <input
                    type="checkbox"
                    checked={showEmpty}
                    onChange={(e) => setShowEmpty(e.target.checked)}
                    className="h-4 w-4 accent-ios-blue"
                />
                Show empty accounts
            </label>

            <section className="overflow-hidden rounded-2xl bg-white shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
                <ul className="divide-y divide-black/[0.06]">
                    {visibleSummaries.map((summary) => (
                        <li key={summary.account.id}>
                            <AccountRow summary={summary} />
                        </li>
                    ))}
                </ul>
            </section>
        </div>
    );
}

function AccountRow({ summary }: { summary: AccountSummary }) {
    const { account, transactionsCount, balance } = summary;
    const negative = balance < 0;
    const position = creditCardPosition(account, balance);

    return (
        <Link
            href={`/dashboard/accounts/${account.id}`}
            className="flex items-center gap-3 px-4 py-3 transition-colors hover:bg-black/[0.03] active:bg-black/[0.06]"
        >
            <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-black/[0.06] text-ios-label2">
                <AccountIcon type={account.type} className="h-[18px] w-[18px]" />
            </span>

            <div className="min-w-0 flex-1">
                <p className="truncate text-[15px] font-medium text-[#1c1c1e]">{account.name}</p>
                <p className="truncate text-[13px] text-ios-gray">
                    {ACCOUNT_KIND_LABEL[account.type]} · {transactionsCount}{" "}
                    {transactionsCount === 1 ? "operation" : "operations"}
                </p>
                {position && <CompactCreditPosition position={position} currency={account.currency} />}
            </div>

            <div className="flex shrink-0 items-center gap-1">
                <div
                    className={`whitespace-nowrap text-[15px] font-medium tabular-nums ${negative ? "text-ios-red" : "text-[#1c1c1e]"
                        }`}
                >
                    {formatNumber(balance)} {account.currency}
                </div>
                <ChevronRightIcon className="h-[14px] w-[14px] text-ios-gray" />
            </div>
        </Link>
    );
}

/**
 * One compact credit-position line for the list row: available credit plus a
 * usage progress bar — the compact variant of the iOS `CreditCardPositionView`.
 */
export function CompactCreditPosition({
    position,
    currency,
}: {
    position: NonNullable<ReturnType<typeof creditCardPosition>>;
    currency: string;
}) {
    const available = availableCredit(position);
    const over = isOverLimit(position);

    return (
        <div className="mt-1.5 flex items-center gap-2">
            {available !== null && (
                <>
                    <span className="shrink-0 text-[12px] tabular-nums text-ios-gray">
                        {formatNumber(available)} {currency} available
                    </span>
                    <span className="h-1 min-w-0 flex-1 overflow-hidden rounded-full bg-black/[0.08]">
                        <span
                            className={`block h-full rounded-full ${over ? "bg-ios-red" : "bg-ios-blue"}`}
                            style={{ width: `${usedFraction(position) * 100}%` }}
                        />
                    </span>
                </>
            )}
            {position.debt > 0 && (
                <span className="shrink-0 text-[12px] tabular-nums text-ios-red">
                    debt {formatNumber(position.debt)} {currency}
                </span>
            )}
        </div>
    );
}