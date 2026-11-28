"use client";

import { useMemo } from "react";
import { useFinanceData } from "@/components/dashboard/finance-data";
import { ErrorState, LoadingState } from "@/components/dashboard/states";
import {
	CalendarIcon,
	CloudIcon,
	ClockIcon,
	CreditCardIcon,
	EqualIcon,
	ExpenseArrowIcon,
	IncomeArrowIcon,
	ListIcon,
	TransferArrowIcon,
	type IconProps,
} from "@/components/dashboard/icons";
import { computeStatistics, formatNumber, periodText } from "@/lib/finance-stats";

type Tone = "blue" | "green" | "red" | "purple" | "indigo" | "teal" | "orange";

const TONE_BADGE: Record<Tone, string> = {
	blue: "bg-ios-blue/12 text-ios-blue",
	green: "bg-ios-green/12 text-ios-green",
	red: "bg-ios-red/12 text-ios-red",
	purple: "bg-ios-purple/12 text-ios-purple",
	indigo: "bg-ios-indigo/12 text-ios-indigo",
	teal: "bg-ios-teal/12 text-ios-teal",
	orange: "bg-ios-orange/12 text-ios-orange",
};

const TONE_VALUE: Record<Tone, string> = {
	blue: "text-ios-blue",
	green: "text-ios-green",
	red: "text-ios-red",
	purple: "text-ios-purple",
	indigo: "text-ios-indigo",
	teal: "text-ios-teal",
	orange: "text-ios-orange",
};

/**
 * The "Statistics" tab: a read-only report over the loaded data, mirroring
 * `ios/Afina/Scene/Statistics/StatisticsView.swift` (and its macOS card layout).
 */
export function StatisticsScreen() {
	const { transactions, accounts, loading, error, reload } = useFinanceData();

	const stats = useMemo(
		() => computeStatistics(transactions, accounts),
		[transactions, accounts],
	);

	if (loading) {
		return <LoadingState label="Crunching the numbers…" />;
	}

	if (error) {
		return <ErrorState message={error} onRetry={reload} />;
	}

	return (
		<div className="space-y-6">
			<Section title="Usage" icon={ListIcon} tone="blue">
				<Row icon={ListIcon} tone="blue" label="Operations" value={`${stats.totalTransactions}`} />
				<Divider />
				<Row
					icon={IncomeArrowIcon}
					tone="green"
					label="Income records"
					value={`${stats.incomeTransactions}`}
				/>
				<Divider />
				<Row
					icon={IncomeArrowIcon}
					tone="green"
					label="Income sum"
					value={formatNumber(stats.totalIncome)}
					valueTone="green"
				/>
				<Divider />
				<Row
					icon={ExpenseArrowIcon}
					tone="red"
					label="Expense records"
					value={`${stats.expenseTransactions}`}
				/>
				<Divider />
				<Row
					icon={ExpenseArrowIcon}
					tone="red"
					label="Expense sum"
					value={formatNumber(stats.totalExpense)}
					valueTone="red"
				/>
				<Divider />
				<Row
					icon={TransferArrowIcon}
					tone="purple"
					label="Transfers"
					value={`${stats.transferTransactions}`}
				/>
				<Divider />
				<Row icon={CreditCardIcon} tone="indigo" label="Accounts" value={`${stats.accounts}`} />
				<Divider />
				<Row
					icon={CalendarIcon}
					tone="teal"
					label="Period"
					value={periodText(stats.firstDate, stats.lastDate)}
				/>
				<Divider />
				<Row
					icon={EqualIcon}
					tone="blue"
					label="Total sum"
					value={formatNumber(stats.totalNetSum)}
					valueTone="blue"
					emphasized
				/>
			</Section>

			<Section title="Cloud" icon={CloudIcon} tone="orange">
				<Row
					icon={ClockIcon}
					tone="orange"
					label="Waiting for sync"
					value="0"
					valueTone="orange"
				/>
				<Divider />
				<Row icon={CloudIcon} tone="teal" label="Data source" value="Live API" />
			</Section>
		</div>
	);
}

function Section({
	title,
	icon: Icon,
	tone,
	children,
}: {
	title: string;
	icon: (props: IconProps) => React.ReactElement;
	tone: Tone;
	children: React.ReactNode;
}) {
	return (
		<section>
			<div className={`mb-2 flex items-center gap-1.5 px-1 ${TONE_VALUE[tone]}`}>
				<Icon className="h-3.5 w-3.5" />
				<h2 className="text-[11px] font-semibold uppercase tracking-[0.06em]">{title}</h2>
			</div>
			<div className="overflow-hidden rounded-2xl bg-white shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
				{children}
			</div>
		</section>
	);
}

function Row({
	icon: Icon,
	tone,
	label,
	value,
	valueTone,
	emphasized = false,
}: {
	icon: (props: IconProps) => React.ReactElement;
	tone: Tone;
	label: string;
	value: string;
	valueTone?: Tone;
	emphasized?: boolean;
}) {
	return (
		<div className="flex items-center gap-3 px-4 py-2.5">
			<span
				className={`flex h-6 w-6 shrink-0 items-center justify-center rounded-full ${TONE_BADGE[tone]}`}
			>
				<Icon className="h-3.5 w-3.5" />
			</span>
			<span className="text-[14px] text-[#1c1c1e]">{label}</span>
			<span
				className={`ml-auto text-right text-[14px] tabular-nums ${
					emphasized ? "font-semibold" : "font-medium"
				} ${valueTone ? TONE_VALUE[valueTone] : "text-ios-label2"}`}
			>
				{value}
			</span>
		</div>
	);
}

function Divider() {
	return <div className="ml-[46px] h-px bg-black/[0.06]" />;
}
