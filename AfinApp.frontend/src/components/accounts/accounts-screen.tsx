"use client";

import { useMemo } from "react";
import type { AccountType } from "@/lib/api/types";
import { useFinanceData } from "@/components/dashboard/finance-data";
import { EmptyState, ErrorState, LoadingState } from "@/components/dashboard/states";
import { CreditCardIcon, CashIcon } from "@/components/dashboard/icons";
import { buildAccountSummaries, formatNumber, type AccountSummary } from "@/lib/finance-stats";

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
 * balance — mirroring `ios/Afina/Scene/Accounts/AccountsView.swift`.
 */
export function AccountsScreen() {
	const { accounts, transactions, loading, error, reload } = useFinanceData();

	const summaries = useMemo(
		() => buildAccountSummaries(accounts, transactions),
		[accounts, transactions],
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

	return (
		<section className="overflow-hidden rounded-2xl bg-white shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
			<ul className="divide-y divide-black/[0.06]">
				{summaries.map((summary) => (
					<li key={summary.account.id}>
						<AccountRow summary={summary} />
					</li>
				))}
			</ul>
		</section>
	);
}

function AccountRow({ summary }: { summary: AccountSummary }) {
	const { account, transactionsCount, balance } = summary;
	const negative = balance < 0;

	return (
		<div className="flex items-center gap-3 px-4 py-3">
			<span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-black/[0.06] text-ios-label2">
				<AccountIcon type={account.type} className="h-[18px] w-[18px]" />
			</span>

			<div className="min-w-0 flex-1">
				<p className="truncate text-[15px] font-medium text-[#1c1c1e]">{account.name}</p>
				<p className="truncate text-[13px] text-ios-gray">
					{ACCOUNT_KIND_LABEL[account.type]} · {transactionsCount}{" "}
					{transactionsCount === 1 ? "operation" : "operations"}
				</p>
			</div>

			<div className={`shrink-0 whitespace-nowrap text-[15px] font-medium tabular-nums ${negative ? "text-ios-red" : "text-[#1c1c1e]"}`}>
				{formatNumber(balance)} {account.currency}
			</div>
		</div>
	);
}