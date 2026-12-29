import SwiftUI
import SwiftData
import ClipsKit

/// Takvim görünümü: her güne o gün kaydedilen klip sayısı rozeti.
struct CalendarView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Clip> { $0.isTrashed == false && $0.isHidden == false }, sort: \Clip.createdAt, order: .reverse) private var clips: [Clip]
    @State private var month = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()
    @State private var selectedDay: Date?
    @State private var direction: Edge = .trailing

    private let calendar: Calendar = {
        var c = Calendar.current
        c.firstWeekday = 2
        return c
    }()

    private var counts: [Date: Int] {
        Dictionary(grouping: clips) { calendar.startOfDay(for: $0.createdAt) }.mapValues(\.count)
    }

    private var days: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let weekday = calendar.component(.weekday, from: month)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        var out: [Date?] = Array(repeating: nil, count: leading)
        for day in range {
            out.append(calendar.date(byAdding: .day, value: day - 1, to: month))
        }
        return out
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        Button { shift(-1) } label: { Image(systemName: "chevron.left").padding(10) }
                            .accessibilityLabel(Text("Önceki ay"))
                        Spacer()
                        Text(month.formatted(.dateTime.month(.wide).year()))
                            .font(.title3.bold())
                            .contentTransition(.numericText())
                        Spacer()
                        Button { shift(1) } label: { Image(systemName: "chevron.right").padding(10) }
                            .accessibilityLabel(Text("Sonraki ay"))
                    }
                    let symbols = calendar.veryShortStandaloneWeekdaySymbols
                    let ordered = Array(symbols[(calendar.firstWeekday - 1)...] + symbols[..<(calendar.firstWeekday - 1)])
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 8) {
                        ForEach(Array(ordered.enumerated()), id: \.offset) { _, symbol in
                            Text(symbol).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                            if let day {
                                dayCell(day)
                            } else {
                                Color.clear.frame(height: 46)
                            }
                        }
                    }
                    .id(month)
                    .transition(.push(from: direction))

                    if let selectedDay {
                        dayList(selectedDay)
                    }
                }
                .padding()
            }
            .navigationTitle("Takvim")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } } }
            .gesture(DragGesture(minimumDistance: 40).onEnded { value in
                if value.translation.width < -40 { shift(1) } else if value.translation.width > 40 { shift(-1) }
            })
        }
    }

    private func shift(_ value: Int) {
        direction = value > 0 ? .trailing : .leading
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            month = calendar.date(byAdding: .month, value: value, to: month) ?? month
            selectedDay = nil
        }
    }

    private func dayCell(_ day: Date) -> some View {
        let count = counts[calendar.startOfDay(for: day)] ?? 0
        let isToday = calendar.isDateInToday(day)
        let isSelected = selectedDay.map { calendar.isDate($0, inSameDayAs: day) } ?? false
        return Button {
            Haptics.tap()
            withAnimation(.spring(response: 0.35)) { selectedDay = isSelected ? nil : day }
        } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.callout.weight(isToday ? .bold : .regular))
                if count > 0 {
                    Text("\(count)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 18)
                        .background(Capsule().fill(.tint))
                } else {
                    Color.clear.frame(height: 14)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(isSelected ? Color.accentColor.opacity(0.2) : (isToday ? Color.secondary.opacity(0.12) : Color.clear),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(day.formatted(date: .long, time: .omitted)), \(count) klip"))
    }

    private func dayList(_ day: Date) -> some View {
        let items = clips.filter { calendar.isDate($0.createdAt, inSameDayAs: day) }
        return VStack(alignment: .leading, spacing: 8) {
            Text(day.formatted(date: .complete, time: .omitted)).font(.headline)
            if items.isEmpty {
                Text("Bu gün klip kaydedilmemiş.").foregroundStyle(.secondary)
            }
            ForEach(items) { clip in
                ClipRow(clip: clip)
                Divider()
            }
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
