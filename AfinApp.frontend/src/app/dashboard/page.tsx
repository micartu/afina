import { auth } from "@/auth";
import { redirect } from "next/navigation";
import Link from "next/link";
import { TransactionsView } from "@/components/transactions/TransactionsView";
import { SecureLogoutButton } from "@/components/auth/secure-logout-button";

export default async function DashboardPage() {
	const session = await auth();

	if (!session) {
		redirect("/login");
	}

	const displayName = session.user?.name || session.user?.email || "there";

	return (
		<div className="min-h-screen bg-gray-50">
			<nav className="border-b border-gray-200 bg-white shadow-sm">
				<div className="mx-auto flex h-16 max-w-7xl items-center justify-between px-4 sm:px-6 lg:px-8">
					<div className="flex items-baseline gap-3">
						<h1 className="text-xl font-semibold text-gray-900">Afina</h1>
						<span className="hidden text-sm text-gray-500 sm:inline">Transactions</span>
					</div>
					<div className="flex items-center gap-4">
						<Link
							href="/dashboard/import"
							data-testid="import-csv-link"
							className="rounded-md border border-gray-300 bg-white px-3 py-1.5 text-sm font-medium text-gray-700 transition-colors hover:bg-gray-50"
						>
							Import CSV
						</Link>
						<span className="hidden text-sm text-gray-600 sm:inline">{displayName}</span>
						<SecureLogoutButton />
					</div>
				</div>
			</nav>

			<main className="mx-auto max-w-7xl px-4 py-8 sm:px-6 lg:px-8">
				<header className="mb-6">
					<h2 className="text-2xl font-bold text-gray-900">Your transactions</h2>
					<p className="mt-1 text-sm text-gray-600">
						All transactions from your family accounts. Use the filter button to narrow the list
						by date range and/or account.
					</p>
				</header>

				<TransactionsView initialAccessToken={session.accessToken} />
			</main>
		</div>
	);
}
