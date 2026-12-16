import Portability
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Export and import of the `.svotao` backup (T074, contracts/export-format.md).
struct DataPortabilityView: View {
    @Environment(\.modelContext) private var context

    @State private var exportURL: URL?
    @State private var showingImporter = false
    @State private var pendingImport: PendingImport?
    @State private var pendingSummary: ImportSummary?
    @State private var summary: ImportSummary?
    @State private var errorText: String?
    /// A backup opened from Files or AirDrop ("Apri con Svotao"); its preview opens on appear.
    var openedURL: URL? = nil

    private static let habitsNeedRebuild = Notification.Name("SvotaoHabitsNeedRebuild")
    private static let importTypes: [UTType] = [
        UTType(exportedAs: "com.svotao.backup", conformingTo: .json), .json,
    ]

    var body: some View {
        Form {
            Section {
                Button("Prepara backup") { prepareExport() }
                if let exportURL {
                    ShareLink(item: exportURL) {
                        Label("Condividi o salva in File", systemImage: "square.and.arrow.up")
                    }
                }
            } header: {
                Text("Esporta")
            } footer: {
                Text("Il file contiene diario, alimenti, ricette, obiettivi, acqua e pesi inseriti in Svotao. Le letture da Salute non sono incluse.")
            }

            Section {
                Button("Importa da file…") { showingImporter = true }
            } header: {
                Text("Importa")
            } footer: {
                Text("Vedrai un'anteprima prima di confermare. Nessun dato esistente viene sovrascritto.")
            }
        }
        .navigationTitle("Backup e dati")
        .task(id: openedURL) { if let openedURL { loadPreview(from: openedURL) } }
        .fileImporter(
            isPresented: $showingImporter, allowedContentTypes: Self.importTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { loadPreview(from: url) }
            case .failure(let error): errorText = error.localizedDescription
            }
        }
        .sheet(item: $pendingImport, onDismiss: {
            summary = pendingSummary
            pendingSummary = nil
        }) { pending in
            ImportPreviewSheet(pending: pending) { commit(pending) }
        }
        .sheet(item: $summary) { summary in
            ImportSummarySheet(summary: summary)
        }
        .alert("Operazione non riuscita", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    // MARK: Export

    private func prepareExport() {
        do {
            let backup = try BackupMapper.makeBackup(context: context, appVersion: Self.appVersion)
            let data = try SvotaoBackupCodec.encode(backup)
            let url = FileManager.default.temporaryDirectory
                .appending(path: "Svotao-\(BackupMapper.dayString(.now)).svotao")
            try data.write(to: url, options: .atomic)
            exportURL = url
        } catch {
            errorText = describe(error)
        }
    }

    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    // MARK: Import

    /// Reads the picked file under its security scope, copies it, and plans the merge. Writes nothing.
    private func loadPreview(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let copy = FileManager.default.temporaryDirectory
            .appending(path: "import-\(UUID().uuidString).svotao")
        defer { try? FileManager.default.removeItem(at: copy) }
        do {
            try FileManager.default.copyItem(at: url, to: copy)
            let snapshot = try BackupMapper.snapshot(context: context)
            let preview = try SvotaoBackupImporter(store: snapshot).preview(copy)
            pendingImport = PendingImport(preview: ImportPreview(
                fileName: url.lastPathComponent, plan: preview.plan))
        } catch {
            errorText = describe(error)
        }
    }

    /// Commits the plan in one transaction, then asks the Habits engine to rebuild its patterns.
    private func commit(_ pending: PendingImport) {
        do {
            let record = try BackupMapper.apply(
                pending.preview.plan, fileName: pending.preview.fileName,
                container: context.container)
            pendingSummary = ImportSummary(
                fileName: record.fileName, counts: record.counts, skipped: record.skippedSummary)
            NotificationCenter.default.post(name: Self.habitsNeedRebuild, object: nil)
        } catch {
            errorText = describe(error)
        }
        pendingImport = nil
    }

    private func describe(_ error: Error) -> String {
        if let error = error as? BackupError {
            switch error {
            case .notAnSvotaoBackup:
                return String(localized: "Il file non è un backup di Svotao.")
            case .unsupportedSchemaVersion:
                return String(localized: "Il backup è stato creato con una versione più recente di Svotao. Aggiorna l'app per importarlo.")
            case .corrupted:
                return String(localized: "Il file è danneggiato o incompleto. Nessun dato è stato modificato.")
            }
        }
        return error.localizedDescription
    }
}

// MARK: - Helper types

private struct PendingImport: Identifiable {
    let id = UUID()
    let preview: ImportPreview
}

private struct ImportSummary: Identifiable {
    let id = UUID()
    let fileName: String
    let counts: [String: Int]
    let skipped: [String]
}

// MARK: - Preview

private struct ImportPreviewSheet: View {
    let pending: PendingImport
    let onCommit: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let plan = pending.preview.plan
        NavigationStack {
            List {
                Section {
                    LabeledContent("File", value: pending.preview.fileName)
                }
                Section {
                    ForEach(BackupEntity.allCases, id: \.self) { entity in
                        LabeledContent(
                            BackupMapper.label(for: entity),
                            value: plan.counts[entity.rawValue] ?? 0,
                            format: .number)
                    }
                } header: {
                    Text("Da importare")
                } footer: {
                    Text("Totale: \(plan.insertCount) elementi.")
                }
                if !plan.skipped.isEmpty {
                    Section {
                        ForEach(plan.skipped.indices, id: \.self) { index in
                            Text(BackupMapper.describe(plan.skipped[index]))
                                .font(.footnote)
                        }
                    } header: {
                        Text("Saltati (\(plan.skipped.count))")
                    }
                }
            }
            .navigationTitle("Anteprima")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Importa", action: onCommit)
                        .disabled(plan.insertCount == 0)
                }
            }
        }
    }
}

// MARK: - Summary

private struct ImportSummarySheet: View {
    let summary: ImportSummary

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(BackupEntity.allCases, id: \.self) { entity in
                        LabeledContent(
                            BackupMapper.label(for: entity),
                            value: summary.counts[entity.rawValue] ?? 0,
                            format: .number)
                    }
                } header: {
                    Text("Importati da \(summary.fileName)")
                }
                if !summary.skipped.isEmpty {
                    Section {
                        ForEach(summary.skipped.indices, id: \.self) { index in
                            Text(summary.skipped[index]).font(.footnote)
                        }
                    } header: {
                        Text("Saltati (\(summary.skipped.count))")
                    }
                }
            }
            .navigationTitle("Importazione completata")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") { dismiss() }
                }
            }
        }
    }
}
