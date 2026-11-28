"use client";

import {
	createContext,
	useCallback,
	useContext,
	useEffect,
	useState,
	type ReactNode,
} from "react";
import { useSession } from "next-auth/react";
import { accountsApi, categoriesApi, transactionsApi } from "@/lib/api/finance";
import type { Account, Category, Transaction } from "@/lib/api/types";

interface FinanceDataValue {
	transactions: Transaction[];
	accounts: Account[];
	categories: Category[];
	loading: boolean;
	error: string | null;
	reload: () => void;
}

const FinanceDataContext = createContext<FinanceDataValue | null>(null);

interface FinanceDataProviderProps {
	children: ReactNode;
	/** Access token from the server session, used for the first paint. */
	initialAccessToken?: string | null;
}

/**
 * Loads accounts, transactions and categories once and shares them with every
 * dashboard tab through context. This mirrors the shared `FinanceCache` the iOS
 * app injects into all of its scenes.
 */
export function FinanceDataProvider({ children, initialAccessToken }: FinanceDataProviderProps) {
	const { data: session, status } = useSession();
	const accessToken = session?.accessToken ?? initialAccessToken ?? null;

	const [transactions, setTransactions] = useState<Transaction[]>([]);
	const [accounts, setAccounts] = useState<Account[]>([]);
	const [categories, setCategories] = useState<Category[]>([]);
	const [loading, setLoading] = useState(true);
	const [error, setError] = useState<string | null>(null);

	const load = useCallback(async () => {
		if (status === "loading") return;

		try {
			setLoading(true);
			setError(null);

			const [tx, acc, cats] = await Promise.all([
				transactionsApi.getAll(accessToken),
				accountsApi.getAll(accessToken),
				categoriesApi.getAll(accessToken).catch(() => [] as Category[]),
			]);

			setTransactions(tx);
			setAccounts(acc);
			setCategories(cats);
		} catch (e) {
			setError(e instanceof Error ? e.message : "Could not load your data.");
		} finally {
			setLoading(false);
		}
	}, [accessToken, status]);

	useEffect(() => {
		void load();
	}, [load]);

	return (
		<FinanceDataContext.Provider
			value={{ transactions, accounts, categories, loading, error, reload: load }}
		>
			{children}
		</FinanceDataContext.Provider>
	);
}

export function useFinanceData(): FinanceDataValue {
	const ctx = useContext(FinanceDataContext);
	if (!ctx) {
		throw new Error("useFinanceData must be used inside a FinanceDataProvider.");
	}
	return ctx;
}
