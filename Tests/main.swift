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

let meetingConversation = Conversation(date: base, file: "meeting.m4a", text: "Piotr: Potrzeba 200 obudów. Mariusz: Sprawdzę ceny jutro. Piotr: Zamówię magnesy.", isCommand: false)
let existingTask = Todo(title: "Zamówić magnesy", due: nil, done: true)
let oldStored = Stored(conversations: [meetingConversation], tasks: [existingTask])
let meetingJSON = """
{"format":"JARA_AI_RESULT_V1","meeting_id":"\(meetingConversation.id.uuidString)","title":"Zapotrzebowanie produkcji","summary":"Omówiono dostawy obudów i magnesów.","decisions":["200 obudów"],"notes":["Brak ustalonej godziny"],"tasks":[{"title":"Sprawdzić ceny 200 obudów","owner":"Mariusz","due":"2026-12-08","context":"Brak obudów","evidence":"Sprawdzę ceny jutro.","existing_task_id":null},{"title":"Zamówić magnesy","owner":"Piotr","due":null,"context":"Produkcja","evidence":"Zamówię magnesy.","existing_task_id":null},{"title":"Ustalić ilość procesorów","owner":null,"due":null,"context":"Do wyjaśnienia","evidence":"Ile procesorów?","existing_task_id":null}]}
"""
let mr = try MeetingAnalysis.parse(meetingJSON, conversation: meetingConversation.id)
test("import pełnego opisu i zadań", mr.tasks.count == 3 && mr.decisions == ["200 obudów"])
let fenced = try MeetingAnalysis.parse("```json\n" + meetingJSON + "\n```", conversation: meetingConversation.id)
test("import bloku Markdown", fenced.meeting_id == mr.meeting_id && fenced.tasks.count == 3)
test("odrzucenie obcego identyfikatora", (try? MeetingAnalysis.parse(meetingJSON, conversation: UUID())) == nil)
test("odrzucenie niepełnego JSON", (try? MeetingAnalysis.parse(String(meetingJSON.dropLast()), conversation: meetingConversation.id)) == nil)
test("odrzucenie błędnego formatu", (try? MeetingAnalysis.parse(meetingJSON.replacingOccurrences(of: "JARA_AI_RESULT_V1", with: "OTHER"), conversation: meetingConversation.id)) == nil)
test("odrzucenie pojedynczego słowa", (try? MeetingAnalysis.parse(meetingJSON.replacingOccurrences(of: "Sprawdzić ceny 200 obudów", with: "Sprawdzić"), conversation: meetingConversation.id)) == nil)
test("odrzucenie nieprawidłowej daty", (try? MeetingAnalysis.parseDue("2026-02-30")) == nil)
let timedDue = try MeetingAnalysis.parseDue("2026-12-08T10:00:00+01:00")
test("godzina z przesunięciem strefy", timedDue.0 != nil && !timedDue.1 && cal.component(.hour, from: timedDue.0!) == 10)
let dayDue = try MeetingAnalysis.parseDue("2026-12-08", zone: cal.timeZone)
test("dzień bez godziny", dayDue.1 && cal.component(.day, from: dayDue.0!) == 8)
let md = try MeetingAnalysis.proposals(mr, tasks: oldStored.tasks)
test("zatwierdzanie tylko własnego zadania domyślnie", md[0].selected && !md[1].selected && !md[2].selected)
test("wykrywanie zapisanego wykonanego zadania", md[1].existingID == existingTask.id)
var duplicateResult = mr; duplicateResult.tasks.append(mr.tasks[0])
let deduped = try MeetingAnalysis.proposals(duplicateResult, tasks: oldStored.tasks)
test("duplikaty propozycji", deduped.count == 3)
let plan = MeetingAnalysis.commitPlan(result: mr, drafts: md, conversation: meetingConversation, stored: oldStored)
test("zapis spotkania z datą źródłową", plan.0.meetings?.count == 1 && plan.0.meetings?.first?.date == base)
test("zapis wyłącznie zatwierdzonego zadania", plan.1.count == 1 && plan.0.tasks.count == 2 && plan.0.tasks[0].done)
test("powiązanie z istniejącym i nowym zadaniem", plan.0.meetings?.first?.tasks.compactMap(\.taskID).count == 2)
test("pozostawienie odrzuconych propozycji w opisie", plan.0.meetings?.first?.tasks.last?.taskID == nil)
let again = try MeetingAnalysis.proposals(mr, tasks: plan.0.tasks)
let repeatPlan = MeetingAnalysis.commitPlan(result: mr, drafts: again, conversation: meetingConversation, stored: plan.0)
test("ponowny import bez duplikatów", repeatPlan.1.isEmpty && repeatPlan.0.tasks.count == 2 && repeatPlan.0.meetings?.count == 1)
let emptyResult = MeetingResult(format: "JARA_AI_RESULT_V1", meeting_id: meetingConversation.id, title: "Spotkanie", summary: "Brak zadań", decisions: [], notes: [], tasks: [])
let emptyPlan = MeetingAnalysis.commitPlan(result: emptyResult, drafts: [], conversation: meetingConversation, stored: oldStored)
test("zapis spotkania bez zadań", emptyPlan.0.meetings?.count == 1 && emptyPlan.1.isEmpty)
test("wyszukiwarka bez polskich znaków", plan.0.meetings?.first?.matches("obudow") == true && plan.0.meetings?.first?.matches("niewystepujace") == false)
let storedAgain = try JSONDecoder().decode(Stored.self, from: JSONEncoder().encode(plan.0))
test("utrwalanie spotkań i powiązań", storedAgain.meetings?.first?.tasks.first?.taskID == plan.1.first?.id && storedAgain.tasks.count == 2)
test("odczyt starszego stanu bez spotkań", legacy.meetings == nil)
let exp = MeetingAnalysis.export(meetingConversation, tasks: oldStored.tasks, includeTasks: false)
test("eksport pełnego tekstu i instrukcji bez listy zadań", exp.contains(meetingConversation.text) && exp.contains(meetingConversation.id.uuidString) && exp.contains("JARA_AI_RESULT_V1") && !exp.contains(existingTask.id.uuidString))
test("opcjonalny eksport zapisanych zadań", MeetingAnalysis.export(meetingConversation, tasks: oldStored.tasks, includeTasks: true).contains(existingTask.id.uuidString))
let checkedEvidence = try MeetingAnalysis.proposals(mr, tasks: [], transcript: meetingConversation.text)
test("cytat źródłowy w transkrypcji", checkedEvidence[0].selected && MeetingAnalysis.evidenceMatches(mr.tasks[0].evidence, transcript: meetingConversation.text))
var badEvidence = mr; badEvidence.tasks[0].evidence = "Wymyślony cytat."
let unchecked = try MeetingAnalysis.proposals(badEvidence, tasks: [], transcript: meetingConversation.text)
test("brak cytatu nie zaznacza zadania", !unchecked[0].selected)
let later = Conversation(date: base.addingTimeInterval(86400), file: "later.m4a")
var laterResult = emptyResult; laterResult.meeting_id = later.id
let both = MeetingAnalysis.commitPlan(result: laterResult, drafts: [], conversation: later, stored: plan.0)
test("spotkania posortowane od najnowszego", both.0.meetings?.map(\.id) == [later.id, meetingConversation.id])

// 0.4.1: task list management, migration, priority import.
let yesterday = cal.date(byAdding: .day, value: -1, to: base)!
let tomorrow = cal.date(byAdding: .day, value: 1, to: base)!
let dayStart = cal.startOfDay(for: base)
let urgentTask = Todo(title: "Wycenić obudowy", due: yesterday, priority: .urgent, createdAt: base, source: .manual)
let highTask = Todo(title: "Zamówić magnesy", due: tomorrow, priority: .high, createdAt: base.addingTimeInterval(1), source: .voice)
let todayTask = Todo(title: "Sprawdzić dostawę", due: dayStart, dateOnly: true, priority: .normal, createdAt: base.addingTimeInterval(2), source: .manual)
let lowTask = Todo(title: "Ułożyć dokumenty", due: nil, priority: .low, createdAt: base.addingTimeInterval(3), source: .meeting)
let completedTask = Todo(title: "Odebrać przesyłkę", due: yesterday, done: true, priority: .urgent)
let sample = [todayTask, lowTask, completedTask, highTask, urgentTask]
func visible(_ filter: TaskFilters = TaskFilters(), _ order: TaskSort = .priority, _ query: String = "") -> [Todo] { TaskListLogic.visible(sample, query: query, filters: filter, sort: order, now: base, calendar: cal) }
test("starsze zadania: domyślny normalny, brak fikcyjnej daty i źródła", legacy.tasks[0].effectivePriority == .normal && legacy.tasks[0].createdAt == nil && legacy.tasks[0].source == nil)
test("priorytet malejąco", visible().map { $0.urgency(now: base, calendar: cal) } == [.urgent,.urgent,.urgent,.urgent,.low])
test("priorytet rosnąco", visible(TaskFilters(), .priorityLow).first?.id == lowTask.id)
test("termin najbliższy: bez terminu na końcu", visible(TaskFilters(), .due).last?.id == lowTask.id && visible(TaskFilters(), .due).first?.due == yesterday)
test("termin najdalszy: bez terminu na końcu", visible(TaskFilters(), .dueLate).first?.id == highTask.id && visible(TaskFilters(), .dueLate).last?.id == lowTask.id)
test("najnowsze", visible(TaskFilters(), .newest).first?.id == lowTask.id)
test("najstarsze: starsze dane przed nowymi", visible(TaskFilters(), .oldest).first?.id == completedTask.id)
test("alfabetycznie A-Z", visible(TaskFilters(), .az).first?.id == completedTask.id)
test("alfabetycznie Z-A", visible(TaskFilters(), .za).first?.id == highTask.id)
test("wyszukiwanie bez znaków diakrytycznych i wielowyrazowe", visible(TaskFilters(), .priority, "WYCENIC OBUDOWY").map(\.id) == [urgentTask.id])
test("filtry łączne", visible(TaskFilters(status: .open, due: .overdue, priority: .urgent, source: .manual)).map(\.id) == [urgentTask.id])
test("zaległe nie obejmują wykonanych i całego dzisiejszego dnia", visible(TaskFilters(due: .overdue)).map(\.id) == [urgentTask.id])
test("filtr dzisiaj", visible(TaskFilters(due: .today)).map(\.id) == [todayTask.id])
test("filtr jutro", visible(TaskFilters(due: .tomorrow)).map(\.id) == [highTask.id])
test("filtr 7 dni", Set(visible(TaskFilters(due: .week)).map(\.id)) == Set([todayTask.id,highTask.id]))
test("przyszłe z całym dzisiejszym dniem", Set(visible(TaskFilters(due: .future)).map(\.id)) == Set([todayTask.id,highTask.id]))
test("bez terminu", visible(TaskFilters(due: .none)).map(\.id) == [lowTask.id])
test("z terminem", visible(TaskFilters(due: .dated)).count == 4)
test("wykonane", visible(TaskFilters(status: .done)).map(\.id) == [completedTask.id])
test("źródło głosowe", visible(TaskFilters(source: .voice)).map(\.id) == [highTask.id])
test("brak dopasowań", visible(TaskFilters(priority: .low), .priority, "obudowy").isEmpty)
test("zapis priorytetu i źródła", try! JSONDecoder().decode(Todo.self, from: JSONEncoder().encode(urgentTask)).effectivePriority == .urgent && (try! JSONDecoder().decode(Todo.self, from: JSONEncoder().encode(urgentTask))).source == .manual)
var priorityResult = mr; priorityResult.tasks[0].priority = .urgent
let priorityDrafts = try MeetingAnalysis.proposals(priorityResult, tasks: oldStored.tasks)
let priorityPlan = MeetingAnalysis.commitPlan(result: priorityResult, drafts: priorityDrafts, conversation: meetingConversation, stored: oldStored)
test("priorytet z analizy ChatGPT", priorityDrafts[0].priority == .urgent && priorityPlan.1[0].effectivePriority == .urgent && priorityPlan.1[0].source == .meeting)
test("wyszukiwanie kontekstu spotkania", TaskListLogic.visible(priorityPlan.0.tasks, meetings: priorityPlan.0.meetings ?? [], query: "zapotrzebowanie produkcji").count == 2)
test("ponowne powiązanie nie zmienia priorytetu", try! MeetingAnalysis.proposals(mr, tasks: priorityPlan.0.tasks)[0].priority == .urgent)
test("instrukcja priorytetów w eksporcie", MeetingAnalysis.export(meetingConversation, tasks: [urgentTask], includeTasks: true).contains("priorytet: urgent"))

let mail = "Od: Piotr\nTemat: Komponenty\nMariusz, potrzebujemy wyceny 200 obudów do PRO. Sprawdź również dostępność procesorów. Informacje potrzebuję najpóźniej w czwartek do 12:00."
let photoDrafts = PhotoTaskLogic.local(mail, date: base, calendar: cal, tasks: [])
print(photoDrafts)
test("foto: dwie kompletne propozycje", photoDrafts.map(\.title) == ["Wycenić 200 obudów do PRO", "Sprawdzić dostępność procesorów"])
test("foto: wspólny termin czwartek 12", photoDrafts.allSatisfy { $0.due.map { cal.component(.day, from: $0) == 10 && cal.component(.hour, from: $0) == 12 } == true })
test("foto: lokalne propozycje wymagają zatwierdzenia", photoDrafts.allSatisfy { !$0.selected })
test("foto: nie tworzy polecenia z samego czasownika", PhotoTaskLogic.local("Sprawdź. Wyceń to. Od: Piotr", date: base, calendar: cal, tasks: []).isEmpty)
test("foto: negacje, pytania i cytowana historia", PhotoTaskLogic.local("Nie zamów obudów.\nSprawdź dostępność?\n> Wyceń procesory.\nTemat: Sprawdź obudowy", date: base, calendar: cal, tasks: []).isEmpty)
let pair = PhotoTaskLogic.local("Wyceń obudowy i sprawdź procesory.", date: base, calendar: cal, tasks: [])
test("foto: dwa polecenia w zdaniu", pair.count == 2)
test("foto: brak wymyślonej daty", pair.allSatisfy { $0.due == nil })
let photoID = UUID()
var photoApproved = photoDrafts; photoApproved[0].selected = true; photoApproved[0].priority = .high
let photoPlan = PhotoTaskLogic.plan(drafts: photoApproved, stored: Stored(), id: photoID, date: base, files: ["photo-test.jpg"], text: mail)
test("foto: zapis tylko zatwierdzonego zadania", photoPlan.1.count == 1 && photoPlan.0.tasks[0].effectivePriority == .high && photoPlan.0.meetings == nil)
test("foto: źródło z obrazem i kontekstem", photoPlan.1[0].source == .photo && photoPlan.1[0].photoOrigin?.files == ["photo-test.jpg"] && photoPlan.1[0].photoOrigin?.text == mail)
test("foto: ponowny zapis nie dubluje zadań", PhotoTaskLogic.plan(drafts: photoApproved, stored: photoPlan.0, id: photoID, date: base, files: [], text: mail).1.isEmpty)
test("foto: filtr źródła i wyszukiwanie OCR", TaskListLogic.visible(photoPlan.0.tasks, query: "procesorow", filters: TaskFilters(source: .photo)).count == 1)
let photoReload = try JSONDecoder().decode(Stored.self, from: JSONEncoder().encode(photoPlan.0))
test("foto: metadane po ponownym odczycie", photoReload.tasks[0].photoOrigin == photoPlan.1[0].photoOrigin)
test("foto: starsze zadania nie mają zdjęć", legacy.tasks[0].photoOrigin == nil)
let photoExport = PhotoTaskLogic.export(id: photoID, date: base, text: mail, tasks: photoPlan.1, includeTasks: false)
test("foto: eksport z identyfikatorem i instrukcją, bez listy zadań", photoExport.contains("JARA_AI_PHOTO_EXPORT_V1") && photoExport.contains(photoID.uuidString) && !photoExport.contains(photoPlan.1[0].id.uuidString))
let photoJSON = """
{"format":"JARA_AI_PHOTO_RESULT_V1","meeting_id":"\(photoID.uuidString)","title":"Mail","summary":"Prośba o wycenę","decisions":[],"notes":[],"tasks":[{"title":"Wycenić obudowy","owner":"Mariusz","due":null,"context":"Produkcja PRO","evidence":"potrzebujemy wyceny 200 obudów do PRO","existing_task_id":null,"priority":"high"}]}
"""
let photoResult = try PhotoTaskLogic.parse(photoJSON, id: photoID)
test("foto: poprawny import JSON", photoResult.tasks.count == 1 && photoResult.tasks[0].priority == .high)
test("foto: odrzuca zły identyfikator", (try? PhotoTaskLogic.parse(photoJSON, id: UUID())) == nil)
test("foto: odrzuca format spotkania", (try? PhotoTaskLogic.parse(photoJSON.replacingOccurrences(of: "JARA_AI_PHOTO_RESULT_V1", with: "JARA_AI_RESULT_V1"), id: photoID)) == nil)
test("foto: odrzuca błędny JSON", (try? PhotoTaskLogic.parse("{", id: photoID)) == nil)
test("foto: akceptuje blok markdown", (try? PhotoTaskLogic.parse("```json\n" + photoJSON + "\n```", id: photoID)) != nil)

// Sign in with ChatGPT: pure protocol tests (no live account or network).
let cbURL = URL(string: "http://127.0.0.1:1455/auth/callback?state=test&code=abc&client_id=oaiapp_demo")!
let cb = try ChatGPTWire.callback(cbURL,state:"test",previous:nil)
test("SIWC: callback code and issued client", cb.code == "abc" && cb.client == "oaiapp_demo")
test("SIWC: rejects bad state", (try? ChatGPTWire.callback(cbURL,state:"other",previous:nil)) == nil)
test("SIWC: rejects different registered client", (try? ChatGPTWire.callback(cbURL,state:"test",previous:"oaiapp_other")) == nil)
test("SIWC: rejects missing client", (try? ChatGPTWire.callback(URL(string:"http://127.0.0.1/auth/callback?state=test&code=abc")!,state:"test",previous:nil)) == nil)
test("SIWC: denies access_denied", (try? ChatGPTWire.callback(URL(string:"http://127.0.0.1/auth/callback?state=test&error=access_denied")!,state:"test",previous:nil)) == nil)
test("SIWC: rejects duplicate state", (try? ChatGPTWire.callback(URL(string:"http://127.0.0.1/auth/callback?state=test&state=test&code=abc&client_id=oaiapp_demo")!,state:"test",previous:nil)) == nil)
test("SIWC: rejects remote callback", (try? ChatGPTWire.callback(URL(string:"https://example.com/auth/callback?state=test&code=abc&client_id=oaiapp_demo")!,state:"test",previous:nil)) == nil)
test("SIWC: scope exact match", ChatGPTWire.hasPermission("openid chatgpt.tokens.use.direct") && !ChatGPTWire.hasPermission("openid chatgpt.tokens.use.direct.other"))
let blob = Data([0,255,1,128]); test("SIWC: base64url roundtrip", ChatGPTWire.unb64(ChatGPTWire.b64(blob)) == blob && !ChatGPTWire.b64(blob).contains("="))
test("SIWC: form encodes reserved characters", String(data:ChatGPTWire.form(["x":"a+b &c"]),encoding:.utf8) == "x=a%2Bb%20%26c")
let req = try JSONSerialization.jsonObject(with:ChatGPTWire.requestBody(model:"test",prompt:"hello")) as! [String:Any]
test("SIWC: request store false and stream true", req["store"] as? Bool == false && req["stream"] as? Bool == true && req["previous_response_id"] == nil)
var stream = ChatGPTWire.Stream(); try stream.receive("{\"type\":\"response.output_text.delta\",\"delta\":\"Ja\"}"); try stream.receive("{\"type\":\"response.output_text.delta\",\"delta\":\"ra\"}")
test("SIWC: incomplete stream rejected", (try? stream.finish()) == nil)
try stream.receive("{\"type\":\"response.completed\"}"); let completedText = try stream.finish(); test("SIWC: completed stream joined", completedText == "Jara")
var failed = ChatGPTWire.Stream(); test("SIWC: limit failure rejected", (try? failed.receive("{\"type\":\"response.failed\",\"response\":{\"error\":{\"code\":\"subscription_sharing_usage_limit_exceeded\"}}}")) == nil)
let der = ChatGPTWire.rsaDER(n:Data([0x80]),e:Data([3])); test("SIWC: RSA DER positive integer", der == Data([0x30,7,2,2,0,0x80,2,1,3]))

// 0.6.1: raw transport framing, including actual SSE separators.
func parseSSE(_ raw: String) throws -> String {
    var s = ChatGPTWire.SSE()
    for b in raw.utf8 { try s.push(b); if s.completed { break } }
    return try s.finish()
}
let sseA = "data: {\"type\":\"response.output_text.delta\",\"delta\":\"Zażółć \"}"
let sseB = "data: {\"type\":\"response.output_text.delta\",\"delta\":\"gęślą\"}"
let sseC = "data: {\"type\":\"response.completed\"}"
for sep in ["\n", "\r\n", "\r"] {
    let raw = [": heartbeat", "", "event: response.output_text.delta", sseA, "", sseB, "", sseC, "", ""].joined(separator: sep)
    test("SSE: separator \(sep.debugDescription), Unicode i wiele zdarzeń", (try? parseSSE(raw)) == "Zażółć gęślą")
}
test("SSE: wieloliniowe data", (try? parseSSE("data: {\"type\":\"response.output_text.delta\",\ndata: \"delta\":\"OK\"}\n\n" + sseC + "\n\n")) == "OK")
test("SSE: BOM i komentarz", (try? parseSSE("\u{FEFF}: keepalive\n\n" + sseA + "\n\n" + sseC + "\n\n")) == "Zażółć ")
test("SSE: brak terminalnego zdarzenia", (try? parseSSE(sseA + "\n\n")) == nil)
test("SSE: DONE nie zastępuje completed", (try? parseSSE(sseA + "\n\ndata: [DONE]\n\n")) == nil)
test("SSE: odrzuca błędny JSON", (try? parseSSE("data: {oops\n\n")) == nil)
test("SSE: odrzuca przerwane terminalne zdarzenie", (try? parseSSE(sseA + "\n\n" + sseC)) == nil)
test("SSE: błąd limitu po częściowej odpowiedzi", (try? parseSSE(sseA + "\n\ndata: {\"type\":\"response.failed\",\"response\":{\"error\":{\"code\":\"subscription_sharing_usage_limit_exceeded\"}}}\n\n")) == nil)
let diag = ChatGPTWire.responseDiagnostic(status:403,contentType:"application/json; charset=utf-8",requestID:"req_test",body:Data("{\"detail\":\"private contents\"}".utf8))
test("HTTP: diagnostyka statusu i ID bez treści", diag.contains("403") && diag.contains("req_test") && diag.contains("detail") && !diag.contains("private contents"))
test("HTTP: bezpieczne kody", ChatGPTWire.safeCode("private token value") == "nieznany")
test("HTTP: HTML zamiast SSE", ChatGPTWire.responseDiagnostic(status:200,contentType:"text/html",requestID:nil,body:Data()).contains("HTML"))

// 0.6.2: direct route can omit Content-Type; terminal SSE event remains mandatory.
test("HTTP: missing Content-Type accepted for SSE validation", ChatGPTWire.canReadSSE(status:200,contentType:nil))
test("HTTP: empty Content-Type accepted", ChatGPTWire.canReadSSE(status:200,contentType:"  "))
test("HTTP: SSE content type normalized", ChatGPTWire.canReadSSE(status:200,contentType:" Text/Event-Stream ; charset=utf-8"))
test("HTTP: explicit HTML rejected", !ChatGPTWire.canReadSSE(status:200,contentType:"text/html"))
test("HTTP: explicit JSON rejected", !ChatGPTWire.canReadSSE(status:200,contentType:"application/json"))
test("HTTP: non-success with missing type rejected", !ChatGPTWire.canReadSSE(status:429,contentType:nil))
test("HTTP: valid headerless SSE completes", ChatGPTWire.canReadSSE(status:200,contentType:nil) && (try? parseSSE(sseA + "\n\n" + sseC + "\n\n")) == "Zażółć ")
test("HTTP: headerless HTML never completes", ChatGPTWire.canReadSSE(status:200,contentType:nil) && (try? parseSSE("<html>error</html>")) == nil)
test("HTTP: diagnostic distinguishes missing type", ChatGPTWire.responseDiagnostic(status:200,contentType:nil,requestID:nil,body:Data()).contains("brak Content-Type"))
test("HTTP: diagnostic distinguishes generic type", ChatGPTWire.responseDiagnostic(status:200,contentType:"application/octet-stream",requestID:nil,body:Data()).contains("application/octet-stream"))

// 0.6.3: calendar, completed-task deletion, chat history and migration.
let december = WorkspaceLogic.monthCells(base, calendar: cal)
test("calendar: 31 days in December", december.compactMap { $0 }.count == 31)
test("calendar: Tuesday December 1 after Monday blank", december[0] == nil && cal.component(.day, from: december[1]!) == 1)
test("calendar: full weeks", december.count % 7 == 0)
let febLeap = cal.date(from: DateComponents(year: 2028, month: 2, day: 12))!
let febNormal = cal.date(from: DateComponents(year: 2027, month: 2, day: 12))!
test("calendar: leap year", WorkspaceLogic.monthCells(febLeap, calendar: cal).compactMap { $0 }.count == 29)
test("calendar: normal February", WorkspaceLogic.monthCells(febNormal, calendar: cal).compactMap { $0 }.count == 28)
let dstMonth = cal.date(from: DateComponents(year: 2026, month: 3, day: 12))!
let marchDays = WorkspaceLogic.monthCells(dstMonth, calendar: cal).compactMap { $0 }
test("calendar: DST preserves day numbers", marchDays.map { cal.component(.day, from: $0) } == Array(1...31))
let dayGroups = WorkspaceLogic.byDay([todayTask, lowTask, highTask, completedTask], calendar: cal)
test("calendar: no date excluded", dayGroups.values.flatMap { $0 }.count == 3 && !dayGroups.values.flatMap { $0 }.contains { $0.id == lowTask.id })
test("calendar: day-only and time grouped", WorkspaceLogic.byDay([todayTask, Todo(title:"test",due:base)], calendar: cal)[dayStart]?.count == 2)
let bulk = WorkspaceLogic.deleting([todayTask, completedTask], ids: [todayTask.id, completedTask.id], completedOnly: true)
test("delete: completed-only protects open task", bulk.kept.map(\.id) == [todayTask.id] && bulk.removed.map(\.id) == [completedTask.id])
let singleDelete = WorkspaceLogic.deleting([todayTask, completedTask], ids: [todayTask.id], completedOnly: false)
test("delete: selected task only", singleDelete.kept.map(\.id) == [completedTask.id])
let history = (0..<14).map { JaraChatMessage(role: $0 % 2 == 0 ? .user : .assistant, text: "message-\($0)-end") }
let chatPrompt = WorkspaceLogic.chatPrompt(context: "context", history: history, question: "unique-current-question")
test("chat: latest 12 only", !chatPrompt.contains("message-0-end") && !chatPrompt.contains("message-1-end") && chatPrompt.contains("message-2-end") && chatPrompt.contains("message-13-end"))
test("chat: role included and current question once", chatPrompt.contains("\"role\":\"assistant\"") && chatPrompt.components(separatedBy:"unique-current-question").count == 2)
var withChat = oldStored; withChat.chatHistory = history
let chatRoundTrip = try JSONDecoder().decode(Stored.self, from: JSONEncoder().encode(withChat))
test("chat: history round trip", chatRoundTrip.chatHistory == history && chatRoundTrip.tasks.map(\.id) == oldStored.tasks.map(\.id))
let noChat = try JSONDecoder().decode(Stored.self, from: JSONEncoder().encode(oldStored))
test("chat: old data with absent history loads", noChat.chatHistory == nil && noChat.tasks.map(\.id) == oldStored.tasks.map(\.id))

let note064 = PersonalNote(title: "Temat", text: "Treść", taskID: UUID(), meetingID: UUID(), pinned: true)
var stored064 = Stored()
stored064.personalNotes = [note064]
stored064.plannedMeetings = [PlannedMeeting(title: "Plan")]
let decoded064 = try! JSONDecoder().decode(Stored.self, from: JSONEncoder().encode(stored064))
precondition(decoded064.personalNotes?.first?.taskID == note064.taskID && decoded064.personalNotes?.first?.meetingID == note064.meetingID && decoded064.personalNotes?.first?.pinned == true)
precondition(decoded064.plannedMeetings?.first?.title == "Plan")
let legacy064 = try! JSONDecoder().decode(Stored.self, from: Data("{\"conversations\":[],\"tasks\":[]}".utf8))
precondition(legacy064.personalNotes == nil && legacy064.plannedMeetings == nil)
print("PASS: 0.6.4 note links, planned meeting and legacy migration")
let leadBase = Date(timeIntervalSince1970: 1800000000)
var leadTask = Todo(title: "Lead", due: leadBase.addingTimeInterval(10*86400), priority: .low, leadHours: 120)
test("lead: 5 days slack", leadTask.urgency(now: leadBase) == .normal)
test("lead: escalates", leadTask.urgency(now: leadBase.addingTimeInterval(4*86400)) == .urgent)
test("lead: critical before deadline", leadTask.urgencyRank(now: leadBase.addingTimeInterval(6*86400)) == 4)
test("lead: overdue", leadTask.urgencyRank(now: leadBase.addingTimeInterval(11*86400)) == 5)
leadTask.priority = .high
test("lead: manual priority floor", leadTask.urgency(now: leadBase) == .high)
leadTask.done = true
test("lead: completed not escalated", leadTask.urgencyRank(now: leadBase.addingTimeInterval(11*86400)) == 2)
let leadRound = try JSONDecoder().decode(Todo.self, from: JSONEncoder().encode(leadTask))
test("lead: persistence", leadRound.leadHours == 120)
test("lead: legacy migration", legacy.tasks[0].leadHours == nil)
let gapRound = try JSONDecoder().decode(Conversation.self, from: JSONEncoder().encode(Conversation(file: "test.m4a", recordingGaps: 2)))
test("recording: gap metadata persistence", gapRound.recordingGaps == 2)

var editorCalendar = Calendar(identifier: .gregorian)
editorCalendar.timeZone = TimeZone(identifier: "Europe/Warsaw")!
let editorDay = editorCalendar.date(from: DateComponents(year: 2026, month: 12, day: 18))!
let editorTime = editorCalendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 14, minute: 30, second: 42))!
let editorDue = TaskListLogic.combine(day: editorDay, time: editorTime, calendar: editorCalendar)
let editorParts = editorCalendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: editorDue)
test("calendar editor: selected day and time combined", editorParts.year == 2026 && editorParts.month == 12 && editorParts.day == 18 && editorParts.hour == 14 && editorParts.minute == 30 && editorParts.second == 0)
test("calendar editor: remaining days and hours", TaskListLogic.remainingLabel(until: leadBase.addingTimeInterval(3*86400+4*3600), now: leadBase) == "Pozostało: 3 d. 4 godz.")
test("calendar editor: remaining hours and minutes", TaskListLogic.remainingLabel(until: leadBase.addingTimeInterval(2*3600+15*60), now: leadBase) == "Pozostało: 2 godz. 15 min")
test("calendar editor: less than minute", TaskListLogic.remainingLabel(until: leadBase.addingTimeInterval(30), now: leadBase) == "Pozostało mniej niż 1 min")
test("calendar editor: overdue", TaskListLogic.remainingLabel(until: leadBase, now: leadBase) == "Termin minął")
