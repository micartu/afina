"use client";

import { useMemo, useState } from "react";
import { useFinanceData } from "@/components/dashboard/finance-data";
import { EmptyState, ErrorState, LoadingState } from "@/components/dashboard/states";
import { CloseIcon, ListIcon, SearchIcon } from "@/components/dashboard/icons";
import {
	buildFlowBuckets,
	filterByRange,
	formatNumber,
	matchesQuery,
	sortByDateDesc,
	sumIncomeExpense,
	type ChartRange,
	type IncomeExpenseTotals,
} from "@/lib/finance-stats";
import { MoneyFlowChart } from "./money-flow-chart";
import { RangePicker } from "./range-picker";
import { TransactionRow } from "./transaction-row";

/**
 * The "Start" tab: search, income / expense / net totals, the money-flow
 * diagram, the range selector and the list of operations — mirroring
 * `ios/Afina/Scene/Start/StartView.swift`.
 */
export function StartScreen() {
	const { transactions, accounts, loading, error, reload } = useFinanceData();

	const [range, setRange] = useState<ChartRange>("currentMonth");
	const [query, setQuery] = useState("");

	const currency = accounts[0]?.currency ?? "EUR";

	const accountsById = useMemo(
		() => new Map(accounts.map((account) => [account.id, account])),
		[accounts],
	);

	/**
	 * Range first, then the search query — the query feeds *everything* below
	 * (totals, money-flow diagram and the operations list), so typing a filter
	 * immediately reshapes the chart.
	 */
	const filtered = useMemo(() => {
		const inRange = filterByRange(transactions, range);
		return query.trim() ? inRange.filter((t) => matchesQuery(t, query)) : inRange;
	}, [transactions, range, query]);

	const totals = useMemo<IncomeExpenseTotals>(() => sumIncomeExpense(filtered), [filtered]);

	const buckets = useMemo(() => buildFlowBuckets(filtered, range), [filtered, range]);

	const visible = useMemo(() => sortByDateDesc(filtered), [filtered]);

	if (loading) {
		return <LoadingState label="Loading your transactions…" />;
	}

	if (error) {
		return <ErrorState message={error} onRetry={reload} />;
	}

	return (
		<div className="space-y-4">
			{/* Search */}
			<div className="relative">
				<SearchIcon className="pointer-events-none absolute left-3 top-1/2 h-[18px] w-[18px] -translate-y-1/2 text-ios-gray" />
				<input
					type="search"
					value={query}
					onChange={(e) => setQuery(e.target.value)}
					placeholder="Search operations"
					aria-label="Search operations"
					className="w-full rounded-xl bg-black/[0.06] py-2.5 pl-10 pr-10 text-[15px] text-[#1c1c1e] placeholder:text-ios-gray focus:bg-black/[0.08] focus:outline-none"
				/>
				{query && (
					<button
						type="button"
						aria-label="Clear search"
						onClick={() => setQuery("")}
						className="absolute right-3 top-1/2 -translate-y-1/2 text-ios-gray hover:text-ios-label2"
					>
						<CloseIcon className="h-[16px] w-[16px]" />
					</button>
				)}
			</div>

			{/* Totals */}
			<div className="grid grid-cols-3 gap-2.5">
				<Total label="Income" value={`${formatNumber(totals.income)} ${currency}`} tone="income" />
				<Total
					label="Expenses"
					value={`${formatNumber(totals.expense)} ${currency}`}
					tone="expense"
				/>
				<Total label="Net" value={`${formatNumber(totals.net)} ${currency}`} tone="neutral" />
			</div>

			{/* Money flow diagram */}
			<MoneyFlowChart buckets={buckets} currencyCode={currency} />

			{/* Range selector */}
			<RangePicker selected={range} onSelect={setRange} />

			{/* Operations */}
			<section className="overflow-hidden rounded-2xl bg-white shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
				<div className="flex items-center justify-between border-b border-black/[0.06] px-4 py-2.5">
					<h2 className="text-[13px] font-semibold uppercase tracking-wide text-ios-gray">
						Operations
					</h2>
					<span className="text-[13px] text-ios-gray">
						{visible.length} {visible.length === 1 ? "item" : "items"}
					</span>
				</div>

				{visible.length === 0 ? (
					<EmptyState
						title="No operations match"
						description="Pick a wider range or clear the search to see more."
						Icon={ListIcon}
					/>
				) : (
					<ul className="divide-y divide-black/[0.06]">
						{visible.map((transaction) => (
							<li key={transaction.id}>
								<TransactionRow
									transaction={transaction}
									accountName={accountsById.get(transaction.accountId)?.name}
									currencyCode={currency}
								/>
							</li>
						))}
					</ul>
				)}
			</section>
		</div>
	);
}

function Total({
	label,
	value,
	tone,
}: {
	label: string;
	value: string;
	tone: "income" | "expense" | "neutral";
}) {
	const toneClass =
		tone === "income" ? "text-ios-green" : tone === "expense" ? "text-ios-red" : "text-[#1c1c1e]";

	return (
		<div className="rounded-2xl bg-white px-3 py-2.5 shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
			<p className="text-[11px] font-medium text-ios-gray">{label}</p>
			<p
				className={`mt-0.5 truncate text-[15px] font-semibold tabular-nums ${toneClass}`}
				title={value}
			>
				{value}
			</p>
		</div>
	);
}
