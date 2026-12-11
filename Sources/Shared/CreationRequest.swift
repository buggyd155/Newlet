import Foundation

struct CreationRequest: Equatable {
    static let scheme = "superright"

    let directory: String
    let template: TemplateReference

    static func validDirectoryPath(_ path: String) -> Bool {
        guard path.first == "/", !path.utf8.contains(0) else { return false }
        if path == "/" { return true }
        return path.dropFirst().split(separator: "/", omittingEmptySubsequences: false)
            .allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
    }

    var url: URL? {
        var components = URLComponents()
        components.scheme = Self.scheme
        components.host = "newfile"
        components.queryItems = [
            URLQueryItem(name: "path", value: directory),
            URLQueryItem(name: "template", value: template.rawValue),
        ]
        return components.url
    }

    init?(directory: String, template: TemplateReference) {
        guard Self.validDirectoryPath(directory) else { return nil }
        self.directory = directory
        self.template = template
    }

    init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == Self.scheme, components.host == "newfile", components.path.isEmpty,
              components.user == nil, components.password == nil, components.port == nil,
              components.fragment == nil,
              let items = components.queryItems, items.count == 2,
              let directory = items.first(where: { $0.name == "path" })?.value,
              let templateID = items.first(where: { $0.name == "template" })?.value,
              let template = TemplateReference(rawValue: templateID) else { return nil }
        self.init(directory: directory, template: template)
    }
}
