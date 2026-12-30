import SwiftUI
import UniformTypeIdentifiers

private struct LTSettingsDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw LTSettingsArchive.Failure.invalid }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct LTSettingsFiles: View {
    let text: LTLabels
    @ObservedObject private var vault = LTSettingsVault.shared
    @State private var document: LTSettingsDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var confirming = false
    @State private var pending: LTSettingsArchive.Values?
    @State private var message = ""

    private func exportFile() {
        do {
            document = LTSettingsDocument(try LTSettingsArchive.encode(vault.current()))
            exporting = true
        } catch {
            message = text("Не удалось подготовить копию.", "Could not prepare the backup.")
        }
    }

    private func load(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            let bytes = try file.read(upToCount: LTSettingsArchive.maxBytes + 1) ?? Data()
            pending = try LTSettingsArchive.decode(bytes)
            confirming = true
        } catch LTSettingsArchive.Failure.tooLarge {
            message = text("Размер файла превышает 512 КБ.", "File exceeds 512 KB.")
        } catch {
            message = text("Не удалось прочитать копию LarpTok. Настройки не изменены.",
                           "Cannot read this LarpTok backup. Settings were not changed.")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(text("Автосохранение в Связке ключей на этом устройстве.",
                      "Automatically saved to Keychain on this device."))
                .font(.subheadline)
            if !vault.status.isEmpty { Text(vault.status).font(.footnote).foregroundColor(.secondary) }
            Button(text("Сохранить сейчас", "Save now")) { vault.save(force: true) }
            Divider()
            Button(text("Экспорт в JSON", "Export JSON"), action: exportFile)
            Button(text("Импорт из файла", "Import file")) { importing = true }
            Text(text("Файл содержит фильтры и списки авторов. Лицензия, блокировки, аккаунты и автоотправка в копию не входят.",
                      "Files include filters and author lists. License, locks, accounts and automatic sending are excluded."))
                .font(.footnote).foregroundColor(.secondary)
            Divider()
            Button(text("Сбросить настройки", "Reset settings"), role: .destructive) {
                pending = nil
                confirming = true
            }
            if !message.isEmpty { Text(message).font(.footnote) }
        }
        .buttonStyle(.borderless)
        .padding(.vertical, 6)
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "LarpTok") { result in
            document = nil
            if case .failure = result { message = text("Ошибка записи файла.", "File could not be saved.") }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json], onCompletion: load)
        .confirmationDialog(pending == nil ? text("Вернуть стандартные настройки?", "Restore defaults?") :
            text("Заменить настройки из файла?", "Replace settings from file?"), isPresented: $confirming,
            titleVisibility: .visible) {
                Button(pending == nil ? text("Сбросить", "Reset") : text("Импортировать", "Import"), role: .destructive) {
                    vault.apply(pending ?? [:])
                    pending = nil
                    message = text("Настройки изменены. Для полного применения перезапустите TikTok.",
                                   "Settings changed. Restart TikTok to apply all changes.")
                }
                Button(text("Отмена", "Cancel"), role: .cancel) { pending = nil }
            } message: {
                Text(text("Текущие настройки и их копия в Связке ключей будут заменены. Лицензия и блокировки сохранятся.",
                          "Current preferences and their Keychain backup will be replaced. License and locks stay unchanged."))
            }
    }
}
