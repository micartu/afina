"use client";

import Link from "next/link";
import { useMemo } from "react";
import type { AccountType } from "@/lib/api/types";
import { useFinanceData } from "@/components/dashboard/finance-data";
import { EmptyState, ErrorState, LoadingState } from "@/components/dashboard/states";
import {
	CashIcon,
	ChevronRightIcon,
	CreditCardIcon,
} from "@/components/dashboard/icons";
import { TransactionRow } from "@/components/start/transaction-row";
import {
	availableCredit,
	buildAccountSummaries,
	creditCardPosition,
	formatNumber,
	isOverLimit,
	sortByDateDesc,
	usedFraction,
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
 * The account detail screen: header card with the account info (type, balance,
 * opening balance and — for credit cards — the limit position) followed by the
 * account's operations, mirroring `ios/Afina/Scene/Account/AccountView.swift`.
 */
export function AccountDetailScreen({ accountId }: { accountId: string }) {
	const { accounts, transactions, loading, error, reload } = useFinanceData();

	const summaries = useMemo(
		() => buildAccountSummaries(accounts, transactions),
		[accounts, transactions],
	);

	const accountTransactions = useMemo(
		() => sortByDateDesc(transactions.filter((t) => t.accountId === accountId)),
		[transactions, accountId],
	);

	if (loading) {
		return <LoadingState label="Loading the account…" />;
	}

	if (error) {
		return <ErrorState message={error} onRetry={reload} />;
	}

	const summary = summaries.find((s) => s.account.id === accountId);

	if (!summary) {
		return (
			<EmptyState
				title="Account not found"
				description="This account no longer exists or was never imported."
				Icon={CreditCardIcon}
			/>
		);
	}

	const { account, transactionsCount, balance } = summary;
	const position = creditCardPosition(account, balance);

	return (
		<div className="space-y-4">
			<Link
				href="/dashboard/accounts"
				className="inline-flex items-center gap-1 text-[15px] font-medium text-ios-blue"
			>
				<ChevronRightIcon className="h-[14px] w-[14px] rotate-180" />
				Accounts
			</Link>

			<section className="overflow-hidden rounded-2xl bg-white shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
				<div className="flex items-center gap-3 px-4 pb-3 pt-4">
					<span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-black/[0.06] text-ios-label2">
						<AccountIcon type={account.type} className="h-[22px] w-[22px]" />
					</span>
					<div className="min-w-0 flex-1">
						<p className="truncate text-[17px] font-semibold text-[#1c1c1e]">{account.name}</p>
						<p className="truncate text-[13px] text-ios-gray">
							{ACCOUNT_KIND_LABEL[account.type]} · {transactionsCount}{" "}
							{transactionsCount === 1 ? "operation" : "operations"}
						</p>
					</div>
					<div
						className={`shrink-0 whitespace-nowrap text-[17px] font-semibold tabular-nums ${
							balance < 0 ? "text-ios-red" : "text-[#1c1c1e]"
						}`}
					>
						{formatNumber(balance)} {account.currency}
					</div>
				</div>

				<dl className="divide-y divide-black/[0.06] border-t border-black/[0.06] text-[14px]">
					<InfoRow label="Opening balance">
						{formatNumber(account.initialBalance)} {account.currency}
					</InfoRow>
					{position && <CreditPositionRows position={position} currency={account.currency} />}
				</dl>
			</section>

			<section className="overflow-hidden rounded-2xl bg-white shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
				{accountTransactions.length === 0 ? (
					<p className="px-4 py-6 text-center text-[14px] text-ios-gray">
						No operations on this account yet.
					</p>
				) : (
					<ul className="divide-y divide-black/[0.06]">
						{accountTransactions.map((transaction) => (
							<li key={transaction.id}>
								<TransactionRow
									transaction={transaction}
									currencyCode={account.currency}
								/>
							</li>
						))}
					</ul>
				)}
			</section>
		</div>
	);
}

function InfoRow({ label, children }: { label: string; children: React.ReactNode }) {
	return (
		<div className="flex items-center justify-between gap-3 px-4 py-2.5">
			<dt className="text-ios-gray">{label}</dt>
			<dd className="tabular-nums text-[#1c1c1e]">{children}</dd>
		</div>
	);
}

/**
 * The credit card position rows inside the header card — the full variant of
 * the iOS `CreditCardPositionView`: available credit with a usage bar, current
 * debt and the recorded credit limit.
 */
function CreditPositionRows({
	position,
	currency,
}: {
	position: NonNullable<ReturnType<typeof creditCardPosition>>;
	currency: string;
}) {
	const available = availableCredit(position);
	const over = isOverLimit(position);

	return (
		<>
			{available !== null && (
				<div className="px-4 py-2.5">
					<div className="flex items-center justify-between gap-3">
						<span className="text-ios-gray">Available credit</span>
						<span className={`tabular-nums ${over ? "text-ios-red" : "text-[#1c1c1e]"}`}>
							{formatNumber(available)} {currency}
						</span>
					</div>
					<div className="mt-2 h-1 overflow-hidden rounded-full bg-black/[0.08]">
						<div
							className={`h-full rounded-full ${over ? "bg-ios-red" : "bg-ios-blue"}`}
							style={{ width: `${usedFraction(position) * 100}%` }}
						/>
					</div>
					{over && (
						<p className="mt-1.5 text-[12px] text-ios-red">Credit limit exceeded</p>
					)}
				</div>
			)}
			<InfoRow label="Current debt">
				<span className={position.debt > 0 ? "text-ios-red" : "text-ios-gray"}>
					{formatNumber(position.debt)} {currency}
				</span>
			</InfoRow>
			{position.limit !== null && (
				<InfoRow label="Credit limit">
					{formatNumber(position.limit)} {currency}
				</InfoRow>
			)}
		</>
	);
}