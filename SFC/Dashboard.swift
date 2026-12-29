import SwiftUI

struct Dashboard: View {
    @EnvironmentObject var ledger: Ledger
    @Binding var day: Date
    @Binding var draft: Draft?
    let calendar: () -> Void
    let cloud: () -> Void
    let more: () -> Void
    private var isToday: Bool { Calendar.current.isDateInToday(day) }

    var body: some View {
        let items = ledger.entries.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }
        let totals = Totals(items)
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Button(action: calendar) {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 7) {
                                Text(isToday ? "今天" : day.label("M月d日")).font(.largeTitle.bold())
                                Image(systemName: "chevron.down.circle.fill")
                                    .symbolRenderingMode(.hierarchical).font(.title3).foregroundStyle(Color.ocean)
                            }
                            Text(day.label(isToday ? "M月d日  EEEE" : "yyyy年  EEEE"))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }.buttonStyle(.plain)
                    Spacer()
                    if !isToday { Button("回今天") { day = Date() }.font(.subheadline) }
                    Button(action: cloud) {
                        Group {
                            if ledger.syncing { ProgressView() }
                            else {
                                Image(systemName: ledger.syncError != nil ? "exclamationmark.icloud.fill" :
                                        ledger.folderName == nil ? "icloud" : "icloud.fill")
                                    .foregroundStyle(ledger.syncError == nil ? Color.ocean : .orange).font(.title3)
                            }
                        }.frame(width: 44, height: 44).background(Color.surface, in: Circle())
                    }.accessibilityLabel("数据与同步")
                }
                JourneyCard(totals: totals, title: isToday ? "今日净收入" : "当日净收入")
                HStack(spacing: 12) {
                    action(true)
                    action(false)
                }
                DriveMetrics(totals: totals)
                if totals.personalTotal > 0 {
                    PersonalSummary(totals: totals, expanded: false)
                }
                HStack {
                    Text(isToday ? "今日流水" : "当日流水").font(.title3.bold())
                    Spacer()
                    Button(action: more) {
                        HStack(spacing: 4) { Text("本月明细"); Image(systemName: "chevron.right").font(.caption.bold()) }
                    }.font(.subheadline)
                }.padding(.top, 6)
                if items.isEmpty {
                    VStack(spacing: 9) {
                        Image(systemName: "road.lanes").font(.largeTitle).foregroundStyle(Color.ocean)
                        Text(isToday ? "今天还没有流水" : "这天没有流水").font(.headline)
                        Text("轻点「记一单」，记下车费和里程").font(.footnote).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 29)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: 20))
                } else {
                    VStack(spacing: 0) {
                        ForEach(items) { row in
                            EntryRow(row: row, draft: $draft)
                            if row.id != items.last?.id { Divider().padding(.leading, 54) }
                        }
                    }
                    .padding(.horizontal, 15)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: 20))
                }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 24)
        }.background(Color.page).toolbar(.hidden, for: .navigationBar)
    }

    func action(_ ride: Bool) -> some View {
        Button {
            let now = Date()
            let time = now.timeIntervalSince(Calendar.current.startOfDay(for: now))
            let date = isToday ? now : Calendar.current.startOfDay(for: day).addingTimeInterval(time)
            draft = Draft(kind: ride ? .ride : .charge, date: date)
        } label: {
            Label(ride ? "记一单" : "记支出", systemImage: ride ? "plus.circle.fill" : "minus.circle.fill")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 54)
                .foregroundStyle(ride ? .white : Color.primary)
                .background(ride ? Color(red: 0.02, green: 0.41, blue: 0.84) : .surface,
                            in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        }.buttonStyle(.plain)
    }
}

struct JourneyCard: View {
    let totals: Totals
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.subheadline.weight(.medium)).opacity(0.9)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("¥").font(.title2.bold())
                Text(digits(totals.net)).font(.system(size: 40, weight: .bold, design: .rounded))
            }
            .lineLimit(1).minimumScaleFactor(0.45)
            HStack(spacing: 18) {
                amount("订单收入", totals.income)
                amount("跑车支出", totals.drivingExpense)
            }.padding(.top, 14)
        }
        .monospacedDigit()
        .foregroundStyle(.white)
        .padding(.leading, 20)
        .padding(.vertical, 20)
        .containerWidth()
        .background {
            ZStack {
                Image("Journey").resizable()
                LinearGradient(colors: [.black.opacity(0.12), .black.opacity(0.09), .clear],
                               startPoint: .leading, endPoint: .trailing)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func amount(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).opacity(0.86)
            Text("¥" + digits(value)).font(.system(.subheadline, design: .rounded, weight: .semibold))
                .minimumScaleFactor(0.5).lineLimit(1)
        }
    }
}

private extension View {
    func containerWidth() -> some View {
        HStack(spacing: 0) {
            self.frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: 124, height: 1)
        }
    }
}

struct PersonalSummary: View {
    let totals: Totals
    let expanded: Bool

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "person.fill").foregroundStyle(.orange)
                Text("个人支出").font(.headline)
                Text("不扣减净收入").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Text("¥" + digits(totals.personalTotal)).font(.headline).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            if expanded {
                Divider()
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                    ForEach(Kind.allCases.filter { $0.group == .personal }) { kind in
                        VStack(spacing: 4) {
                            Text(kind.title).font(.caption).foregroundStyle(.secondary)
                            Text("¥" + digits(totals.personalExpenses[kind, default: 0]))
                                .font(.subheadline.weight(.medium)).monospacedDigit()
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }.frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(16).background(Color.surface, in: RoundedRectangle(cornerRadius: 19))
    }
}

struct DriveMetrics: View {
    let totals: Totals
    var body: some View {
        HStack(spacing: 0) {
            stat("订单", String(totals.count), "单")
            Divider().frame(height: 26)
            stat("里程", digits(totals.distance, short: true), "km")
            Divider().frame(height: 26)
            stat("每公里收入", totals.perKM.map { digits($0) } ?? "—", "元")
        }.padding(.vertical, 16).background(Color.surface, in: RoundedRectangle(cornerRadius: 19))
    }

    private func stat(_ name: String, _ value: String, _ unit: String) -> some View {
        VStack(spacing: 6) {
            Text(name).font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(.title3, design: .rounded, weight: .semibold))
                Text(unit).font(.caption2).foregroundStyle(.secondary)
            }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.45)
        }.padding(.horizontal, 4).frame(maxWidth: .infinity)
    }
}

struct EntryRow: View {
    let row: Entry
    @Binding var draft: Draft?
    var body: some View {
        let ride = row.kind == .ride
        Button {
            draft = Draft(kind: row.kind, date: row.date, original: row)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: row.kind.symbol).font(.headline)
                    .frame(width: 42, height: 42).foregroundStyle(row.kind.tint)
                    .background(row.kind.tint.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.kind.title).font(.body.weight(.medium))
                    Text(row.date.label("HH:mm") + (ride ? " · \(digits(row.distance, short: true)) km" : ""))
                        .font(.caption).foregroundStyle(.secondary)
                    if !row.note.isEmpty {
                        Text(row.note).lineLimit(1).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 2)
                Text((ride ? "+¥" : "−¥") + digits(row.cents))
                    .font(.system(.body, design: .rounded, weight: .semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(ride ? Color.ocean : .primary)
            }.padding(.vertical, 13).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
