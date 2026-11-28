"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import type { ReactNode } from "react";
import { FinanceDataProvider } from "./finance-data";
import { TabBar } from "./tab-bar";
import { ImportIcon } from "./icons";

interface DashboardShellProps {
	children: ReactNode;
	initialAccessToken?: string | null;
}

interface ScreenMeta {
	eyebrow: string;
	title: string;
}

function screenMeta(pathname: string): ScreenMeta {
	if (pathname === "/dashboard") return { eyebrow: "Afina", title: "Start" };
	if (pathname.startsWith("/dashboard/accounts")) return { eyebrow: "Afina", title: "Accounts" };
	if (pathname.startsWith("/dashboard/statistics")) return { eyebrow: "Afina", title: "Statistics" };
	if (pathname.startsWith("/dashboard/settings")) return { eyebrow: "Afina", title: "Settings" };
	if (pathname.startsWith("/dashboard/import")) return { eyebrow: "Afina", title: "Import" };
	return { eyebrow: "Afina", title: "Start" };
}

/**
 * App frame that reproduces the iOS navigation: a translucent large-title bar
 * at the top and the bottom tab bar, with shared finance data provided to all
 * screens.
 */
export function DashboardShell({ children, initialAccessToken }: DashboardShellProps) {
	const pathname = usePathname();
	const { eyebrow, title } = screenMeta(pathname);

	return (
		<FinanceDataProvider initialAccessToken={initialAccessToken}>
			<div className="min-h-screen bg-ios-grouped text-[#1c1c1e]">
				<div className="mx-auto flex min-h-screen w-full max-w-3xl flex-col">
					<header className="sticky top-0 z-20 border-b border-black/[0.06] bg-ios-grouped/80 backdrop-blur-xl">
						<div className="flex items-end justify-between gap-3 px-4 pb-2 pt-3">
							<div className="min-w-0">
								<p className="text-[11px] font-semibold uppercase tracking-[0.08em] text-ios-gray">
									{eyebrow}
								</p>
								<h1 className="truncate text-[28px] font-bold leading-tight tracking-tight">
									{title}
								</h1>
							</div>
							<Link
								href="/dashboard/import"
								aria-label="Import CSV"
								className="mb-1 inline-flex h-9 w-9 items-center justify-center rounded-full bg-black/[0.06] text-ios-blue transition-colors hover:bg-black/[0.1]"
							>
								<ImportIcon className="h-[18px] w-[18px]" />
							</Link>
						</div>
					</header>

					<main className="flex-1 px-4 pb-28 pt-4">{children}</main>
				</div>
				<TabBar />
			</div>
		</FinanceDataProvider>
	);
}
