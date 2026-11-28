"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import {
	ChartIcon,
	CreditCardIcon,
	GearIcon,
	HomeIcon,
	type IconProps,
} from "./icons";

type TabDefinition = {
	href: string;
	label: string;
	Icon: (props: IconProps) => React.ReactElement;
	/** Reached only by an exact path match (the index tab). */
	exact?: boolean;
};

const TABS: TabDefinition[] = [
	{ href: "/dashboard", label: "Start", Icon: HomeIcon, exact: true },
	{ href: "/dashboard/accounts", label: "Accounts", Icon: CreditCardIcon },
	{ href: "/dashboard/statistics", label: "Statistics", Icon: ChartIcon },
	{ href: "/dashboard/settings", label: "Settings", Icon: GearIcon },
];

export function isTabActive(pathname: string, tab: TabDefinition): boolean {
	return tab.exact ? pathname === tab.href : pathname.startsWith(tab.href);
}

/**
 * iOS-style bottom tab bar shared by every dashboard screen.
 */
export function TabBar() {
	const pathname = usePathname();

	return (
		<nav
			aria-label="Primary"
			className="fixed inset-x-0 bottom-0 z-30 border-t border-black/[0.08] bg-white/85 backdrop-blur-xl"
			style={{ paddingBottom: "env(safe-area-inset-bottom)" }}
		>
			<ul className="mx-auto flex max-w-3xl items-stretch justify-around px-2">
				{TABS.map((tab) => {
					const active = isTabActive(pathname, tab);
					const Icon = tab.Icon;
					return (
						<li key={tab.href} className="flex-1">
							<Link
								href={tab.href}
								aria-current={active ? "page" : undefined}
								className={`flex flex-col items-center gap-1 py-1.5 text-[11px] font-medium transition-colors ${
									active ? "text-ios-blue" : "text-ios-gray"
								}`}
							>
								<Icon filled={active} className="h-[26px] w-[26px]" />
								<span>{tab.label}</span>
							</Link>
						</li>
					);
				})}
			</ul>
		</nav>
	);
}
