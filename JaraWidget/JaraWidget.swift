import SwiftUI
import WidgetKit

struct JaraEntry: TimelineEntry { let date: Date }
struct JaraProvider: TimelineProvider {
    func placeholder(in context: Context) -> JaraEntry { JaraEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (JaraEntry) -> Void) { completion(JaraEntry(date: Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<JaraEntry>) -> Void) { completion(Timeline(entries: [JaraEntry(date: Date())], policy: .never)) }
}
struct JaraWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("JARA", systemImage: "waveform").font(.headline).foregroundStyle(.mint)
            if family == .systemMedium {
                HStack {
                    link("Dzisiaj", "sun.max", "today")
                    link("Notatka", "note.text", "note")
                    link("Głos", "mic", "voice")
                    link("Zadania", "checklist", "tasks")
                }
            } else {
                Text("Twój dzień").font(.title3.bold())
                Text("Otwórz pulpit").font(.caption).foregroundStyle(.secondary)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(URL(string: "jara-personal://today"))
            .containerBackground(.fill.tertiary, for: .widget)
    }
    private func link(_ title: String, _ symbol: String, _ route: String) -> some View {
        Link(destination: URL(string: "jara-personal://\(route)")!) {
            VStack(spacing: 5) { Image(systemName: symbol).font(.title2); Text(title).font(.caption2) }.frame(maxWidth: .infinity)
        }.foregroundStyle(.primary)
    }
}
@main struct JaraQuickWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "JaraQuickWidget", provider: JaraProvider()) { _ in JaraWidgetView() }
            .configurationDisplayName("JARA – szybki dostęp")
            .description("Otwórz pulpit, zadania lub notatkę. Nie wyświetla prywatnych danych.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
