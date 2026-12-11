import Foundation

enum BuiltinTemplate: String, CaseIterable {
    case word, excel, powerPoint, text, markdown

    var menuTitle: String {
        switch self {
        case .word: return "Word 文档（.docx）"
        case .excel: return "Excel 工作簿（.xlsx）"
        case .powerPoint: return "PowerPoint 演示文稿（.pptx）"
        case .text: return "纯文本（.txt）"
        case .markdown: return "Markdown（.md）"
        }
    }

    var baseName: String {
        switch self {
        case .word: return "新建 Word 文档"
        case .excel: return "新建 Excel 工作簿"
        case .powerPoint: return "新建 PowerPoint 演示文稿"
        case .text: return "新建纯文本"
        case .markdown: return "新建 Markdown"
        }
    }

    var fileExtension: String {
        switch self {
        case .word: return "docx"
        case .excel: return "xlsx"
        case .powerPoint: return "pptx"
        case .text: return "txt"
        case .markdown: return "md"
        }
    }

    func resourceURL(in bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: rawValue, withExtension: fileExtension, subdirectory: "Templates")
    }
}

enum TemplateReference: Equatable {
    case builtin(BuiltinTemplate)
    case custom(id: UUID, revision: UUID)

    init?(rawValue: String) {
        if let builtin = BuiltinTemplate(rawValue: rawValue) {
            self = .builtin(builtin)
            return
        }
        let parts = rawValue.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == "custom",
              let id = UUID(uuidString: String(parts[1])), let revision = UUID(uuidString: String(parts[2])) else { return nil }
        self = .custom(id: id, revision: revision)
        guard self.rawValue == rawValue else { return nil }
    }

    var rawValue: String {
        switch self {
        case .builtin(let template): return template.rawValue
        case .custom(let id, let revision): return "custom:\(id.uuidString):\(revision.uuidString)"
        }
    }
}

struct TemplateMenuEntry: Codable, Equatable {
    let id: UUID
    let revision: UUID
    let title: String
    let enabled: Bool

    var reference: TemplateReference { .custom(id: id, revision: revision) }

    static func validTitle(_ value: String) -> Bool {
        !value.isEmpty && value.count <= 80 && !value.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 })
    }
}

enum TemplateNames {
    static let blankTextExtensions = ["txt", "md", "markdown", "csv", "tsv", "log"]
    private static let byteLimit = 255

    static func validName(base: String, extension suffix: String) -> Bool {
        validComponent(base) && (suffix.isEmpty || validComponent(suffix) && !suffix.contains("."))
            && filename(base: base, extension: suffix).utf8.count <= byteLimit
    }

    static func filename(base: String, extension suffix: String, number: Int = 1) -> String {
        let ending = suffix.isEmpty ? "" : ".\(suffix)"
        guard number > 1 else { return base + ending }
        let counter = " \(number)"
        let available = byteLimit - counter.utf8.count - ending.utf8.count
        return shorten(base, to: available) + counter + ending
    }

    private static func validComponent(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && value != "." && value != ".."
            && !value.contains("/") && !value.contains(":")
            && !value.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 })
    }

    private static func shorten(_ value: String, to limit: Int) -> String {
        var result = ""
        var remaining = limit
        for character in value {
            let size = String(character).utf8.count
            if size > remaining { break }
            result.append(character)
            remaining -= size
        }
        return result
    }
}
