import SwiftUI
import Charts

struct PeriodBar: View {
    @Binding var date: Date
    let unit: Calendar.Component
    var interval: DateInterval { period(date, unit) }
    var title: String {
        switch unit {
        case .weekOfYear: return interval.start.label("M月d日") + " – " + interval.end.shift(.day, -1).label("M月d日")
        case .month: return date.label("yyyy年M月")
        default: return date.label("yyyy年")
        }
    }
    var body: some View {
        HStack {
            Button { date = interval.start.shift(unit, -1) } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }.accessibilityLabel("上一期")
            Spacer()
            Text(title).font(.headline)
            Spacer()
            Button { date = interval.end } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }.accessibilityLabel("下一期").disabled(interval.end > Date())
        }
    }
}

private func period(_ date: Date, _ unit: Calendar.Component) -> DateInterval {
    var calendar = Calendar.current
    calendar.firstWeekday = 2
    return calendar.dateInterval(of: unit, for: date)!
}

struct History: View {
    @EnvironmentObject var ledger: Ledger
    @Binding var month: Date
    @Binding var draft: Draft?
    @State private var filter: Kind?
    var body: some View {
        let range = period(month, .month)
        let items = ledger.entries.filter { range.start <= $0.date && $0.date < range.end && (filter == nil || filter == $0.kind) }
        let groups = Dictionary(grouping: items) { Calendar.current.startOfDay(for: $0.date) }
        VStack(spacing: 0) {
            PeriodBar(date: $month, unit: .month).padding(.horizontal, 12)
            if items.isEmpty {
                Spacer()
                Label("本月暂无相关记录", systemImage: "tray").foregroundStyle(.secondary)
                Spacer()
            } else {
                List {
                    ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                        let rows = groups[day] ?? []
                        let totals = Totals(rows)
                        Section {
                            ForEach(rows) { row in
                                EntryRow(row: row, draft: $draft)
                                    .listRowInsets(EdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 14))
                            }
                        } header: {
                            HStack {
                                Text(day.label("M月d日  EEE"))
                                Spacer()
                                if let filter {
                                    let amount = rows.reduce(0) { $0 + $1.cents }
                                    Text(filter.title + " ¥" + digits(amount))
                                } else {
                                    VStack(alignment: .trailing, spacing: 3) {
                                        if totals.count > 0 || totals.drivingExpense > 0 {
                                            Text("跑车净收入 ¥" + digits(totals.net))
                                        }
                                        if totals.personalTotal > 0 {
                                            Text("个人支出 ¥" + digits(totals.personalTotal))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .background(Color.page).navigationTitle("收支明细").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("全部") { filter = nil }
                    ForEach(Kind.allCases) { k in
                        Button { filter = k } label: { Label(k.title, systemImage: k.symbol) }
                    }
                } label: {
                    Label(filter?.title ?? "全部", systemImage: "line.3.horizontal.decrease.circle").labelStyle(.titleAndIcon)
                }
            }
        }
    }
}

struct Statistics: View {
    @EnvironmentObject var ledger: Ledger
    @State private var date = Date()
    @State private var unit: Calendar.Component = .month

    var body: some View {
        let range = period(date, unit)
        let rows = ledger.entries.filter { range.start <= $0.date && $0.date < range.end }
        let totals = Totals(rows)
        ScrollView {
            VStack(spacing: 14) {
                Picker("统计周期", selection: $unit) {
                    Text("周").tag(Calendar.Component.weekOfYear)
                    Text("月").tag(Calendar.Component.month)
                    Text("年").tag(Calendar.Component.year)
                }.pickerStyle(.segmented).onChange(of: unit) { _ in date = Date() }
                PeriodBar(date: $date, unit: unit)
                JourneyCard(totals: totals, title: "跑车净收入")
                DriveMetrics(totals: totals)
                if totals.personalTotal > 0 {
                    PersonalSummary(totals: totals, expanded: true)
                }
                if rows.isEmpty {
                    Label("这段时间还没有记录", systemImage: "chart.bar").foregroundStyle(.secondary).padding()
                } else if totals.count > 0 || totals.drivingExpense > 0 {
                    Trend(range: range, rows: rows, unit: unit)
                    if totals.drivingExpense > 0 {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("跑车支出分类").font(.headline)
                            ForEach(Kind.allCases.filter { totals.costs[$0] != nil }
                                .sorted { totals.costs[$0, default: 0] > totals.costs[$1, default: 0] }) { k in
                                let amount = totals.costs[k, default: 0]
                                VStack(spacing: 7) {
                                    HStack {
                                        Image(systemName: k.symbol).foregroundStyle(k.tint).frame(width: 23)
                                        Text(k.title)
                                        Spacer()
                                        Text("¥" + digits(amount)).monospacedDigit()
                                    }.font(.subheadline)
                                    ProgressView(value: Double(amount), total: Double(totals.drivingExpense)).tint(k.tint)
                                }
                            }
                        }.padding(18).background(Color.surface, in: RoundedRectangle(cornerRadius: 19))
                    }
                }
            }.padding(18)
        }
        .background(Color.page).navigationTitle("经营统计").navigationBarTitleDisplayMode(.inline)
    }
}

struct Trend: View {
    let range: DateInterval
    let rows: [Entry]
    let unit: Calendar.Component
    struct Point: Identifiable {
        let id: Int
        let totals: Totals
    }

    var points: [Point] {
        let step: Calendar.Component = unit == .year ? .month : .day
        let groups = Dictionary(grouping: rows) { period($0.date, step).start }
        var start = range.start
        var data: [Point] = []
        while start < range.end {
            data.append(Point(id: data.count + 1, totals: Totals(groups[start] ?? [])))
            start = start.shift(step, 1)
        }
        return data
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("跑车收支趋势").font(.headline)
                Spacer()
                Text(unit == .year ? "按月 · 元" : "按日 · 元").font(.caption).foregroundStyle(.secondary)
            }
            let data = points
            Chart(data) { item in
                BarMark(x: .value("周期", String(item.id)), y: .value("金额", Double(item.totals.income) / 100), stacking: .unstacked)
                    .foregroundStyle(by: .value("类型", "收入")).position(by: .value("类型", "收入"), axis: .horizontal)
                BarMark(x: .value("周期", String(item.id)), y: .value("金额", Double(item.totals.drivingExpense) / 100), stacking: .unstacked)
                    .foregroundStyle(by: .value("类型", "支出")).position(by: .value("类型", "支出"), axis: .horizontal)
            }
            .chartForegroundStyleScale(["收入": Color.ocean, "支出": Color.orange])
            .chartXAxis {
                AxisMarks(values: data.filter { unit != .month || $0.id == 1 || $0.id % 5 == 0 }.map { String($0.id) }) { tick in
                    AxisValueLabel {
                        if let label = tick.as(String.self), let i = Int(label) {
                            Text(unit == .weekOfYear ? range.start.shift(.day, i-1).label("EEEEE") : String(i))
                        }
                    }
                }
            }
            .frame(height: 180)
        }.padding(18).background(Color.surface, in: RoundedRectangle(cornerRadius: 19))
    }
}
