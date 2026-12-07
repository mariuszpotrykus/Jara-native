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

var p = TranscriptProgress(duration: 1800)
test("30 minut = 72 fragmenty", p.total == 72 && p.next == 0)
test("przedział 71", p.interval(at: 71).0 == 1775 && p.interval(at: 71).1 == 25)
let long = TranscriptProgress(duration: 8*3600)
test("8 godzin = 1152 fragmenty", long.total == 1152)
let short = TranscriptProgress(duration: 26.25)
test("niepełny ostatni fragment", short.total == 2 && short.interval(at: 1).1 == 1.25)
p.append("Muszę wycenić obudowy.", engine: .apple)
p.append("", engine: .apple)
let restored = try JSONDecoder().decode(TranscriptProgress.self, from: JSONEncoder().encode(p))
test("wznowienie z JSON", restored == p && restored.next == 2 && !restored.finished)
p.append("Trzeba zamówić magnesy.", engine: .whisper)
test("zmiana silnika zachowuje wcześniejszy tekst", p.engines == [.apple,.apple,.whisper] && p.text == "Muszę wycenić obudowy.\nTrzeba zamówić magnesy.")
test("zadania z wielu fragmentów", drafts(p.text).count == 2)
var one = TranscriptProgress(duration: 1)
one.append("Test", engine: .apple); one.append("Nadmiar", engine: .whisper)
test("koniec i brak nadpisania", one.finished && one.text == "Test" && one.next == 1)
let old = """
{"conversations":[{"id":"AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA","date":0,"file":"old.m4a","text":"notatka","isCommand":false}],"tasks":[{"id":"BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB","title":"Stare zadanie","done":false}]}
"""
let legacy = try JSONDecoder().decode(Stored.self, from: Data(old.utf8))
test("migracja 0.2 bez utraty zadań i notatek", legacy.conversations[0].transcriptProgress == nil && legacy.conversations[0].text == "notatka" && legacy.conversations[0].file == "old.m4a" && legacy.tasks[0].title == "Stare zadanie")
var migrated = legacy; migrated.conversations[0].transcriptProgress = p
let roundTrip = try JSONDecoder().decode(Stored.self, from: JSONEncoder().encode(migrated))
test("utrwalanie stanu 0.3", roundTrip.conversations[0].transcriptProgress == p && roundTrip.tasks.count == 1 && roundTrip.conversations[0].id == legacy.conversations[0].id)
