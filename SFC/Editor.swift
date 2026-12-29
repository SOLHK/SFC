import SwiftUI

struct Editor: View {
    @EnvironmentObject var ledger: Ledger
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: Field?
    private enum Field { case amount, distance, note }

    let item: Draft
    let didSave: (Date) -> Void
    @State private var kind: Kind
    @State private var date: Date
    @State private var money: String
    @State private var km: String
    @State private var note: String
    @State private var error: String?
    @State private var deleting = false
    private var ride: Bool { kind == .ride }
    private var editing: Bool { item.original != nil }
    private var valid: Bool { units(money) != nil && (!ride || units(km) != nil) && note.count <= 200 }

    init(item: Draft, didSave: @escaping (Date) -> Void) {
        self.item = item
        self.didSave = didSave
        _kind = State(initialValue: item.kind)
        _date = State(initialValue: item.date)
        _money = State(initialValue: item.original.map { digits($0.cents, short: true) } ?? "")
        _km = State(initialValue: item.original.map { digits($0.distance, short: true) } ?? "")
        _note = State(initialValue: item.original?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                if !ride {
                    Section("个人支出 · 不扣净收入") {
                        categories(.personal, columns: 3)
                    }
                    Section("跑车支出 · 扣减净收入") {
                        categories(.driving, columns: 4)
                    }
                }
                Section {
                    number(ride ? "实收车费" : kind.title, unit: "元", text: $money, field: .amount)
                    if ride { number("订单里程", unit: "公里", text: $km, field: .distance) }
                } footer: {
                    if (!money.isEmpty && units(money) == nil) || (ride && !km.isEmpty && units(km) == nil) {
                        Text("请输入大于 0 的数字，整数最多 7 位，小数最多 2 位。").foregroundStyle(.red)
                    } else if kind.group == .personal {
                        Text("个人支出单独统计，不扣减跑车净收入。")
                    } else if !ride {
                        Text("这笔费用计入跑车支出。")
                    } else if let income = units(money), let distance = units(km) {
                        Text("每公里收入 ¥" + digits(Int((Double(income) * 100 / Double(distance)).rounded())))
                    }
                }
                Section {
                    DatePicker("时间", selection: $date, in: Date(timeIntervalSince1970: 0)...Date(),
                               displayedComponents: [.date, .hourAndMinute])
                    TextField("备注（选填）", text: $note, axis: .vertical).focused($focus, equals: .note)
                        .lineLimit(1...4)
                    if note.count > 200 { Text("备注最多 200 字").foregroundStyle(.red) }
                }
                if editing {
                    Section {
                        Button("删除这笔记录", role: .destructive) { deleting = true }
                            .confirmationDialog("删除后无法恢复", isPresented: $deleting, titleVisibility: .visible) {
                                Button("确认删除", role: .destructive) { remove() }
                            }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(editing ? (ride ? "编辑订单" : "编辑支出") : (ride ? "记一单" : "记支出"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("保存", action: save).disabled(!valid) }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    if ride && focus == .amount { Button("下一项") { focus = .distance } }
                    Button("完成") { focus = nil }
                }
            }
            .onAppear { if ride && !editing { focus = .amount } }
            .alert("未能保存", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("知道了") { error = nil }
            } message: { Text(error ?? "") }
        }
    }

    private func categories(_ group: Kind.Group, columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: columns), spacing: 12) {
            ForEach(Kind.allCases.filter { $0.group == group }) { k in
                Button {
                    kind = k
                    if !editing { focus = .amount }
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: k.symbol).font(.title3)
                            .foregroundStyle(kind == k ? Color.white : k.tint)
                            .frame(width: 42, height: 42)
                            .background(kind == k ? k.tint : k.tint.opacity(0.1), in: Circle())
                        Text(k.title).font(.caption.weight(kind == k ? .bold : .regular))
                            .foregroundStyle(kind == k ? k.tint : Color.primary)
                    }.frame(maxWidth: .infinity).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(kind == k ? .isSelected : [])
            }
        }.padding(.vertical, 5)
    }

    private func number(_ title: String, unit: String, text: Binding<String>, field: Field) -> some View {
        HStack {
            Text(title)
            TextField("0.00", text: text)
                .keyboardType(.decimalPad).focused($focus, equals: field)
                .font(.system(.title2, design: .rounded, weight: .semibold))
                .multilineTextAlignment(.trailing).accessibilityLabel(title)
            Text(unit).font(.subheadline).foregroundStyle(.secondary)
        }.padding(.vertical, 7)
    }

    private func save() {
        guard valid, let cents = units(money) else { return }
        let distance = ride ? (units(km) ?? 0) : 0
        let memo = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let new = item.original?.updated(kind: kind, cents: cents, distance: distance, date: date, note: memo)
            ?? Entry(kind: kind, cents: cents, distance: distance, date: date, note: memo)
        do {
            try ledger.save(new, replacing: item.original)
            didSave(date)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }

    private func remove() {
        guard let old = item.original else { return }
        do {
            try ledger.save(old.deleted(), replacing: old)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
