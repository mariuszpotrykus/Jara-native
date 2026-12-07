import Foundation
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Warsaw")!
let base = cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 8))!
func drafts(_ s: String, _ voice: Bool = false) -> [TaskDraft] { TaskParser.drafts(s, voice: voice, base: base, calendar: cal) }
func test(_ name: String, _ condition: @autoclosure () -> Bool) { if !condition() { print("FAIL: \(name)"); exit(1) }; print("PASS: \(name)") }
let a = drafts("Jara, przypomnij mi jutro o 10, żebym zadzwonił do dostawcy", true)
print(a)
test("jutro o 10", a.count == 1 && cal.component(.day, from: a[0].due!) == 8 && cal.component(.hour, from: a[0].due!) == 10 && a[0].title.contains("dostawcy"))
let b = drafts("Muszę wycenić obudowy do PRO. Trzeba zamówić magnesy jutro.")
print(b)
test("dwa zadania", b.count == 2 && b[1].dateOnly && b[0].due == nil)
let c = drafts("Przypomnij mi za godzinę zadzwonić do Firmao", true)
print(c)
test("za godzinę", c.count == 1 && c[0].due == base.addingTimeInterval(3600))
let d = drafts("Dodaj zadanie zadzwonić jutro o dziesiątej do Piotra", true)
print(d)
test("godzina słownie", d.count == 1 && d[0].due != nil && cal.component(.hour, from: d[0].due!) == 10 && d[0].title.contains("do Piotra"))
let e = drafts("Dzisiaj o 9:30 muszę wysłać ofertę")
test("godzina z minutami", e.count == 1 && e[0].due != nil && cal.component(.minute, from: e[0].due!) == 30)
test("rozmowa bez polecenia", drafts("Dostawa przyjechała. Groty zostały zabrane.").isEmpty)
test("polecenie nawigacji", TaskParser.intent("Jara, pokaż zadania.") == .tasks)
test("dzisiejsze", TaskParser.intent("Co mam dzisiaj do zrobienia?") == .today)
test("rozmowy", TaskParser.intent("Pokaż rozmowy") == .conversations)
let f = drafts("Przypomnij mi o 7 zadzwonić", true)
test("miniona godzina bez daty", f.count == 1 && f[0].due == nil)

test("negacja", drafts("Nie muszę zamawiać magnesów.").isEmpty)
test("nieznana komenda nawigacyjna", drafts("Pokaż pogodę", true).isEmpty)
