import type { Account, Transaction } from "./api/types";

/**
 * Pure helpers that mirror the computations of the iOS app
 * (`ios/Afina/Scene/Start/Store/StartViewState.swift` and
 * `ios/Afina/Scene/Statistics/Store/StatisticsViewState.swift`).
 *
 * Everything here is framework agnostic so it can be unit tested and reused by
 * any of the dashboard screens.
 */

export type ChartRange =
	| "currentMonth"
	| "lastMonth"
	| "lastThreeMonths"
	| "currentYear"
	| "lastYear";

export interface RangeOption {
	value: ChartRange;
	label: string;
}

/** The range buttons under the bar diagram, in the same order as iOS. */
export const CHART_RANGES: RangeOption[] = [
	{ value: "currentMonth", label: "This month" },
	{ value: "lastMonth", label: "Last month" },
	{ value: "lastThreeMonths", label: "3 months" },
	{ value: "currentYear", label: "This year" },
	{ value: "lastYear", label: "Last year" },
];

export interface DateInterval {
	/** Inclusive start. */
	start: Date;
	/** Exclusive end. */
	end: Date;
}

function startOfMonth(date: Date): Date {
	return new Date(date.getFullYear(), date.getMonth(), 1, 0, 0, 0, 0);
}

function addMonths(date: Date, months: number): Date {
	return new Date(date.getFullYear(), date.getMonth() + months, 1, 0, 0, 0, 0);
}

function addDays(date: Date, days: number): Date {
	const next = new Date(date);
	next.setDate(next.getDate() + days);
	return next;
}

/** The interval shown by the diagram and used to filter the operations. */
export function rangeInterval(range: ChartRange, now: Date = new Date()): DateInterval {
	switch (range) {
		case "currentMonth": {
			const start = startOfMonth(now);
			return { start, end: addMonths(start, 1) };
		}
		case "lastMonth": {
			const start = addMonths(startOfMonth(now), -1);
			return { start, end: addMonths(start, 1) };
		}
		case "lastThreeMonths": {
			const start = addMonths(startOfMonth(now), -2);
			return { start, end: addMonths(startOfMonth(now), 1) };
		}
		case "currentYear": {
			const start = new Date(now.getFullYear(), 0, 1, 0, 0, 0, 0);
			return { start, end: new Date(now.getFullYear() + 1, 0, 1, 0, 0, 0, 0) };
		}
		case "lastYear": {
			const start = new Date(now.getFullYear() - 1, 0, 1, 0, 0, 0, 0);
			return { start, end: new Date(now.getFullYear(), 0, 1, 0, 0, 0, 0) };
		}
	}
}

/** `true` when `date` falls inside the interval (start inclusive, end exclusive). */
export function isWithin(date: Date, interval: DateInterval): boolean {
	return date.getTime() >= interval.start.getTime() && date.getTime() < interval.end.getTime();
}

function toDate(value: string | Date): Date {
	return typeof value === "string" ? new Date(value) : value;
}

export function filterByRange(transactions: Transaction[], range: ChartRange, now: Date = new Date()): Transaction[] {
	const interval = rangeInterval(range, now);
	return transactions.filter((t) => {
		const date = toDate(t.date);
		return !Number.isNaN(date.getTime()) && isWithin(date, interval);
	});
}

/** Case-insensitive text search over the fields a user can reasonably type. */
export function matchesQuery(transaction: Transaction, query: string): boolean {
	const q = query.trim().toLowerCase();
	if (!q) return true;
	const haystack = [transaction.description, transaction.type, formatDate(transaction.date)]
		.join(" ")
		.toLowerCase();
	return haystack.includes(q);
}

export function sortByDateDesc(transactions: Transaction[]): Transaction[] {
	return [...transactions].sort((a, b) => toDate(b.date).getTime() - toDate(a.date).getTime());
}

// ---------------------------------------------------------------------------
// Money flow diagram buckets
// ---------------------------------------------------------------------------

export interface FlowBucket {
	id: string;
	date: Date;
	title: string;
	income: number;
	expense: number;
	net: number;
}

const MONTH_SHORT = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

function bucketComponent(range: ChartRange): "day" | "month" {
	return range === "currentYear" || range === "lastYear" ? "month" : "day";
}

function samePeriod(a: Date, b: Date, component: "day" | "month"): boolean {
	if (component === "day") {
		return (
			a.getFullYear() === b.getFullYear() &&
			a.getMonth() === b.getMonth() &&
			a.getDate() === b.getDate()
		);
	}
	return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth();
}

/**
 * Groups transactions into one bucket per day / month so empty periods stay
 * visible, exactly like the iOS `StartViewState.makeBuckets`.
 */
export function buildFlowBuckets(
	transactions: Transaction[],
	range: ChartRange,
	now: Date = new Date(),
): FlowBucket[] {
	const interval = rangeInterval(range, now);
	const component = bucketComponent(range);

	const buckets: FlowBucket[] = [];
	let cursor = new Date(interval.start);
	while (cursor.getTime() < interval.end.getTime()) {
		const title =
			component === "day" ? `${cursor.getDate()}` : MONTH_SHORT[cursor.getMonth()];
		buckets.push({
			id: `${cursor.getFullYear()}-${cursor.getMonth()}-${cursor.getDate()}`,
			date: new Date(cursor),
			title,
			income: 0,
			expense: 0,
			net: 0,
		});
		cursor = component === "day" ? addDays(cursor, 1) : addMonths(cursor, 1);
	}

	for (const t of transactions) {
		const date = toDate(t.date);
		if (Number.isNaN(date.getTime()) || !isWithin(date, interval)) continue;
		const index = buckets.findIndex((b) => samePeriod(b.date, date, component));
		if (index < 0) continue;

		if (t.type === "Income") buckets[index].income += Math.abs(t.amount);
		else if (t.type === "Expense") buckets[index].expense += Math.abs(t.amount);
		// Transfers move money between accounts; they are not income or expense.
	}

	for (const b of buckets) b.net = b.income - b.expense;
	return buckets;
}

// ---------------------------------------------------------------------------
// Totals & statistics
// ---------------------------------------------------------------------------

export interface IncomeExpenseTotals {
	income: number;
	expense: number;
	net: number;
}

export function sumIncomeExpense(transactions: Transaction[]): IncomeExpenseTotals {
	let income = 0;
	let expense = 0;
	for (const t of transactions) {
		if (t.type === "Income") income += Math.abs(t.amount);
		else if (t.type === "Expense") expense += Math.abs(t.amount);
	}
	return { income, expense, net: income - expense };
}

export interface AccountSummary {
	account: Account;
	transactionsCount: number;
	balance: number;
}

/**
 * Balance = opening balance + the signed amount of every transaction on that
 * account (positive for income, negative for expense — see the .NET entity).
 */
export function buildAccountSummaries(accounts: Account[], transactions: Transaction[]): AccountSummary[] {
	const byAccount = new Map<string, Transaction[]>();
	for (const t of transactions) {
		const list = byAccount.get(t.accountId);
		if (list) list.push(t);
		else byAccount.set(t.accountId, [t]);
	}

	return accounts.map((account) => {
		const items = byAccount.get(account.id) ?? [];
		const balance = account.initialBalance + items.reduce((sum, t) => sum + t.amount, 0);
		return { account, transactionsCount: items.length, balance };
	});
}

export interface FinanceStatistics {
	totalTransactions: number;
	incomeTransactions: number;
	expenseTransactions: number;
	transferTransactions: number;
	accounts: number;
	totalIncome: number;
	totalExpense: number;
	totalNetSum: number;
	firstDate: Date | null;
	lastDate: Date | null;
}

export function computeStatistics(transactions: Transaction[], accounts: Account[]): FinanceStatistics {
	let incomeTransactions = 0;
	let expenseTransactions = 0;
	let transferTransactions = 0;
	let totalIncome = 0;
	let totalExpense = 0;
	let firstDate: Date | null = null;
	let lastDate: Date | null = null;

	for (const t of transactions) {
		if (t.type === "Income") {
			incomeTransactions += 1;
			totalIncome += Math.abs(t.amount);
		} else if (t.type === "Expense") {
			expenseTransactions += 1;
			totalExpense += Math.abs(t.amount);
		} else {
			transferTransactions += 1;
		}

		const date = toDate(t.date);
		if (!Number.isNaN(date.getTime())) {
			if (!firstDate || date < firstDate) firstDate = date;
			if (!lastDate || date > lastDate) lastDate = date;
		}
	}

	return {
		totalTransactions: transactions.length,
		incomeTransactions,
		expenseTransactions,
		transferTransactions,
		accounts: accounts.length,
		totalIncome,
		totalExpense,
		totalNetSum: totalIncome - totalExpense,
		firstDate,
		lastDate,
	};
}

// ---------------------------------------------------------------------------
// Formatting (matches the iOS NumberFormatter configuration)
// ---------------------------------------------------------------------------

/**
 * Space-grouped decimal formatting with at most two fraction digits. Integer
 * values drop the decimals so `1000` renders as `1 000`, not `1 000.00`.
 */
export function formatNumber(value: number): string {
	try {
		const text = new Intl.NumberFormat("en-US", {
			maximumFractionDigits: 2,
			minimumFractionDigits: Number.isInteger(value) ? 0 : 2,
		}).format(value);
		return text.replace(/,/g, " ");
	} catch {
		return value.toFixed(2);
	}
}

/** "+1 234.50 EUR" / "−89.00 EUR" style amount with the currency code appended. */
export function formatSignedAmount(transaction: Transaction, currencyCode: string): string {
	const sign = transaction.amount < 0 ? "\u2212" : "+";
	return `${sign}${formatNumber(Math.abs(transaction.amount))} ${currencyCode}`;
}

/**
 * "8 Nov 2026" — mirrors SwiftUI's `.dateTime.day().month().year()`.
 */
export function formatDate(value: string | Date): string {
	const d = toDate(value);
	if (Number.isNaN(d.getTime())) return "—";
	return new Intl.DateTimeFormat("en-GB", {
		day: "numeric",
		month: "short",
		year: "numeric",
	}).format(d);
}

/** Medium date used by the statistics period row. */
export function formatPeriodDate(date: Date): string {
	return new Intl.DateTimeFormat("en-GB", {
		year: "numeric",
		month: "short",
		day: "numeric",
	}).format(date);
}

export function periodText(firstDate: Date | null, lastDate: Date | null): string {
	if (!firstDate || !lastDate) return "No data";
	return `${formatPeriodDate(firstDate)} – ${formatPeriodDate(lastDate)}`;
}

export type AmountTone = "income" | "expense" | "transfer";

export function amountTone(type: Transaction["type"]): AmountTone {
	switch (type) {
		case "Income":
			return "income";
		case "Expense":
			return "expense";
		default:
			return "transfer";
	}
}
