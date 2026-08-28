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

    private enum Tab { case day, month }
    @State private var selectedTab: Tab = .day

    /// Offset in logical days from `base` for the paged Day ledger (swipe
    /// left/right = next/prev day). Bounded window; widen only if someone
    /// actually pages a month out. // ponytail: ±31 covers real use.
    @State private var dayOffset = 0

    /// The center of the paged window. nil = today; set when jumping to a
    /// specific date from the Month grid so any month is reachable.
    @State private var focusDate: Date? = nil

    /// Armed paint tool, shared across paged days so the palette can stay fixed
    /// and a color stays armed when you continue into the next day.
    @State private var armed: PaintTool? = nil

    @AppStorage("dayStartHour") private var dayStartHour = 4

    private var base: Date { focusDate ?? logicalToday(dayStartHour: dayStartHour) }

    init(context: ModelContext) {
        _viewModel = StateObject(wrappedValue: GridViewModel(context: context))
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                TabView(selection: $dayOffset) {
                    ForEach(-31...31, id: \.self) { off in
                        DayView(viewModel: viewModel,
                                date: base.addingDays(off),
                                armed: $armed,
                                onContinue: { withAnimation { dayOffset += 1 } })
                            .tag(off)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .safeAreaInset(edge: .bottom) { PaintPalette(armed: $armed) }
                .toolbar { toolbar(showingAnalytics: $showingAnalyticsFromToday) }
                .navigationDestination(isPresented: $showingAnalyticsFromToday) {
                    AnalyticsView(context: context)
                }
                .onAppear { ensureMonthLoaded(forOffset: dayOffset) }
                .onChange(of: dayOffset) { _, _ in ensureMonthLoaded(forOffset: dayOffset) }
            }
            .tag(Tab.day)
            .tabItem {
                Label("Day", systemImage: "calendar.day.timeline.left")
            }

            NavigationStack {
                TimeGridView(viewModel: viewModel) { day in
                    focusDate = day.startOfDay
                    dayOffset = 0
                    selectedTab = .day
                }
                .toolbar { toolbar(showingAnalytics: $showingAnalyticsFromMonth) }
                .navigationDestination(isPresented: $showingAnalyticsFromMonth) {
                    AnalyticsView(context: context)
                }
            }
            .tag(Tab.month)
            .tabItem {
                Label("Month", systemImage: "square.grid.3x3")
            }
        }
        .sheet(isPresented: $showingDataSheet) {
            DataSheet()
                .presentationDetents([.medium])
        }
    }

    /// Loads the month containing the paged day, so its entries are in the
    /// batched cache. Same-month paging is a no-op. // ponytail: this shares
    /// selectedMonth with the Month tab, so paging Today across a month
    /// boundary also moves the Month grid — acceptable for a personal app;
    /// split the caches if it ever annoys.
    private func ensureMonthLoaded(forOffset offset: Int) {
        let date = base.addingDays(offset)
        let c = Calendar.current.dateComponents([.year, .month], from: date)
        guard let y = c.year, let m = c.month else { return }
        if y != viewModel.selectedYear || m != viewModel.selectedMonth {
            viewModel.setMonth(year: y, month: m)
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


// MARK: - TimeGridView
struct TimeGridView: View {
    @ObservedObject var viewModel: GridViewModel

    /// Tapping a day opens it on the Day tab (paged, scrollable ledger).
    let onSelectDay: (Date) -> Void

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
                                    onSelectDay(day)
                                }

                                ForEach(0..<24, id: \.self) { hour in
                                    TimeCellView(
                                        date: day,
                                        hour: hour,
                                        entry: viewModel.entry(for: day, hour: hour)
                                    ) {
                                        onSelectDay(day)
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
