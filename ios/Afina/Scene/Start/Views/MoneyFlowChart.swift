//
//  MoneyFlowChart.swift
//  Afina
//

import SwiftUI

/// ~100pt tall bar diagram: income bars grow up (green), expenses grow down (red).
struct MoneyFlowChart: View {
    let buckets: [FlowBucket]
    let currencyCode: String

    private let barsHeight: CGFloat = 100

    private var maxValue: Double {
        max(buckets.map(\.income).max() ?? 0, buckets.map(\.expense).max() ?? 0, 1)
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { proxy in
                let half = proxy.size.height / 2
                let count = max(buckets.count, 1)
                let spacing: CGFloat = buckets.count > 20 ? 1 : 3
                let barWidth = max((proxy.size.width - spacing * CGFloat(count - 1)) / CGFloat(count), 1)

                ZStack(alignment: .center) {
                    // zero line
                    Rectangle()
                        .fill(Color.secondary.opacity(0.25))
                        .frame(height: 1)

                    HStack(alignment: .center, spacing: spacing) {
                        ForEach(buckets) { bucket in
                            VStack(spacing: 0) {
                                Spacer(minLength: 0)
                                Rectangle()
                                    .fill(.green)
                                    .frame(
                                        height: bucket.income > 0
                                            ? max(CGFloat(bucket.income / maxValue) * (half - 2), 2)
                                            : 0
                                    )
                                Spacer()
                                    .frame(height: 0)
                                Rectangle()
                                    .fill(.red)
                                    .frame(
                                        height: bucket.expense > 0
                                            ? max(CGFloat(bucket.expense / maxValue) * (half - 2), 2)
                                            : 0
                                    )
                                Spacer(minLength: 0)
                            }
                            .frame(width: barWidth)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                        }
                    }
                }
            }
            .frame(height: barsHeight)
            .accessibilityIdentifier("start.chart")

            HStack(spacing: 0) {
                ForEach(axisTitles) { item in
                    Text(item.title)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private struct AxisTitle: Identifiable {
        let id: Int
        let title: String
    }

    /// only a handful of labels fit under the bars
    private var axisTitles: [AxisTitle] {
        guard !buckets.isEmpty else { return [] }
        let maxLabels = 6
        let step = max(buckets.count / maxLabels, 1)
        return buckets.enumerated().compactMap { index, bucket in
            guard index % step == 0 else { return nil }
            return AxisTitle(id: index, title: bucket.title)
        }
    }
}
