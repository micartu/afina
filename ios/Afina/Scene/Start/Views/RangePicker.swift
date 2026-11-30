//
//  RangePicker.swift
//  Afina
//

import SwiftUI

struct RangePicker: View {
    /// `nil` while the filter sheet shows a custom period: no range is on then
    let selected: ChartRange?
    let onSelect: (ChartRange) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ChartRange.allCases) { range in
                    Button {
                        onSelect(range)
                    } label: {
                        Text(range.title)
                            .font(.footnote.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule().fill(
                                    selected == range
                                        ? AnyShapeStyle(.tint)
                                        : AnyShapeStyle(Color.secondary.opacity(0.15))
                                )
                            )
                            .foregroundStyle(selected == range ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("start.range.\(range.rawValue)")
                }
            }
            .padding(.horizontal, 16)
        }
    }
}
