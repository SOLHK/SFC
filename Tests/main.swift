import Foundation

let fm = FileManager.default
let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try fm.createDirectory(at: folder, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: folder) }
precondition(units("0.01") == 1 && units("12.3") == 1230 && units("1,23") == 123)
for s in ["", ".", "-2", "0", "0.001", "5..3", "abc", "10000000", "1e5"] { precondition(units(s) == nil) }
precondition(digits(-305) == "−3.05" && digits(300, short: true) == "3")
precondition(Totals([]).perKM == nil)
let ride = Entry(kind: .ride, cents: 5230, distance: 2130, date: Date(), note: "测试")
try MainActor.assumeIsolated {
    let url = folder.appendingPathComponent("local/Ledger.json")
    let initial = Ledger(file: url)
    precondition(initial.loadingError == nil && initial.entries.isEmpty)
    try initial.save(ride, replacing: nil)
    let reopened = Ledger(file: url)
    precondition(reopened.entries == [ride])
    let changed = ride.updated(kind: .ride, cents: 9000, distance: 3025, date: Date(), note: "改价")
    try reopened.save(changed, replacing: ride)
    let edited = Ledger(file: url)
    precondition(edited.entries == [changed])
    do {
        try edited.save(ride.deleted(), replacing: ride)
        fatalError("Stale edit accepted")
    } catch BookError.conflict {}
    try edited.save(changed.deleted(), replacing: changed)
    let final = Ledger(file: url)
    precondition(final.loadingError == nil && final.entries.isEmpty)
    print("PASS: new local book, save, reopen, edit, stale edit rejection, delete, reopen")
}
var a = Book(), b = Book()
a.accept(ride)
for k in Kind.allCases.dropFirst() {
    b.accept(Entry(kind: k, cents: 100, distance: 0, date: Date()))
}
let idA = UUID(), idB = UUID()
a = try FolderSync.exchange(a, in: folder, writer: idA)
b = try FolderSync.exchange(b, in: folder, writer: idB)
a = try FolderSync.exchange(a, in: folder, writer: idA)
precondition(a == b && a.visible.count == Kind.allCases.count)
let totals = Totals(a.visible)
precondition(totals.count == 1 && totals.income == 5230 && totals.drivingExpense == 400)
precondition(totals.distance == 2130 && totals.net == 4830 && totals.perKM == 246 && totals.costs.count == 4)
precondition(totals.personalExpenses == [.breakfast: 100, .lunch: 100, .dinner: 100,
                                         .milkTea: 100, .coffee: 100, .other: 100])
precondition(totals.personalTotal == 600)
precondition(totals.costs == [.charge: 100, .fuel: 100, .toll: 100, .parking: 100])
// Existing "other" entries retain their category and no longer reduce net income.
let other = Entry(kind: .other, cents: 1800, distance: 0, date: ride.date, note: "奶茶")
let day = [
    Entry(kind: .ride, cents: 31087, distance: 23700, date: ride.date),
    Entry(kind: .fuel, cents: 13185, distance: 0, date: ride.date),
    Entry(kind: .lunch, cents: 2210, distance: 0, date: ride.date)
]
let daily = Totals(day + [other])
precondition(daily.net == 17902 && daily.drivingExpense == 13185 && daily.personalTotal == 4010)
for kind in [Kind.milkTea, .coffee] {
    let drink = other.updated(kind: kind, cents: 1800, distance: 0, date: ride.date, note: "")
    let revised = Totals(day + [drink])
    precondition(revised.net == daily.net && revised.personalExpenses[kind] == 1800)
}
let lunch = Entry(kind: .lunch, cents: 1850, distance: 0, date: Date())
let snack = Entry(kind: .lunch, cents: 375, distance: 0, date: Date())
let personal = Totals([lunch, snack])
precondition(personal.net == 0 && personal.drivingExpense == 0 && personal.costs.isEmpty)
precondition(personal.personalTotal == 2225 && personal.personalExpenses[.lunch] == 2225)
var changes = Book()
changes.accept(lunch)
let parking = lunch.updated(kind: .parking, cents: 1850, distance: 0, date: lunch.date, note: "")
changes.accept(parking)
let moved = Totals(changes.visible)
precondition(moved.net == -1850 && moved.personalTotal == 0)
let dinner = parking.updated(kind: .dinner, cents: 1850, distance: 0, date: lunch.date, note: "")
changes.accept(dinner)
let restored = Totals(changes.visible)
precondition(restored.net == 0 && restored.personalTotal == 1850)
changes.accept(dinner.deleted())
precondition(Totals(changes.visible).personalTotal == 0)
print("PASS: personal expenses excluded from driving costs and net, personal breakdown, category changes and deletion")
let edit = ride.updated(kind: .ride, cents: 8888, distance: 3210, date: Date(), note: "")
a.accept(edit)
a = try FolderSync.exchange(a, in: folder, writer: idA)
b = try FolderSync.exchange(b, in: folder, writer: idB)
precondition(Totals(b.visible).income == 8888 && a == b)
b.accept(edit.deleted())
b = try FolderSync.exchange(b, in: folder, writer: idB)
a.accept(edit.updated(kind: .ride, cents: 5000, distance: 3000, date: Date(), note: ""))
a = try FolderSync.exchange(a, in: folder, writer: idA)
precondition(a == b && a.visible.count == Kind.allCases.count - 1 && Totals(a.visible).net == -400)
let broken = folder.appendingPathComponent("SFC-\(UUID().uuidString).json")
try Data("bad".utf8).write(to: broken)
do {
    _ = try FolderSync.exchange(a, in: folder, writer: idA)
    fatalError("Unreadable book was ignored")
} catch is DecodingError {}
print("PASS: fixed point, all categories, totals, disk, two writers, edit, deletion, damaged file")
if CommandLine.arguments.count > 1 {
    var sample = Book()
    let start = Calendar.current.startOfDay(for: Date())
    let fixtures: [(Kind, Int, Int, Int)] = [
        (.breakfast, 950, 0, 435), (.ride, 5200, 2440, 485), (.ride, 3860, 1720, 551),
        (.charge, 3270, 0, 610), (.ride, 6800, 3120, 679), (.lunch, 1800, 0, 723),
        (.ride, 4280, 1930, 807), (.ride, 5520, 2610, 920)
    ]
    for (k, c, km, minutes) in fixtures {
        sample.accept(Entry(kind: k, cents: c, distance: km, date: start.addingTimeInterval(Double(minutes * 60))))
    }
    try sample.write(URL(fileURLWithPath: CommandLine.arguments[1]))
}
