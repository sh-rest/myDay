import SwiftUI
import SwiftData

struct AnalyticsView: View {
    @StateObject private var viewModel: AnalyticsViewModel

    // Currently selected activity for the detail sheet
    @State private var selectedActivity: ActivityCategory? = nil

    init(context: ModelContext) {
        _viewModel = StateObject(wrappedValue: AnalyticsViewModel(context: context))
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                // Streak — hero figure, no card (§3.3)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(viewModel.streakCount)")
                        .font(.system(size: 56, weight: .heavy))
                        .monospacedDigit()
                    Text("day streak")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if viewModel.streakCount == 0 {
                        Text("Start logging today")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                // Activity rows
                VStack(alignment: .leading, spacing: 0) {
                    Text("Activity Averages")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 12)

                    VStack(spacing: 0) {
                        ForEach(Array(ActivityCategory.allCases.enumerated()), id: \.element) { index, activity in
                            if let stats = viewModel.activityStats[activity] {
                                Button {
                                    selectedActivity = activity
                                } label: {
                                    activityRow(activity: activity, stats: stats)
                                }
                                .buttonStyle(.plain)

                                if index < ActivityCategory.allCases.count - 1 {
                                    Divider()
                                }
                            }
                        }
                    }
                    .card()
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Analytics")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            viewModel.refresh()
        }
        .sheet(item: $selectedActivity) { activity in
            NavigationStack {
                ActivityAnalyticsView(activity: activity, viewModel: viewModel)
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Row

    @ViewBuilder
    private func activityRow(activity: ActivityCategory, stats: AnalyticsViewModel.ActivityWeekStats) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(activity.tint)
                .frame(width: 10, height: 10)

            Text(activity.displayName)
                .font(.body)

            Spacer()

            Text("\(formatHours(stats.currentWeekAverageHoursPerDay)) h/day")
                .font(.headline)
                .monospacedDigit()

            Image(systemName: trendSymbolName(for: stats.change))
                .font(.footnote)
                .foregroundStyle(activity.tint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, Spacing.item)
        .contentShape(Rectangle())
    }

    private func trendSymbolName(for change: AnalyticsViewModel.WeekOverWeekChange) -> String {
        switch change {
        case .increase: return "arrowtriangle.up.fill"
        case .decrease: return "arrowtriangle.down.fill"
        case .noChange: return "minus"
        }
    }

    // MARK: - Helpers

    private func formatHours(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 1
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.1f", value)
    }

}

#Preview {
    do {
        let schema = Schema([TimeEntry.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(container)

        return NavigationStack {
            AnalyticsView(context: context)
        }
    } catch {
        return NavigationStack {
            Text("Preview error: \\(error.localizedDescription)")
        }
    }
}
