import Foundation

let settingsDomain = "local.superright"
let settings = Bundle.main.bundleIdentifier == settingsDomain
    ? UserDefaults.standard : UserDefaults(suiteName: settingsDomain)!

enum TemplateMenuPreferences {
    private static let key = "CustomTemplateMenu.v1"

    static var entries: [TemplateMenuEntry] {
        guard let values = settings.array(forKey: key) as? [[String: Any]] else { return [] }
        let entries = values.compactMap { value -> TemplateMenuEntry? in
            guard let id = (value["id"] as? String).flatMap(UUID.init(uuidString:)),
                  let revision = (value["revision"] as? String).flatMap(UUID.init(uuidString:)),
                  let title = value["title"] as? String, TemplateMenuEntry.validTitle(title),
                  let enabled = value["enabled"] as? Bool else { return nil }
            return TemplateMenuEntry(id: id, revision: revision, title: title, enabled: enabled)
        }
        return entries.count == values.count && Set(entries.map(\.id)).count == entries.count ? entries : []
    }

    static func publish(_ entries: [TemplateMenuEntry]) {
        guard self.entries != entries else { return }
        settings.set(entries.map { entry in
            ["id": entry.id.uuidString, "revision": entry.revision.uuidString, "title": entry.title, "enabled": entry.enabled]
        }, forKey: key)
    }
}

enum Feature: String {
    case newFile, copyPath, selectCreatedFile

    var isEnabled: Bool {
        get { settings.object(forKey: rawValue) as? Bool ?? true }
        nonmutating set { settings.set(newValue, forKey: rawValue) }
    }
}
