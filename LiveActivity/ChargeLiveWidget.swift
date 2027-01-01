import ActivityKit
import SwiftUI
import WidgetKit

@main
struct ChargeLiveWidget: Widget {
    private let spark = Color(red: 0.53, green: 0.91, blue: 1)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ChargeActivityAttributes.self) { context in
            HStack(spacing: 14) {
                Image(systemName: context.isStale ? "clock.arrow.circlepath" : "bolt.fill")
                    .font(.title2)
                    .foregroundStyle(spark)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text("MTR Charge").font(.headline)
                    status(context)
                    estimate(context)
                }
                Spacer(minLength: 4)
                percentage(context.state.level)
                    .font(.system(.title, design: .rounded, weight: .bold))
            }
            .padding(16)
            .foregroundStyle(.white)
            .activityBackgroundTint(Color(red: 0.07, green: 0.10, blue: 0.24))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("Charge", systemImage: "bolt.fill").foregroundStyle(spark)
                        .font(.subheadline.weight(.semibold))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    percentage(context.state.level)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(value: Double(context.state.level), total: 100).tint(spark)
                        HStack {
                            status(context)
                            Spacer()
                            if let target = context.state.target {
                                Text("Target \(target)%").font(.caption)
                            }
                        }
                        estimate(context)
                    }
                }
            } compactLeading: {
                Image(systemName: context.isStale ? "clock" : "bolt.fill").foregroundStyle(spark)
                    .accessibilityLabel(context.isStale ? "Last sampled charge" : "MTR Charge")
            } compactTrailing: {
                percentage(context.state.level).font(.caption.weight(.semibold))
            } minimal: {
                Image(systemName: context.isStale ? "clock" : "bolt.fill").foregroundStyle(spark)
                    .accessibilityLabel("MTR Charge, \(context.state.level) percent")
            }
            .keylineTint(spark)
        }
    }

    private func status(_ context: ActivityViewContext<ChargeActivityAttributes>) -> some View {
        HStack(spacing: 4) {
            Text(context.isStale ? "Last reading ·" : "\(context.state.status) ·")
            Text(context.state.updated, style: .time)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func percentage(_ level: Int) -> some View {
        Text("\(level)%").monospacedDigit()
            .accessibilityLabel("\(level) percent battery")
    }

    @ViewBuilder
    private func estimate(_ context: ActivityViewContext<ChargeActivityAttributes>) -> some View {
        if !context.isStale, let minutes = context.state.estimateMinutes, let target = context.state.target {
            Text("~\(minutes.lowerBound)–\(minutes.upperBound) min to \(target)%")
                .font(.caption.weight(.medium))
                .foregroundStyle(spark)
        }
    }
}
