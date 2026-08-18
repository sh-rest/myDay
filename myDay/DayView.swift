import SwiftUI
import SwiftData

/// TODAY — the Day view (DESIGN_V2 §3.1). A vertical 24-hour ledger you paint
/// with a category armed from the bottom palette.
///
/// Gesture design (the scroll-vs-paint conflict, spec §3.1.4):
/// - Plain vertical swipe → the ScrollView scrolls (untouched).
/// - Plain tap on an hour bar → paints/erases that single hour.
/// - Long-press (0.2s) then drag → paint mode: every hour the finger crosses is
///   written once (deduped by row). This is `LongPressGesture.sequenced(before:)`
///   a DragGesture, so a scroll never accidentally paints and a paint never scrolls.
/// Row height is fixed so the drag maps y-position → hour by integer division;
/// no GeometryReader/preference-key plumbing needed.
struct DayView: View {
    @ObservedObject var viewModel: GridViewModel
    let date: Date
    /// Advances the host to the next logical day (bottom "Continue" affordance).
    /// nil in contexts without paging (e.g. the Month day-sheet, previews).
    var onContinue: (() -> Void)? = nil

    @AppStorage("dayStartHour") private var dayStartHour = 4

    init(viewModel: GridViewModel, date: Date, armed: Binding<PaintTool?>, onContinue: (() -> Void)? = nil) {
        self.viewModel = viewModel
        self.date = date.startOfDay
        self._armed = armed
        self.onContinue = onContinue
    }

    // Armed tool lives in the parent (shared across paged days), so the palette
    // can stay fixed while the ledger pages and a color stays armed day-to-day.
    @Binding var armed: PaintTool?

    // Hours written during the current drag, so we don't rewrite / re-haptic.
    @State private var paintedThisDrag: Set<Int> = []

    // Explicit paint mode: engaged by a long-press on a row. While true the
    // ScrollView pan is disabled and the drag gesture paints; released on
    // gesture end. A plain pan (paintMode == false) scrolls normally.
    @State private var paintMode = false

    private let rowHeight: CGFloat = 44
    private let rowSpacing: CGFloat = 4
    private let selection = UISelectionFeedbackGenerator()
    private let notify = UINotificationFeedbackGenerator()

    // "Today" follows the logical-day boundary, not the raw calendar day: at 1am
    // with a 4am cutoff, the Monday ledger is "today" and its hour-1 row is "now".
    private var isToday: Bool { date == logicalToday(dayStartHour: dayStartHour) }
    private var currentHour: Int { Calendar.current.component(.hour, from: Date()) }

    private var filledCount: Int {
        (0..<24).reduce(into: 0) { n, h in if viewModel.entry(for: date, hour: h) != nil { n += 1 } }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if filledCount == 0 {
                Text("Paint your first hour.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }
            ledger
        }
        .tint(.primary)
    }

    // MARK: Header (§3.1.1)

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(date, format: .dateTime.day())
                    .font(.system(size: 52, weight: .heavy))
                    .monospacedDigit()
                Text(date, format: .dateTime.weekday(.wide).month(.wide))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(filledCount)/24 logged")
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .accessibilityElement(children: .combine)
    }

    // MARK: Ledger (§3.1.2)

    private var ledger: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: rowSpacing) {
                    ForEach(0..<24, id: \.self) { hour in
                        hourRow(hour)
                            .frame(height: rowHeight)
                            .id(hour)
                    }
                    continueButton
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
                .coordinateSpace(name: ledgerSpace)
                // ponytail: attach the paint drag ONLY while paint mode is armed.
                // A DragGesture(minimumDistance: 0) present in the tree wins touch
                // arbitration against the ScrollView pan on touch-down and kills
                // scrolling even when its handler no-ops — so keep it out of the
                // tree entirely until a row long-press engages paintMode. Explicit
                // mode (option c) = no arbitration fight. `including:` excludes
                // this gesture from event processing (only subviews/scroll run)
                // until paintMode, so the pan is never contested during scroll.
                .gesture(paintDrag, including: paintMode ? .gesture : .subviews)
            }
            .scrollDisabled(paintMode)
            .onAppear {
                if isToday {
                    withAnimation { proxy.scrollTo(currentHour, anchor: .center) }
                }
            }
        }
    }

    private func hourRow(_ hour: Int) -> some View {
        let entry = viewModel.entry(for: date, hour: hour)
        let isNow = isToday && hour == currentHour
        return HStack(spacing: 8) {
            Text(String(format: "%02d", hour))
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 24, alignment: .trailing)

            HStack {
                if let entry {
                    Text(entry.category.displayName)
                        .font(.subheadline)
                        .foregroundStyle(labelColor(for: entry.category))
                        .padding(.horizontal, 12)
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(entry?.category.tint ?? Color(.quaternarySystemFill))
            )
            .overlay(alignment: .bottom) {
                if isNow {
                    Rectangle().fill(.primary).frame(height: 1)
                }
            }
            .id("bar-\(hour)-\(entry?.activity ?? "empty")")
            .transition(.scale(scale: 0.6).combined(with: .opacity))

            if isNow {
                Circle().fill(.primary).frame(width: 6, height: 6)
            }
        }
        .contentShape(Rectangle())
        .scaleEffect(paintMode && paintedThisDrag.contains(hour) ? 1.04 : 1)
        .animation(.spring(duration: 0.25), value: paintedThisDrag)
        .onTapGesture { apply(to: hour) }
        // Long-press arms paint mode and paints this first row; the drag that
        // follows (see paintDrag) extends the stroke across rows.
        .onLongPressGesture(minimumDuration: 0.25) {
            guard armed != nil else { return }
            paintMode = true
            apply(to: hour, viaDrag: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(a11yLabel(hour: hour, entry: entry))
        .accessibilityAddTraits(isNow ? .updatesFrequently : [])
        .accessibilityAction(named: armedActionName) { apply(to: hour) }
    }

    // MARK: Paint drag (§3.1.4)
    //
    // A plain DragGesture, but it only writes while `paintMode` is engaged — and
    // paint mode is only engaged by a row long-press. So when the finger is just
    // panning, this gesture is inert and the ScrollView scrolls. Once a
    // long-press arms paint mode, `.scrollDisabled(paintMode)` frees the pan and
    // this drag paints every row it crosses. Location is read in the ledger's
    // named coordinate space so the y→hour math survives any scroll offset.

    private let ledgerSpace = "ledger"

    private var paintDrag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(ledgerSpace))
            .onChanged { value in
                guard paintMode, armed != nil else { return }
                if let hour = hourAt(y: value.location.y) { apply(to: hour, viaDrag: true) }
            }
            .onEnded { _ in
                paintMode = false
                paintedThisDrag.removeAll()
            }
    }

    /// Maps a y offset inside the padded VStack to an hour index.
    private func hourAt(y: CGFloat) -> Int? {
        let top: CGFloat = 4 // .padding(.vertical, 4)
        let stride = rowHeight + rowSpacing
        let idx = Int((y - top) / stride)
        return (0..<24).contains(idx) ? idx : nil
    }

    // MARK: Write

    private func apply(to hour: Int, viaDrag: Bool = false) {
        guard let armed else { return }
        if viaDrag {
            guard !paintedThisDrag.contains(hour) else { return }
            paintedThisDrag.insert(hour)
        }
        selection.selectionChanged()
        withAnimation(.spring(duration: 0.25)) {
            switch armed {
            case .category(let c): viewModel.set(category: c, for: date, hour: hour)
            case .eraser: viewModel.clear(date: date, hour: hour)
            }
        }
        if case .category = armed, filledCount == 24 {
            notify.notificationOccurred(.success)
        }
    }

    // MARK: Helpers

    /// White or black in-bar label, chosen by the tint's perceived luminance.
    private func labelColor(for category: ActivityCategory) -> Color {
        let ui = UIColor(category.tint)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b
        return luminance > 0.6 ? .black : .white
    }

    private var continueLabel: String {
        "Continue into " + date.addingDays(1).formatted(.dateTime.weekday(.wide))
    }

    // Bottom affordance: after hour 23, flow straight into the next day (and
    // teach the horizontal swipe). Absent when the host can't page.
    @ViewBuilder
    private var continueButton: some View {
        if let onContinue {
            Button(action: onContinue) {
                Label(continueLabel, systemImage: "arrow.right")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .padding(.top, 4)
        }
    }

    private var armedActionName: String {
        switch armed {
        case .category(let c): return "Paint \(c.displayName)"
        case .eraser: return "Erase"
        case nil: return "Paint"
        }
    }

    private func a11yLabel(hour: Int, entry: TimeEntry?) -> String {
        var comps = DateComponents(); comps.hour = hour
        let hourStr = Calendar.current.date(from: comps).map {
            $0.formatted(.dateTime.hour())
        } ?? "\(hour):00"
        return entry.map { "\(hourStr), \($0.category.displayName)" } ?? "\(hourStr), empty"
    }
}

#Preview {
    let container = try! ModelContainer(
        for: TimeEntry.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let context = ModelContext(container)
    let today = Date().startOfDay
    for (h, c) in [(0, ActivityCategory.sleep), (8, .work), (9, .work), (13, .food)] {
        context.insert(TimeEntry(date: today, hour: h, category: c))
    }
    try? context.save()
    return DayView(viewModel: GridViewModel(context: context), date: today, armed: .constant(nil))
}

// MARK: - Paint tool + palette (shared across paged days)

/// Armed tool: a category to paint, or the eraser. `nil` = nothing armed.
enum PaintTool: Equatable { case category(ActivityCategory), eraser }

/// The horizontal activity palette. Lives in the parent so it stays fixed while
/// the ledger pages between days (§3.1.3).
struct PaintPalette: View {
    @Binding var armed: PaintTool?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(ActivityCategory.allCases) { cat in
                    slot(isArmed: armed == .category(cat), label: cat.displayName) {
                        Circle().fill(cat.tint)
                    } action: {
                        arm(.category(cat))
                    }
                }
                slot(isArmed: armed == .eraser, label: "Eraser") {
                    ZStack {
                        Circle().fill(Color(.quaternarySystemFill))
                        Image(systemName: "eraser")
                            .font(.system(size: 18))
                            .foregroundStyle(.primary)
                    }
                } action: {
                    arm(.eraser)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .trailingFadeMask()
        .background(.bar)
    }

    @ViewBuilder
    private func slot<Dot: View>(
        isArmed: Bool,
        label: String,
        @ViewBuilder dot: () -> Dot,
        action: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 4) {
            Button(action: action) {
                dot()
                    .frame(width: 44, height: 44)
                    .scaleEffect(isArmed ? 1.15 : 1)
                    .overlay(Circle().stroke(.primary, lineWidth: isArmed ? 2 : 0))
            }
            .buttonStyle(.plain)
            // Label overflows a fixed 44pt footprint (the dot width) so arming a
            // long name like "Misc / Getting Ready" never repositions the dot.
            Text(isArmed ? label : " ")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
                .frame(width: 44)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isArmed ? .isSelected : [])
    }

    private func arm(_ tool: PaintTool) {
        armed = (armed == tool) ? nil : tool // tap-again disarms
    }
}
