import Darwin
import Foundation

struct CustomTemplate: Codable, Equatable {
    var menu: TemplateMenuEntry
    var baseName: String
    let fileExtension: String
    var payload: UUID?

    var filename: String { TemplateNames.filename(base: baseName, extension: fileExtension) }

    var storageName: String? { payload?.uuidString }

    mutating func revise(title: String? = nil, enabled: Bool? = nil) {
        menu = TemplateMenuEntry(
            id: menu.id, revision: UUID(), title: title ?? menu.title, enabled: enabled ?? menu.enabled
        )
    }
}

enum TemplateLibraryError: LocalizedError {
    case unsafeLibrary
    case unreadableCatalog
    case invalidTitle
    case staleSelection
    case extensionMismatch
    case unsupportedTextFormat
    case emptyStructuredFile
    case cleanupFailed

    var errorDescription: String? {
        switch self {
        case .unsafeLibrary: return "模板库目录或配置文件的权限不安全。请检查 Newlet 的应用数据目录。"
        case .unreadableCatalog: return "无法读取模板清单。为保留现有模板，Newlet 已停止修改模板库。"
        case .invalidTitle: return "请输入 1–80 个字符的菜单名称。"
        case .staleSelection: return "这个模板已修改、停用或删除。请重新打开菜单再试。"
        case .extensionMismatch: return "替换文件的扩展名必须与现有模板一致。其他格式请单独导入。"
        case .unsupportedTextFormat: return "仅支持 TXT、Markdown、CSV、TSV 和 LOG 空白文本。其他格式请导入真实文件作为模板。"
        case .emptyStructuredFile: return "该格式需要有效内容。请选择保存正常的文件作为模板。"
        case .cleanupFailed: return "模板列表已更新，但无法移除旧的模板副本。可打开模板目录查看。"
        }
    }
}

final class TemplateLibrary {
    private static let catalogName = ".catalog.json"
    private static let catalogLimit = 4 * 1024 * 1024
    private static let structuredExtensions: Set<String> = ["doc", "docx", "xls", "xlsx", "ppt", "pptx", "dwg", "dxf", "pdf", "json", "rtf"]

    private let appSupport: URL
    private let publishMenu: ([TemplateMenuEntry]) -> Void
    let workQueue = DispatchQueue(label: "local.superright.files", qos: .userInitiated)

    var directoryURL: URL {
        appSupport.appendingPathComponent("SuperRight", isDirectory: true).appendingPathComponent("Templates", isDirectory: true)
    }

    init(applicationSupport: URL, publishMenu: @escaping ([TemplateMenuEntry]) -> Void = { _ in }) {
        appSupport = applicationSupport
        self.publishMenu = publishMenu
    }

    func records() throws -> [CustomTemplate] {
        try withLockedDirectory { directory in
            let records = try readCatalog(in: directory)
            publishMenu(records.map(\.menu))
            return records
        }
    }

    func addFile(_ source: URL) throws -> CustomTemplate {
        guard source.isFileURL else { throw TemplateCopyError.invalidTemplate }
        let suffix = source.pathExtension
        let base = source.deletingPathExtension().lastPathComponent
        let cleanedTitle = source.lastPathComponent.filter {
            $0.unicodeScalars.allSatisfy { $0.value >= 32 && $0.value != 127 }
        }
        let title = String(cleanedTitle.prefix(80))
        let template = try newRecord(title: title, baseName: base, suffix: suffix, payload: UUID())
        try withLockedDirectory { directory in
            var records = try readCatalog(in: directory)
            try storeFile(source, in: directory, for: template)
            do {
                records.append(template)
                try writeCatalog(records, in: directory)
            } catch {
                try? removePayload(of: template, in: directory)
                throw error
            }
        }
        return template
    }

    func addBlankText(title: String, baseName: String, suffix: String) throws -> CustomTemplate {
        let suffix = suffix.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard TemplateNames.blankTextExtensions.contains(suffix) else { throw TemplateLibraryError.unsupportedTextFormat }
        let template = try newRecord(title: title, baseName: baseName, suffix: suffix, payload: nil)
        try withLockedDirectory { directory in
            var records = try readCatalog(in: directory)
            records.append(template)
            try writeCatalog(records, in: directory)
        }
        return template
    }

    func rename(_ reference: TemplateReference, title: String, baseName: String) throws {
        try change(reference) { records, index in
            let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let baseName = baseName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard TemplateMenuEntry.validTitle(title) else { throw TemplateLibraryError.invalidTitle }
            guard TemplateNames.validName(base: baseName, extension: records[index].fileExtension) else { throw TemplateCopyError.invalidName }
            records[index].baseName = baseName
            records[index].revise(title: title)
        }
    }

    func setEnabled(_ reference: TemplateReference, _ enabled: Bool) throws {
        try change(reference) { records, index in
            records[index].revise(enabled: enabled)
        }
    }

    func move(_ reference: TemplateReference, by offset: Int) throws {
        try change(reference) { records, index in
            let destination = index + offset
            guard records.indices.contains(destination) else { return }
            let template = records.remove(at: index)
            records.insert(template, at: destination)
        }
    }

    func replace(_ reference: TemplateReference, with source: URL) throws {
        guard source.isFileURL else { throw TemplateCopyError.invalidTemplate }
        try withLockedDirectory { directory in
            var records = try readCatalog(in: directory)
            let index = try position(of: reference, in: records)
            let previous = records[index]
            guard previous.fileExtension.caseInsensitiveCompare(source.pathExtension) == .orderedSame else {
                throw TemplateLibraryError.extensionMismatch
            }
            records[index].payload = UUID()
            records[index].revise()
            try storeFile(source, in: directory, for: records[index])
            do {
                try writeCatalog(records, in: directory)
            } catch {
                try? removePayload(of: records[index], in: directory)
                throw error
            }
            try removePayload(of: previous, in: directory)
        }
    }

    func remove(_ reference: TemplateReference) throws {
        try withLockedDirectory { directory in
            var records = try readCatalog(in: directory)
            let index = try position(of: reference, in: records)
            let removed = records.remove(at: index)
            try writeCatalog(records, in: directory)
            try removePayload(of: removed, in: directory)
        }
    }

    func createFile(for request: CreationRequest) throws -> URL {
        switch request.template {
        case .builtin(let template):
            guard let source = template.resourceURL() else { throw TemplateCopyError.invalidTemplate }
            return try TemplateCopy.create(
                from: source, in: request.directory, baseName: template.baseName, extension: template.fileExtension
            )
        case .custom:
            return try withLockedDirectory { directory in
                let records = try readCatalog(in: directory)
                publishMenu(records.map(\.menu))
                let template = records[try position(of: request.template, in: records)]
                guard template.menu.enabled else { throw TemplateLibraryError.staleSelection }
                if let name = template.storageName {
                    let source = try TemplateCopy.openRegularFile(at: directory, name: name)
                    defer { close(source) }
                    return try TemplateCopy.create(
                        from: source, in: request.directory, baseName: template.baseName, extension: template.fileExtension
                    )
                }
                guard let blank = BuiltinTemplate.text.resourceURL() else { throw TemplateCopyError.invalidTemplate }
                return try TemplateCopy.create(
                    from: blank, in: request.directory, baseName: template.baseName, extension: template.fileExtension
                )
            }
        }
    }

    private func newRecord(title: String, baseName: String, suffix: String, payload: UUID?) throws -> CustomTemplate {
        guard TemplateMenuEntry.validTitle(title) else { throw TemplateLibraryError.invalidTitle }
        guard TemplateNames.validName(base: baseName, extension: suffix) else { throw TemplateCopyError.invalidName }
        return CustomTemplate(
            menu: TemplateMenuEntry(id: UUID(), revision: UUID(), title: title, enabled: true),
            baseName: baseName, fileExtension: suffix, payload: payload
        )
    }

    private func position(of reference: TemplateReference, in records: [CustomTemplate]) throws -> Int {
        guard let index = records.firstIndex(where: { $0.menu.reference == reference }) else {
            throw TemplateLibraryError.staleSelection
        }
        return index
    }

    private func change(_ reference: TemplateReference, apply: (inout [CustomTemplate], Int) throws -> Void) throws {
        try withLockedDirectory { directory in
            var records = try readCatalog(in: directory)
            let index = try position(of: reference, in: records)
            try apply(&records, index)
            try writeCatalog(records, in: directory)
        }
    }

    private func withLockedDirectory<Result>(_ operation: (Int32) throws -> Result) throws -> Result {
        let support = try TemplateCopy.openDirectory(appSupport.path)
        defer { close(support) }
        let app = try openPrivateDirectory("SuperRight", in: support)
        defer { close(app) }
        let directory = try openPrivateDirectory("Templates", in: app)
        defer { close(directory) }

        let lock = openat(directory, ".catalog.lock", O_RDWR | O_CREAT | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC, 0o600)
        guard lock >= 0 else { throw TemplateCopyError.system(errno) }
        defer { close(lock) }
        try validatePrivateFile(lock)
        guard flock(lock, LOCK_EX) == 0 else { throw TemplateCopyError.system(errno) }
        return try operation(directory)
    }

    private func openPrivateDirectory(_ name: String, in parent: Int32) throws -> Int32 {
        if mkdirat(parent, name, 0o700) != 0 && errno != EEXIST {
            throw TemplateCopyError.system(errno)
        }
        let directory = openat(parent, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard directory >= 0 else { throw TemplateCopyError.system(errno) }
        var info = stat()
        guard fstat(directory, &info) == 0, info.st_uid == geteuid(), info.st_mode & 0o077 == 0 else {
            close(directory)
            throw TemplateLibraryError.unsafeLibrary
        }
        return directory
    }

    private func validatePrivateFile(_ descriptor: Int32) throws {
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_uid == geteuid(), info.st_mode & 0o077 == 0, info.st_nlink == 1 else {
            throw TemplateLibraryError.unsafeLibrary
        }
    }

    private func readCatalog(in directory: Int32) throws -> [CustomTemplate] {
        let descriptor: Int32
        do {
            descriptor = try TemplateCopy.openRegularFile(at: directory, name: Self.catalogName)
        } catch TemplateCopyError.system(ENOENT) {
            return []
        }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        try validatePrivateFile(descriptor)
        guard let data = try file.read(upToCount: Self.catalogLimit + 1), data.count <= Self.catalogLimit,
              let records = try? JSONDecoder().decode([CustomTemplate].self, from: data),
              Set(records.map { $0.menu.id }).count == records.count,
              Set(records.compactMap(\.payload)).count == records.compactMap(\.payload).count,
              records.allSatisfy({
                  TemplateMenuEntry.validTitle($0.menu.title) &&
                  TemplateNames.validName(base: $0.baseName, extension: $0.fileExtension) &&
                  ($0.payload != nil || TemplateNames.blankTextExtensions.contains($0.fileExtension))
              }) else { throw TemplateLibraryError.unreadableCatalog }
        return records
    }

    private func writeCatalog(_ records: [CustomTemplate], in directory: Int32) throws {
        let data = try JSONEncoder().encode(records)
        guard data.count <= Self.catalogLimit else { throw TemplateLibraryError.unreadableCatalog }
        let temporary = ".catalog-\(UUID().uuidString)"
        let descriptor = openat(directory, temporary, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw TemplateCopyError.system(errno) }
        defer { unlinkat(directory, temporary, 0) }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        try file.write(contentsOf: data)
        try file.synchronize()
        try file.close()
        guard renameat(directory, temporary, directory, Self.catalogName) == 0 else { throw TemplateCopyError.system(errno) }
        publishMenu(records.map(\.menu))
    }

    private func storeFile(_ source: URL, in directory: Int32, for template: CustomTemplate) throws {
        guard let name = template.storageName else { throw TemplateCopyError.invalidTemplate }
        let input = try TemplateCopy.openSourceFile(source)
        defer { close(input) }
        var info = stat()
        guard fstat(input, &info) == 0 else { throw TemplateCopyError.system(errno) }
        if info.st_size == 0, Self.structuredExtensions.contains(template.fileExtension.lowercased()) {
            throw TemplateLibraryError.emptyStructuredFile
        }
        let output = openat(directory, name, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard output >= 0 else { throw TemplateCopyError.system(errno) }
        defer { close(output) }
        do {
            try TemplateCopy.copyData(from: input, to: output)
        } catch {
            unlinkat(directory, name, 0)
            throw error
        }
    }

    private func removePayload(of template: CustomTemplate, in directory: Int32) throws {
        guard let name = template.storageName else { return }
        if unlinkat(directory, name, 0) != 0 && errno != ENOENT { throw TemplateLibraryError.cleanupFailed }
    }
}
