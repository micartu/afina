"use client";

import { CHART_RANGES, type ChartRange } from "@/lib/finance-stats";

interface RangePickerProps {
	selected: ChartRange;
	onSelect: (range: ChartRange) => void;
}

/**
 * Horizontally scrolling pill selector for the money-flow interval, matching
 * the iOS `RangePicker`.
 */
export function RangePicker({ selected, onSelect }: RangePickerProps) {
	return (
		<div className="-mx-4 overflow-x-auto px-4 [scrollbar-width:none] [&::-webkit-scrollbar]:hidden">
			<div className="flex w-max gap-2">
				{CHART_RANGES.map((range) => {
					const active = selected === range.value;
					return (
						<button
							key={range.value}
							type="button"
							aria-pressed={active}
							onClick={() => onSelect(range.value)}
							className={`rounded-full px-3.5 py-1.5 text-[13px] font-medium transition-colors ${
								active
									? "bg-ios-blue text-white"
									: "bg-black/[0.06] text-[#1c1c1e] hover:bg-black/[0.1]"
							}`}
						>
							{range.label}
						</button>
					);
				})}
			</div>
		</div>
	);
}
