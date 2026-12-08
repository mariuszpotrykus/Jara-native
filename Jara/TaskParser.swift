import Foundation

struct TaskDraft: Identifiable, Equatable {
    var id = UUID()
    var title: String
    var due: Date?
    var dateOnly = false
    var note = ""
    var selected = true
    var priority: TaskPriority = .normal
}

enum VoiceIntent: Equatable { case tasks, today, conversations, add }

enum TaskParser {
    static func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",.;:!?–-"))) }
    static func fold(_ s: String) -> String { s.lowercased().folding(options: [.diacriticInsensitive], locale: Locale(identifier: "pl_PL")).replacingOccurrences(of: "ł", with: "l") }
    static func regex(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    static func match(_ p: String, _ s: String) -> (Range<String.Index>, [String])? {
        guard let m = regex(p).firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let r = Range(m.range, in: s) else { return nil }
        return (r, (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" })
    }
    static func replace(_ p: String, _ s: String, _ v: String = " ") -> String { regex(p).stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: v) }
    static func intent(_ text: String) -> VoiceIntent {
        let t = fold(clean(text))
        if match(#"^(?:jara[, ]+)?(?:pokaz|otworz) (?:mi )?(?:rozmowy|nagrania|historie rozmow)$"#, t) != nil { return .conversations }
        if match(#"^(?:jara[, ]+)?(?:(?:pokaz|otworz) (?:mi )?(?:zadania na dzis(?:iaj)?|dzisiejsze zadania)|co mam (?:dzis(?:iaj)?|na dzis(?:iaj)?) do zrobienia|co mam do zrobienia dzis(?:iaj)?)$"#, t) != nil { return .today }
        if match(#"^(?:jara[, ]+)?(?:(?:pokaz|otworz) (?:mi )?(?:liste zadan|zadania|otwarte zadania)|co mam(?: jeszcze)? do zrobienia)$"#, t) != nil { return .tasks }
        return .add
    }
    static let marker = #"\b(?:muszę|mam\s+(?:do\s+zrobienia|za\s+zadanie)|mam\s+(?=(?:jutro|dzisiaj|dziś|pojutrze|za\s+|o\s+|w\s+|na\s+|[\p{L}]+(?:ć|c)\b))|trzeba|należy|powinienem|powinnam|przypomnij\s+mi|dodaj\s+(?:mi\s+)?zadanie|zapisz\s+zadanie|zapisz\s+że|nie\s+zapomnij)\b"#
    static func drafts(_ text: String, voice: Bool, base: Date, calendar: Calendar = .current) -> [TaskDraft] {
        let separated = replace(#"(?<=[.!?;])\s+|[\r\n]+"#, text, "\n")
        let chunks = separated.components(separatedBy: "\n").flatMap { line -> [String] in
            let ms = regex(marker).matches(in: line, range: NSRange(line.startIndex..., in: line))
            guard !ms.isEmpty else { return voice && match(#"^(?:jara[, ]+)?(?:czy|kiedy|dlaczego|jak|ile|gdzie|kto|co|pokaż|otwórz|usuń|zakończ|odznacz|oznacz|anuluj|nie)\b"#, clean(line)) == nil ? [line] : [] }
            var parts: [String] = []
            for i in ms.indices {
                guard let start = Range(ms[i].range, in: line)?.lowerBound else { continue }
                let end = i+1 < ms.count ? (Range(ms[i+1].range, in: line)?.lowerBound ?? line.endIndex) : line.endIndex
                // Keep a leading date, but do not assume preceding conversation is a task.
                let before = clean(String(line[..<start]))
                if match(#"\bnie$"#, before) != nil { continue }
                let prefix = i == 0 ? before : ""
                let keep = match(#"^(?:jara[, ]+)?(?:jutro|pojutrze|dziś|dzisiaj)(?:\s+o\s+.+)?$"#, prefix) != nil
                parts.append((keep ? prefix + " " : "") + String(line[start..<end]))
            }
            return parts
        }
        return chunks.compactMap { parse($0, base: base, calendar: calendar) }
    }
    static let nums: [String:Int] = ["zero":0,"jeden":1,"jednej":1,"pierwszej":1,"jedną":1,"dwa":2,"dwie":2,"drugiej":2,"dwóch":2,"trzy":3,"trzeciej":3,"cztery":4,"czwartej":4,"pięć":5,"piątej":5,"sześć":6,"szóstej":6,"siedem":7,"siódmej":7,"osiem":8,"ósmej":8,"dziewięć":9,"dziewiątej":9,"dziesięć":10,"dziesiątej":10,"jedenaście":11,"jedenastej":11,"dwanaście":12,"dwunastej":12,"trzynaście":13,"trzynastej":13,"czternaście":14,"czternastej":14,"piętnaście":15,"piętnastej":15,"szesnaście":16,"szesnastej":16,"siedemnaście":17,"siedemnastej":17,"osiemnaście":18,"osiemnastej":18,"dziewiętnaście":19,"dziewiętnastej":19,"dwadzieścia":20,"dwudziestej":20,"trzydzieści":30,"czterdzieści":40,"pięćdziesiąt":50]
    static func number(_ s: String) -> Int? { if let n = Int(s) { return n }; let w = s.lowercased().split(separator: " ").map(String.init); guard !w.isEmpty, w.allSatisfy({nums[$0] != nil}) else { return nil }; return w.reduce(0) {$0 + (nums[$1] ?? 0)} }
    static func parse(_ raw: String, base: Date, calendar cal: Calendar) -> TaskDraft? {
        var t = clean(raw), due: Date?, day: Date?, only = false, notes: [String] = []
        t = replace(#"^jara\b[, ]*"#, t)
        t = replace(marker, t)
        let n = #"(?:\d{1,3}|(?:dwadzieścia|dwudziestej|trzydzieści|czterdzieści|pięćdziesiąt)(?:\s+(?:jeden|dwa|trzy|cztery|pięć|sześć|siedem|osiem|dziewięć|pierwszej|drugiej|trzeciej))?|[\p{L}]+)"#
        if let m = match(#"\bza\s+(?:("# + n + #")\s+)?(minut\p{L}*|godzin\p{L}*|dni|dzień)\b"#, t), let v = m.1[1].isEmpty ? 1 : number(m.1[1]), v > 0 {
            let u = m.1[2].lowercased(); due = cal.date(byAdding: u.hasPrefix("minut") ? .minute : u.hasPrefix("godzin") ? .hour : .day, value: v, to: base); t.removeSubrange(m.0)
        }
        if due == nil {
            if let m = match(#"\b(pojutrze|jutro|dzisiaj|dziś)\b"#, t) {
                day = cal.date(byAdding: .day, value: m.1[1].lowercased() == "pojutrze" ? 2 : m.1[1].lowercased() == "jutro" ? 1 : 0, to: cal.startOfDay(for: base)); t.removeSubrange(m.0)
            } else if let m = match(#"\b(?:w|we|na)\s+(poniedziałek|wtorek|środę|czwartek|piątek|sobotę|niedzielę)\b"#, t) {
                let names = ["niedzielę","poniedziałek","wtorek","środę","czwartek","piątek","sobotę"]
                if let i = names.firstIndex(of: m.1[1].lowercased()) { let delta = (i+1-cal.component(.weekday, from: base)+7)%7; day = cal.date(byAdding: .day, value: delta == 0 ? 7 : delta, to: cal.startOfDay(for: base)); t.removeSubrange(m.0); if delta == 0 { notes.append("Przyjęto następny tydzień — sprawdź datę.") } }
            }
            if let m = match(#"\b(?:o\s+(?:godzinie\s+)?|godz\.?\s*)("# + n + #")(?:[:.]([0-9]{2})|\s+("# + n + #"))?\b"#, t), let h = number(m.1[1]), (0...23).contains(h) {
                let candidate = !m.1[2].isEmpty ? Int(m.1[2]) : number(m.1[3]); let minute = candidate ?? 0
                if (0...59).contains(minute), let d = cal.date(bySettingHour: h, minute: minute, second: 0, of: day ?? base) {
                    if day == nil && d <= base { notes.append("Godzina już minęła. Ustaw właściwą datę.") } else { due = d }
                    if !m.1[3].isEmpty && candidate == nil, let sub = match(#"\b(?:o\s+(?:godzinie\s+)?|godz\.?\s*)"# + n + #"\b"#, t) { t.removeSubrange(sub.0) } else { t.removeSubrange(m.0) }
                }
            }
            if due == nil, let day { due = cal.startOfDay(for: day); only = true }
        }
        t = replace(#"\b(?:żebym|abym|żeby|aby)\b"#, t)
        t = replace(#"^\s*(?:że|do zrobienia|zadanie|mi)\b"#, t)
        t = replace(#"\s+(?:i|oraz|a)\s*$"#, t)
        t = clean(replace(#"\s+"#, t))
        guard t.count >= 3 else { return nil }
        if due == nil { notes.append("Brak pewnego terminu — możesz go ustawić.") }
        if only { notes.append("Rozpoznano dzień bez godziny; bez powiadomienia do czasu ustawienia godziny.") }
        return TaskDraft(title: t.prefix(1).uppercased() + String(t.dropFirst()), due: due, dateOnly: only, note: notes.joined(separator: " "))
    }
}
