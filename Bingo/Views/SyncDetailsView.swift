import SwiftUI

struct SyncDetailsView: View {
    @ObservedObject private var log = SyncLog.shared

    var body: some View {
        List {
            Section {
                LabeledContent("iCloud account", value: log.accountStatus)
                LabeledContent("Database", value: Persistence.cloudKitEnvironment)
                LabeledContent("Version", value: version)
            }
            Section {
                if log.entries.isEmpty {
                    Text("No sync activity yet. Make a change and wait a moment.")
                        .foregroundStyle(.secondary)
                }
                ForEach(log.entries) { e in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Image(systemName: e.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .foregroundStyle(e.ok ? Theme.green : Theme.red)
                            Text(e.title).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(e.date.formatted(date: .omitted, time: .standard))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if !e.ok || e.detail != "OK" {
                            Text(e.detail)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                }
            } header: {
                Text("Recent activity")
            } footer: {
                Text("Shows only what happened, never your goals or photos. Long-press an error to copy it.")
            }
        }
        .navigationTitle("Sync details")
    }

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }
}
