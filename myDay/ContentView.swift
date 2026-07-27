//
//  ContentView.swift
//  myDay
//
//  Created by Shresth Jain on 03/02/26.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @StateObject private var viewModel: GridViewModel

    @State private var showingAnalyticsFromToday = false
    @State private var showingAnalyticsFromMonth = false
    @State private var showingDataSheet = false

    init(context: ModelContext) {
        _viewModel = StateObject(wrappedValue: GridViewModel(context: context))
    }

    var body: some View {
        TabView {
            NavigationStack {
                DayView(viewModel: viewModel, date: viewModel.today)
                    .toolbar { toolbar(showingAnalytics: $showingAnalyticsFromToday) }
                    .navigationDestination(isPresented: $showingAnalyticsFromToday) {
                        AnalyticsView(context: context)
                    }
                    .onAppear {
                        let comps = Calendar.current.dateComponents([.year, .month], from: Date())
                        viewModel.setMonth(year: comps.year ?? viewModel.selectedYear,
                                           month: comps.month ?? viewModel.selectedMonth)
                    }
            }
            .tabItem {
                Label("Today", systemImage: "calendar.day.timeline.left")
            }

            NavigationStack {
                TimeGridView(viewModel: viewModel)
                    .toolbar { toolbar(showingAnalytics: $showingAnalyticsFromMonth) }
                    .navigationDestination(isPresented: $showingAnalyticsFromMonth) {
                        AnalyticsView(context: context)
                    }
            }
            .tabItem {
                Label("Month", systemImage: "square.grid.3x3")
            }
        }
        .sheet(isPresented: $showingDataSheet) {
            DataSheet()
                .presentationDetents([.medium])
        }
    }

    @ToolbarContentBuilder
    private func toolbar(showingAnalytics: Binding<Bool>) -> some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                showingAnalytics.wrappedValue = true
            } label: {
                Image(systemName: "chart.bar.xaxis")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                showingDataSheet = true
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
    }
}


/// Identifiable wrapper so the day sheet presents via `sheet(item:)`.
private struct DaySelection: Identifiable {
    let date: Date
    var id: TimeInterval { date.timeIntervalSinceReferenceDate }
}

// MARK: - TimeGridView
struct TimeGridView: View {
    @ObservedObject var viewModel: GridViewModel

    // sheet(item:) binds the tapped day at presentation time; sheet(isPresented:)
    // captured the default (today) before the state write landed on first tap.
    @State private var selectedDay: DaySelection?

    @State private var hasScrolledToInitialDate = false

    var body: some View {
        let dates = viewModel.daysInSelectedMonth

        VStack(spacing: 0) {
            monthSelector

            if viewModel.entriesByKey.isEmpty {
                Text("Paint your first hour.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Spacing.screen)
                    .padding(.bottom, Spacing.tight)
            }

            ScrollViewReader { proxy in
                ScrollView([.horizontal, .vertical], showsIndicators: false) {
                    // Non-lazy outer VStack keeps the header row always
                    // materialized (a LazyVStack culls it when scrolled away,
                    // breaking the y-pin); rows stay lazy in the inner stack.
                    VStack(alignment: .leading, spacing: GridMetrics.cellSpacing) {

                        // Hour header row: pinned to top on y-axis, scrolls
                        // horizontally with the cells.
                        HStack(spacing: GridMetrics.cellSpacing) {
                            // Top-left corner: pinned on both axes.
                            Color.clear
                                .frame(width: DateLabelView.columnWidth,
                                       height: GridMetrics.headerHeight)
                                .background(.background)
                                .visualEffect { content, proxy in
                                    content.offset(
                                        x: -proxy.frame(in: .scrollView).minX,
                                        y: -proxy.frame(in: .scrollView).minY
                                    )
                                }
                                .zIndex(2)

                            ForEach(0..<24, id: \.self) { hour in
                                Text(hourFormatter(hour))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .frame(width: GridMetrics.cellSize,
                                           height: GridMetrics.headerHeight,
                                           alignment: .center)
                            }
                        }
                        .background(.background)
                        .visualEffect { content, proxy in
                            content.offset(y: -proxy.frame(in: .scrollView).minY)
                        }
                        .zIndex(1)

                        // Day rows: date label + its 24 cells in one HStack.
                        LazyVStack(alignment: .leading, spacing: GridMetrics.cellSpacing) {
                        ForEach(dates, id: \.self) { day in
                            let isToday = Calendar.current.isDate(day, inSameDayAs: viewModel.today)

                            HStack(spacing: GridMetrics.cellSpacing) {
                                DateLabelView(
                                    date: day,
                                    isToday: isToday
                                )
                                .background(.background)
                                .visualEffect { content, proxy in
                                    content.offset(x: -proxy.frame(in: .scrollView).minX)
                                }
                                .zIndex(1)
                                .onTapGesture {
                                    selectedDay = DaySelection(date: day)
                                }

                                ForEach(0..<24, id: \.self) { hour in
                                    TimeCellView(
                                        date: day,
                                        hour: hour,
                                        entry: viewModel.entry(for: day, hour: hour)
                                    ) {
                                        selectedDay = DaySelection(date: day)
                                    }
                                }
                            }
                            .background(isToday ? Color(.secondarySystemBackground) : Color.clear)
                            .id(day)
                        }
                        }
                    }
                    .padding(.horizontal, Spacing.screen)
                    .padding(.vertical, Spacing.tight)
                }
                .trailingFadeMask()
                .onAppear {
                    guard !hasScrolledToInitialDate,
                          dates.contains(viewModel.today) else { return }
                    hasScrolledToInitialDate = true
                    proxy.scrollTo(viewModel.today, anchor: .center)
                }
            }
        }
        .navigationTitle("myDay")
        .navigationBarTitleDisplayMode(.inline)
        .background(.background)
        .onAppear {
            hasScrolledToInitialDate = false
        }
        .sheet(item: $selectedDay) { selection in
            DayView(viewModel: viewModel, date: selection.date)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Month selector

    private var monthSelector: some View {
        HStack {
            Button {
                withAnimation(.easeInOut) { viewModel.incrementMonth(by: -1) }
            } label: {
                Image(systemName: "chevron.left")
            }

            Spacer()

            Menu {
                Picker("Month", selection: $viewModel.selectedMonth) {
                    ForEach(1...12, id: \.self) { month in
                        Text(monthSymbol(for: month)).tag(month)
                    }
                }
                .pickerStyle(.menu)

                Picker("Year", selection: $viewModel.selectedYear) {
                    ForEach(allowedYears, id: \.self) { year in
                        Text(String(year)).tag(year)
                    }
                }
                .pickerStyle(.menu)

                Button("Today") {
                    let comps = Calendar.current.dateComponents([.year, .month], from: Date())
                    viewModel.setMonth(year: comps.year ?? viewModel.selectedYear,
                                       month: comps.month ?? viewModel.selectedMonth)
                }
            } label: {
                Text(monthYearTitle)
                    .font(.title2)
                    .fontWeight(.semibold)
            }

            Spacer()

            Button {
                withAnimation(.easeInOut) { viewModel.incrementMonth(by: 1) }
            } label: {
                Image(systemName: "chevron.right")
            }
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.vertical, Spacing.tight)
    }
    private func monthSymbol(for month: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        return formatter.monthSymbols[month - 1]
    }

    private var allowedYears: [Int] {
        let currentYear = Calendar.current.component(.year, from: Date())
        return Array((currentYear - 10)...(currentYear + 10))
    }

    private var monthYearTitle: String {
        var comps = DateComponents()
        comps.year = viewModel.selectedYear
        comps.month = viewModel.selectedMonth
        comps.day = 1
        let cal = Calendar.current
        let date = cal.date(from: comps) ?? Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "LLLL yyyy"
        return formatter.string(from: date)
    }
}

// MARK: - Supporting grid types

private enum GridMetrics {
    static let cellSize: CGFloat = 36
    static let cellSpacing: CGFloat = 6
    static let headerHeight: CGFloat = 20
}

private func hourFormatter(_ hour: Int) -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "ha"
    let date = Calendar.current.date(
        bySettingHour: hour,
        minute: 0,
        second: 0,
        of: Date()
    )!
    return formatter.string(from: date)
}

struct DateLabelView: View {
    static let columnWidth: CGFloat = 80

    let date: Date
    var isToday: Bool = false

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "EEE, MMM d"
        return df
    }()

    var body: some View {
        let labelText = Text(DateLabelView.dateFormatter.string(from: date))
            .font(.caption)
            .fontWeight(isToday ? .semibold : .regular)
            .foregroundStyle(isToday ? .primary : .secondary)
            .multilineTextAlignment(.center)

        ZStack {
            labelText
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(
            width: DateLabelView.columnWidth,
            height: GridMetrics.cellSize,
            alignment: .center
        )
        .contentShape(Rectangle())
    }
}

// MARK: - TimeCellView
struct TimeCellView: View {
    let date: Date
    let hour: Int
    let entry: TimeEntry?
    let onTap: () -> Void

    private var size: CGFloat { GridMetrics.cellSize } // fixed square size

    var body: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(entry?.category.tint ?? Color(.quaternarySystemFill))
            .frame(width: size, height: size)
            .contentShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .onTapGesture { onTap() }
            .accessibilityLabel(Text(accessibilityDescription))
    }

    private var accessibilityDescription: String {
        let hourLabel = String(format: "%02d:00", hour)
        if let entry = entry {
            return "\(hourLabel) - \(entry.category.displayName)"
        } else {
            return "\(hourLabel) - empty"
        }
    }
}

#Preview {
    ContentView(context: try! ModelContainer(for: TimeEntry.self, configurations: .init(isStoredInMemoryOnly: true)).mainContext)
}
