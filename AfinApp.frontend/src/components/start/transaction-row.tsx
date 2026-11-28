"use client";

import type { Transaction } from "@/lib/api/types";
import {
	amountTone,
	formatDate,
	formatSignedAmount,
	type AmountTone,
} from "@/lib/finance-stats";
import { ExpenseArrowIcon, IncomeArrowIcon, TransferArrowIcon } from "@/components/dashboard/icons";

interface TransactionRowProps {
	transaction: Transaction;
	accountName?: string | null;
	currencyCode: string;
}

const TONE_STYLES: Record<AmountTone, { text: string; badge: string }> = {
	income: { text: "text-ios-green", badge: "bg-ios-green/10 text-ios-green" },
	expense: { text: "text-ios-red", badge: "bg-ios-red/10 text-ios-red" },
	transfer: { text: "text-ios-gray", badge: "bg-ios-gray/10 text-ios-gray" },
};

const KIND_LABEL: Record<Transaction["type"], string> = {
	Income: "Income",
	Expense: "Expense",
	Transfer: "Transfer",
};

function KindIcon({ type, className }: { type: Transaction["type"]; className?: string }) {
	if (type === "Income") return <IncomeArrowIcon className={className} />;
	if (type === "Expense") return <ExpenseArrowIcon className={className} />;
	return <TransferArrowIcon className={className} />;
}

/**
 * One operation, laid out like the iOS `TransactionRowView`: a tinted kind
 * badge, the description with date · account, and the signed amount.
 */
export function TransactionRow({ transaction, accountName, currencyCode }: TransactionRowProps) {
	const tone = amountTone(transaction.type);
	const styles = TONE_STYLES[tone];

	return (
		<div className="flex items-center gap-3 px-4 py-3">
			<span
				className={`flex h-9 w-9 shrink-0 items-center justify-center rounded-full ${styles.badge}`}
			>
				<KindIcon type={transaction.type} className="h-[18px] w-[18px]" />
			</span>

			<div className="min-w-0 flex-1">
				<p className="truncate text-[15px] font-normal text-[#1c1c1e]">
					{transaction.description || KIND_LABEL[transaction.type]}
				</p>
				<p className="truncate text-[13px] text-ios-gray">
					{formatDate(transaction.date)}
					{accountName ? ` · ${accountName}` : ""}
				</p>
			</div>

			<div
				className={`shrink-0 whitespace-nowrap text-[15px] font-medium tabular-nums ${styles.text}`}
			>
				{formatSignedAmount(transaction, currencyCode)}
			</div>
		</div>
	);
}
