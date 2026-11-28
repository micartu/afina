"use client";

import type { IconProps } from "./icons";

export function LoadingState({ label = "Loading…" }: { label?: string }) {
	return (
		<div
			data-testid="loading-state"
			className="flex flex-col items-center justify-center gap-3 rounded-2xl bg-white px-6 py-16 text-center"
		>
			<span className="h-6 w-6 animate-spin rounded-full border-2 border-ios-gray/30 border-t-ios-blue" />
			<p className="text-sm text-ios-gray">{label}</p>
		</div>
	);
}

export function ErrorState({ message, onRetry }: { message: string; onRetry?: () => void }) {
	return (
		<div
			data-testid="error-state"
			role="alert"
			className="flex flex-col gap-3 rounded-2xl bg-white p-5 text-sm"
		>
			<div>
				<p className="font-semibold text-ios-red">Something went wrong</p>
				<p className="mt-1 text-ios-label2">{message}</p>
			</div>
			{onRetry && (
				<button
					type="button"
					onClick={onRetry}
					className="self-start rounded-full bg-ios-blue px-4 py-1.5 text-sm font-medium text-white transition-opacity hover:opacity-90"
				>
					Try again
				</button>
			)}
		</div>
	);
}

export function EmptyState({
	title,
	description,
	Icon,
}: {
	title: string;
	description?: string;
	Icon?: (props: IconProps) => React.ReactElement;
}) {
	return (
		<div
			data-testid="empty-state"
			className="flex flex-col items-center justify-center gap-2 rounded-2xl bg-white px-6 py-14 text-center"
		>
			{Icon && (
				<span className="mb-1 flex h-12 w-12 items-center justify-center rounded-full bg-black/[0.06] text-ios-gray">
					<Icon className="h-6 w-6" />
				</span>
			)}
			<p className="text-[15px] font-semibold text-[#1c1c1e]">{title}</p>
			{description && <p className="max-w-xs text-[13px] text-ios-gray">{description}</p>}
		</div>
	);
}
