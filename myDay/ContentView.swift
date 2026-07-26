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

    var body: some View {
        NavigationStack {
            TimeGridView(context: context)
        }
    }
}


// MARK: - TimeGridView
struct TimeGridView: View {
    private let context: ModelContext
    @StateObject private var viewModel: GridViewModel

    init(context: ModelContext) {
        self.context = context
        _viewModel = StateObject(wrappedValue: GridViewModel(context: context))
    }

    @State private var activeSlot: SelectedSlot = SelectedSlot(date: Date(), hour: 0)
    @State private var isShowingPicker: Bool = false
    @State private var isLegendVisible = false
    @State private var isMenuOpen = false
    @State private var isShowingAnalytics = false

    @State private var hasScrolledToInitialDate = false
    

    var body: some View {
        let dates = viewModel.daysInSelectedMonth

        ZStack(alignment: .leading) {
            VStack(spacing: 0) {
                if isLegendVisible {
                    LegendView()
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                monthSelector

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
                                HStack(spacing: GridMetrics.cellSpacing) {
                                    DateLabelView(
                                        date: day,
                                        isToday: Calendar.current.isDate(day, inSameDayAs: viewModel.today)
                                    )
                                    .background(.background)
                                    .visualEffect { content, proxy in
                                        content.offset(x: -proxy.frame(in: .scrollView).minX)
                                    }
                                    .zIndex(1)

                                    ForEach(0..<24, id: \.self) { hour in
                                        TimeCellView(
                                            date: day,
                                            hour: hour,
                                            entry: viewModel.entry(for: day, hour: hour)
                                        ) {
                                            activeSlot = SelectedSlot(date: day, hour: hour)
                                            isShowingPicker = true
                                        }
                                    }
                                }
                                .id(day)
                            }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                    }
                    .onAppear {
                        guard !hasScrolledToInitialDate,
                              dates.contains(viewModel.today) else { return }
                        hasScrolledToInitialDate = true
                        proxy.scrollTo(viewModel.today, anchor: .center)
                    }
                }

            }

            if isMenuOpen {
                Color.black.opacity(0.3)
                    .ignoresSafeArea(edges: .bottom)
                    .onTapGesture {
                        withAnimation(.spring()) {
                            isMenuOpen = false
                        }
                    }

                SideMenuView(onSelectAnalytics: {
                    withAnimation(.spring()) {
                        isMenuOpen = false
                    }
                    isShowingAnalytics = true
                })
                .frame(width: 260)
                .transition(.move(edge: .leading))
                .zIndex(1)
            }
        }
        .navigationDestination(isPresented: $isShowingAnalytics) {
            AnalyticsView(context: context)
        }
.navigationTitle("myDay")
        .navigationBarTitleDisplayMode(.inline)
        .background(.background)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: {
                    withAnimation(.spring()) {
                        isMenuOpen.toggle()
                    }
                }) {
                    Image(systemName: "line.3.horizontal")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation(.easeInOut) {
                        isLegendVisible.toggle()
                    }
                } label: {
                    Image(systemName: "questionmark.circle")
                }
            }
        }
        .onAppear {
            hasScrolledToInitialDate = false
        }
        
        // Present
        
        .sheet(isPresented: $isShowingPicker) {
            ActivityPickerSheet(date: activeSlot.date, hour: activeSlot.hour) { category in
                viewModel.set(category: category, for: activeSlot.date, hour: activeSlot.hour)
                if activeSlot.hour < 23 {
                    // Advance to the next hour in the same day without dismissing the sheet
                    activeSlot = SelectedSlot(date: activeSlot.date, hour: activeSlot.hour + 1)
                } else {
                    // Last hour of the day – dismiss the sheet
                    isShowingPicker = false
                }
            }
            .presentationDetents([.medium, .large])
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
                    .font(.headline)
                    .foregroundColor(.accentColor)
            }

            Spacer()

            Button {
                withAnimation(.easeInOut) { viewModel.incrementMonth(by: 1) }
            } label: {
                Image(systemName: "chevron.right")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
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

/// Identifies a specific (date, hour) slot in the grid for sheet presentation.
private struct SelectedSlot: Identifiable, Equatable {
    let date: Date
    let hour: Int

    // Use date + hour as a stable identity so the same slot reuses the sheet when advanced.
    var id: String { "\(date.timeIntervalSince1970)-\(hour)" }
}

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
            // Background capsule spanning the full width of the date column
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isToday ? Color(.tertiarySystemBackground) : Color.clear)

            // Centered label with symmetric horizontal padding
            labelText
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(
            width: DateLabelView.columnWidth,
            height: GridMetrics.cellSize,
            alignment: .center
        )
    }
}

// MARK: - TimeCellView
struct TimeCellView: View {
    let date: Date
    let hour: Int
    let entry: TimeEntry?
    let onTap: () -> Void

    private var size: CGFloat { GridMetrics.cellSize } // fixed square size
    
    // Darker, more vibrant version of the activity color for the border
    private var borderColor: Color {
        if let entry = entry {
            return entry.category.tint.opacity(0.18)
        } else {
            return Color(.secondarySystemBackground)
        }
    }

    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(borderColor)
            .overlay {
                if let entry = entry {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(entry.category.tint.opacity(0.75))
                        .padding(4)
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color(.quaternaryLabel), lineWidth: 0.5)
                        .padding(4)
                }
            }
            .frame(width: size, height: size)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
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
    ContentView()
        .modelContainer(for: TimeEntry.self, inMemory: true)
}

