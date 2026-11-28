import type { SVGProps } from "react";

/**
 * Lightweight inline replacements for the SF Symbols used throughout the iOS
 * app. Keeping them as plain SVG makes them themeable with `currentColor` and
 * avoids pulling in an icon dependency.
 */

export type IconProps = SVGProps<SVGSVGElement> & { filled?: boolean };

const base = {
	fill: "none",
	stroke: "currentColor",
	strokeWidth: 1.9,
	strokeLinecap: "round" as const,
	strokeLinejoin: "round" as const,
	viewBox: "0 0 24 24",
};

export function HomeIcon({ filled, ...props }: IconProps) {
	return (
		<svg {...base} fill={filled ? "currentColor" : "none"} {...props}>
			<path d="M3.5 10.5 12 3.5l8.5 7" />
			<path d="M5.5 9.5V20h13V9.5" fill={filled ? "currentColor" : "none"} />
			{filled ? null : <path d="M9.5 20v-5.5h5V20" />}
		</svg>
	);
}

export function CreditCardIcon({ filled, ...props }: IconProps) {
	return (
		<svg {...base} {...props}>
			<rect x="2.5" y="5" width="19" height="14" rx="3" fill={filled ? "currentColor" : "none"} />
			{filled ? null : (
				<>
					<path d="M2.5 9.5h19" />
					<path d="M6 15h4" />
				</>
			)}
		</svg>
	);
}

export function ChartIcon({ filled, ...props }: IconProps) {
	return (
		<svg {...base} {...props}>
			<path d="M4 20V10" strokeWidth={filled ? 3 : 1.9} />
			<path d="M9.5 20V4" strokeWidth={filled ? 3 : 1.9} />
			<path d="M15 20v-7" strokeWidth={filled ? 3 : 1.9} />
			<path d="M20.5 20V7" strokeWidth={filled ? 3 : 1.9} />
		</svg>
	);
}

export function GearIcon({ filled, ...props }: IconProps) {
	return (
		<svg {...base} {...props}>
			<circle cx="12" cy="12" r="3.2" fill={filled ? "currentColor" : "none"} />
			<path d="M19.4 13.5a7.8 7.8 0 0 0 0-3l1.6-1.2-1.8-3.1-1.9.8a7.7 7.7 0 0 0-2.6-1.5L14.4 3h-4.8l-.3 2.5A7.7 7.7 0 0 0 6.7 7l-1.9-.8L3 9.3l1.6 1.2a7.8 7.8 0 0 0 0 3L3 14.7l1.8 3.1 1.9-.8a7.7 7.7 0 0 0 2.6 1.5l.3 2.5h4.8l.3-2.5a7.7 7.7 0 0 0 2.6-1.5l1.9.8 1.8-3.1-1.6-1.2Z" />
		</svg>
	);
}

export function SearchIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<circle cx="10.5" cy="10.5" r="6.5" />
			<path d="m20 20-3.8-3.8" />
		</svg>
	);
}

export function CloseIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<path d="M6 6l12 12M18 6 6 18" />
		</svg>
	);
}

export function PlusIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<path d="M12 5v14M5 12h14" />
		</svg>
	);
}

export function ImportIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<path d="M12 3v11" />
			<path d="m7.5 9.5 4.5 4.5 4.5-4.5" />
			<path d="M5 20h14" />
		</svg>
	);
}

export function IncomeArrowIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<path d="M18 6 7 17" />
			<path d="M7 9v8h8" />
		</svg>
	);
}

export function ExpenseArrowIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<path d="M6 18 17 7" />
			<path d="M17 15V7H9" />
		</svg>
	);
}

export function TransferArrowIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<path d="M4 8h13" />
			<path d="m14 5 3 3-3 3" />
			<path d="M20 16H7" />
			<path d="m10 13-3 3 3 3" />
		</svg>
	);
}

export function CashIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<rect x="2.5" y="6" width="19" height="12" rx="2.5" />
			<circle cx="12" cy="12" r="2.5" />
			<path d="M6 12h.01M18 12h.01" />
		</svg>
	);
}

export function ListIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<path d="M8 6h13M8 12h13M8 18h13" />
			<path d="M3.5 6h.01M3.5 12h.01M3.5 18h.01" />
		</svg>
	);
}

export function CalendarIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<rect x="3.5" y="5" width="17" height="16" rx="2.5" />
			<path d="M3.5 9.5h17M8 3v4M16 3v4" />
		</svg>
	);
}

export function EqualIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<path d="M5 9h14M5 15h14" />
		</svg>
	);
}

export function CloudIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<path d="M7 18a4 4 0 0 1-.5-7.97A5.5 5.5 0 0 1 17.3 9.5 3.5 3.5 0 0 1 17 18H7Z" />
		</svg>
	);
}

export function ClockIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<circle cx="12" cy="12" r="8.5" />
			<path d="M12 7.5V12l3 2" />
		</svg>
	);
}

export function LogoutIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<path d="M14 4h4a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2h-4" />
			<path d="M10 8l-4 4 4 4M6 12h10" />
		</svg>
	);
}

export function LanguageIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<circle cx="12" cy="12" r="9" />
			<path d="M3.5 12h17M12 3a15 15 0 0 1 0 18M12 3a15 15 0 0 0 0 18" />
		</svg>
	);
}

export function ChevronRightIcon(props: IconProps) {
	return (
		<svg {...base} {...props}>
			<path d="m9 5 7 7-7 7" />
		</svg>
	);
}
