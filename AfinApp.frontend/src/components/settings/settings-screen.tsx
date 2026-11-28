"use client";

import Link from "next/link";
import { useSession } from "next-auth/react";
import { SecureLogoutButton } from "@/components/auth/secure-logout-button";
import {
	ChevronRightIcon,
	CloudIcon,
	ImportIcon,
	LanguageIcon,
	LogoutIcon,
	type IconProps,
} from "@/components/dashboard/icons";

/**
 * The "Settings" tab. Mirrors `ios/Afina/Scene/Settings/SettingsView.swift`:
 * signed-in identity, sync/import actions and sign out.
 */
export function SettingsScreen() {
	const { data: session } = useSession();
	const identity = session?.user?.name || session?.user?.email || "Signed in";

	return (
		<div className="space-y-6">
			<section>
				<SectionHeader title="Account" />
				<div className="overflow-hidden rounded-2xl bg-white shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
					<div className="flex items-center gap-3 px-4 py-3">
						<span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-ios-blue/12 text-[15px] font-semibold text-ios-blue">
							{identity.charAt(0).toUpperCase()}
						</span>
						<div className="min-w-0">
							<p className="text-[11px] font-medium uppercase tracking-wide text-ios-gray">
								Signed in as
							</p>
							<p className="truncate text-[15px] text-[#1c1c1e]">{identity}</p>
						</div>
					</div>
				</div>
			</section>

			<section>
				<SectionHeader title="Data" />
				<div className="overflow-hidden rounded-2xl bg-white shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
					<NavRow href="/dashboard/import" icon={ImportIcon} tone="blue" label="Import CSV" />
					<Divider />
					<InfoRow icon={CloudIcon} tone="teal" label="Sync with the cloud" value="Live API" />
				</div>
			</section>

			<section>
				<SectionHeader title="Interface language" />
				<div className="overflow-hidden rounded-2xl bg-white shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
					<InfoRow icon={LanguageIcon} tone="indigo" label="Language" value="English" />
				</div>
			</section>

			<section>
				<SectionHeader title="Session" />
				<div className="flex items-center justify-between overflow-hidden rounded-2xl bg-white px-4 py-3 shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
					<span className="flex items-center gap-3">
						<span className="flex h-6 w-6 shrink-0 items-center justify-center rounded-full bg-ios-red/12 text-ios-red">
							<LogoutIcon className="h-3.5 w-3.5" />
						</span>
						<span className="text-[15px] font-medium text-ios-red">Sign out</span>
					</span>
					<SecureLogoutButton label="Sign out" />
				</div>
			</section>

			<p className="pt-1 text-center text-[12px] text-ios-gray">Afina · web frontend</p>
		</div>
	);
}

function SectionHeader({ title }: { title: string }) {
	return (
		<h2 className="mb-2 px-1 text-[11px] font-semibold uppercase tracking-[0.06em] text-ios-gray">
			{title}
		</h2>
	);
}

const TONE_BADGE: Record<string, string> = {
	blue: "bg-ios-blue/12 text-ios-blue",
	teal: "bg-ios-teal/12 text-ios-teal",
	indigo: "bg-ios-indigo/12 text-ios-indigo",
};

function Badge({ icon: Icon, tone }: { icon: (props: IconProps) => React.ReactElement; tone: string }) {
	return (
		<span
			className={`flex h-6 w-6 shrink-0 items-center justify-center rounded-full ${TONE_BADGE[tone] ?? ""}`}
		>
			<Icon className="h-3.5 w-3.5" />
		</span>
	);
}

function NavRow({
	href,
	icon,
	tone,
	label,
}: {
	href: string;
	icon: (props: IconProps) => React.ReactElement;
	tone: string;
	label: string;
}) {
	return (
		<Link href={href} className="flex items-center gap-3 px-4 py-3 transition-colors hover:bg-black/[0.02]">
			<Badge icon={icon} tone={tone} />
			<span className="text-[15px] text-[#1c1c1e]">{label}</span>
			<ChevronRightIcon className="ml-auto h-4 w-4 text-ios-gray" />
		</Link>
	);
}

function InfoRow({
	icon,
	tone,
	label,
	value,
}: {
	icon: (props: IconProps) => React.ReactElement;
	tone: string;
	label: string;
	value: string;
}) {
	return (
		<div className="flex items-center gap-3 px-4 py-3">
			<Badge icon={icon} tone={tone} />
			<span className="text-[15px] text-[#1c1c1e]">{label}</span>
			<span className="ml-auto text-[15px] text-ios-label2">{value}</span>
		</div>
	);
}

function Divider() {
	return <div className="ml-[46px] h-px bg-black/[0.06]" />;
}
