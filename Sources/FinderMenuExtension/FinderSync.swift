import Cocoa
import FinderSync

@objc(NewletSync)
final class FinderMenuSync: FIFinderSync {
    private var templateActions: [Int: CreationRequest] = [:]
    private var pathAction: (tag: Int, kind: FinderPathCopy, paths: [String])?
    private var nextMenuTag = 1

    override init() {
        super.init()
        updateVolumes()
        let notifications = NSWorkspace.shared.notificationCenter
        notifications.addObserver(self, selector: #selector(updateVolumes), name: NSWorkspace.didMountNotification, object: nil)
        notifications.addObserver(self, selector: #selector(updateVolumes), name: NSWorkspace.didUnmountNotification, object: nil)
    }

    @objc private func updateVolumes() {
        let mounted = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: .skipHiddenVolumes) ?? []
        FIFinderSyncController.default().directoryURLs = Set(mounted + [URL(fileURLWithPath: "/", isDirectory: true)])
    }

    override var toolbarItemName: String { "Newlet 新建文件" }
    override var toolbarItemToolTip: String { "Newlet（新建一下）· 新建文件" }
    override var toolbarItemImage: NSImage {
        if let url = Bundle(for: FinderMenuSync.self).url(forResource: "ToolbarIcon", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            image.size = NSSize(width: 32, height: 32)
            image.isTemplate = false
            return image
        }
        return BrandMark.image(size: 32)
    }

    override func menu(for kind: FIMenuKind) -> NSMenu? {
        templateActions.removeAll(keepingCapacity: true)
        pathAction = nil
        let controller = FIFinderSyncController.default()
        let target = controller.targetedURL()

        switch kind {
        case .toolbarItemMenu:
            return templateMenu(for: target)
        case .contextualMenuForContainer, .contextualMenuForItems:
            let menu = NSMenu()
            if kind == .contextualMenuForContainer, Feature.newFile.isEnabled, target?.isFileURL == true {
                let item = menu.addItem(withTitle: "新建文件", action: nil, keyEquivalent: "")
                item.image = MenuIcon.make("doc.badge.plus")
                item.submenu = templateMenu(for: target)
            }
            if Feature.copyPath.isEnabled {
                let scope: FinderPathCopy = kind == .contextualMenuForContainer ? .directory : .selection
                let paths = scope.paths(target: target, selectedItems: controller.selectedItemURLs())
                if !paths.isEmpty, let tag = takeMenuTag() {
                    let title = scope == .directory ? "复制当前文件夹路径" : "复制路径"
                    let item = menu.addItem(withTitle: title, action: #selector(copyPath(_:)), keyEquivalent: "")
                    item.target = self
                    item.image = MenuIcon.make("doc.on.doc")
                    item.tag = tag
                    pathAction = (tag, scope, paths)
                }
            }
            return menu.items.isEmpty ? nil : menu
        default:
            return nil
        }
    }

    private func templateMenu(for target: URL?) -> NSMenu {
        let menu = NSMenu()
        guard Feature.newFile.isEnabled else {
            menu.addItem(withTitle: "已在 Newlet 设置中关闭新建文件", action: nil, keyEquivalent: "")
            return menu
        }
        guard let target, target.isFileURL else {
            menu.addItem(withTitle: "系统未提供当前目录", action: nil, keyEquivalent: "")
            menu.addItem(withTitle: "可在本地文件夹新建后再移入", action: nil, keyEquivalent: "")
            return menu
        }
        for template in BuiltinTemplate.allCases {
            addTemplate(template.menuTitle, reference: .builtin(template), icon: MenuIcon.format(template), target: target, to: menu)
        }
        let custom = TemplateMenuPreferences.entries.filter(\.enabled)
        if !custom.isEmpty, !menu.items.isEmpty { menu.addItem(.separator()) }
        let grouped = Dictionary(grouping: custom, by: \.title)
        let customIcon = custom.isEmpty ? nil : MenuIcon.make("doc")
        for entry in custom {
            let matches = grouped[entry.title] ?? []
            let number = matches.firstIndex(where: { $0.id == entry.id }).map { $0 + 1 } ?? 1
            let title = matches.count > 1 ? "\(entry.title)（\(number)）" : entry.title
            addTemplate(title, reference: entry.reference, icon: customIcon, target: target, to: menu)
        }
        if menu.items.isEmpty {
            menu.addItem(withTitle: "当前目录不可用，请重新打开菜单", action: nil, keyEquivalent: "")
        }
        return menu
    }

    private func addTemplate(_ title: String, reference: TemplateReference, icon: NSImage?, target: URL, to menu: NSMenu) {
        guard let request = CreationRequest(directory: target.path, template: reference), let tag = takeMenuTag() else { return }
        let item = menu.addItem(withTitle: title, action: #selector(createFile(_:)), keyEquivalent: "")
        item.target = self
        item.image = icon
        // 访达复制原生菜单。临时 tag 绑定这次显示的模板 ID 和修订号。
        item.tag = tag
        templateActions[tag] = request
    }

    private func takeMenuTag() -> Int? {
        guard nextMenuTag < Int(Int32.max) else { return nil }
        defer { nextMenuTag += 1 }
        return nextMenuTag
    }

    @objc private func createFile(_ sender: NSMenuItem) {
        guard Feature.newFile.isEnabled,
              let request = templateActions.removeValue(forKey: sender.tag),
              let target = FIFinderSyncController.default().targetedURL(),
              target.isFileURL, target.path == request.directory,
              let url = request.url else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.open(url, configuration: configuration, completionHandler: nil)
    }

    @objc private func copyPath(_ sender: NSMenuItem) {
        guard Feature.copyPath.isEnabled, let action = pathAction, action.tag == sender.tag else { return }
        let controller = FIFinderSyncController.default()
        let paths = action.kind.paths(target: controller.targetedURL(), selectedItems: controller.selectedItemURLs())
        guard paths == action.paths else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(paths.joined(separator: "\n"), forType: .string)
    }
}
