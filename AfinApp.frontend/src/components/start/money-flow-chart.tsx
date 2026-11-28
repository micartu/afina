"use client";

import type { FlowBucket } from "@/lib/finance-stats";

interface MoneyFlowChartProps {
	buckets: FlowBucket[];
	currencyCode: string;
}

const CHART_HEIGHT = 120;
const MAX_LABELS = 6;

/**
 * Bar diagram with income bars growing up (green) and expenses growing down
 * (red) from a shared zero line — the web counterpart of the SwiftUI
 * `MoneyFlowChart`.
 */
export function MoneyFlowChart({ buckets, currencyCode }: MoneyFlowChartProps) {
	const maxValue = Math.max(
		...buckets.map((b) => b.income),
		...buckets.map((b) => b.expense),
		1,
	);

	const half = CHART_HEIGHT / 2;
	const count = Math.max(buckets.length, 1);
	const step = Math.max(Math.floor(count / MAX_LABELS), 1);

	return (
		<section
			data-testid="money-flow-chart"
			className="rounded-2xl bg-white p-4 shadow-[0_1px_2px_rgba(0,0,0,0.04)]"
			aria-label={`Money flow for ${currencyCode}`}
		>
			<div className="flex items-center justify-between pb-3">
				<h2 className="text-[13px] font-semibold uppercase tracking-wide text-ios-gray">
					Money flow
				</h2>
				<div className="flex items-center gap-3 text-[11px] text-ios-gray">
					<span className="inline-flex items-center gap-1">
						<span className="h-2 w-2 rounded-full bg-ios-green" /> Income
					</span>
					<span className="inline-flex items-center gap-1">
						<span className="h-2 w-2 rounded-full bg-ios-red" /> Expenses
					</span>
				</div>
			</div>

			<div className="relative" style={{ height: CHART_HEIGHT }}>
				{/* zero line */}
				<div className="absolute inset-x-0 top-1/2 z-0 h-px bg-black/10" />

				<div className="relative z-10 flex h-full items-stretch gap-[3px]">
					{buckets.map((bucket) => {
						const incomeHeight =
							bucket.income > 0 ? Math.max((bucket.income / maxValue) * (half - 2), 2) : 0;
						const expenseHeight =
							bucket.expense > 0 ? Math.max((bucket.expense / maxValue) * (half - 2), 2) : 0;

						return (
							<div key={bucket.id} className="relative flex flex-1 flex-col">
								<div className="flex flex-1 items-end justify-center">
									<div
										className="w-full rounded-t-[2px] bg-ios-green"
										style={{ height: `${incomeHeight}px` }}
										title={`${bucket.title}: +${bucket.income.toFixed(2)}`}
									/>
								</div>
								<div className="flex flex-1 items-start justify-center">
									<div
										className="w-full rounded-b-[2px] bg-ios-red"
										style={{ height: `${expenseHeight}px` }}
										title={`${bucket.title}: -${bucket.expense.toFixed(2)}`}
									/>
								</div>
							</div>
						);
					})}
				</div>
			</div>

			<div className="mt-1 flex gap-[3px]">
				{buckets.map((bucket, index) => (
					<div key={bucket.id} className="flex-1 text-center text-[9px] leading-none text-ios-gray">
						{index % step === 0 ? bucket.title : "\u00a0"}
					</div>
				))}
			</div>
		</section>
	);
}
