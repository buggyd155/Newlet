import AppKit
import FinderSync

final class SettingsWindowController: NSWindowController, NSWindowDelegate, NSTabViewDelegate {
    private let manager: TemplateManager
    private let extensionStatus = NSTextField(labelWithString: "")
    private let extensionIcon = NSImageView()
    private let tabs = NSTabView()
    var onClose: (() -> Void)?

    init(library: TemplateLibrary) {
        manager = TemplateManager(library: library)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 696, height: 465),
            styleMask: [.titled, .closable], backing: .buffered, defer: false
        )
        window.title = "Newlet 设置"
        super.init(window: window)
        window.delegate = self
        let content = NSViewController()
        content.addChild(manager)
        content.view = makeContent()
        window.contentViewController = content
        window.center()
        refreshExtensionStatus()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func windowShouldClose(_ sender: NSWindow) -> Bool { !manager.isBusy }
    func windowWillClose(_ notification: Notification) { onClose?() }
    func windowDidBecomeKey(_ notification: Notification) { refreshExtensionStatus() }

    func refreshExtensionStatus() {
        let enabled = FIFinderSyncController.isExtensionEnabled
        extensionStatus.stringValue = enabled ? "访达扩展已启用" : "访达扩展未启用"
        let symbol = enabled ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
        extensionIcon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        extensionIcon.contentTintColor = enabled ? .systemGreen : .systemOrange
    }

    func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        if tabViewItem?.identifier as? String == "templates" {
            manager.reloadTemplates()
        } else {
            refreshExtensionStatus()
        }
    }

    private func makeContent() -> NSView {
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.widthAnchor.constraint(equalToConstant: 42).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 42).isActive = true
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let name = NSTextField(labelWithString: "Newlet（新建一下）")
        name.font = .boldSystemFont(ofSize: NSFont.systemFontSize + 3)
        let details = NSTextField(labelWithString: "版本 \(version)")
        details.textColor = .secondaryLabelColor
        let titles = NSStackView(views: [name, details])
        titles.orientation = .vertical
        titles.alignment = .leading
        titles.spacing = 2

        let license = NSButton(title: "许可证…", target: self, action: #selector(showLicense))
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let header = NSStackView(views: [icon, titles, spacer, license])
        header.alignment = .centerY
        header.spacing = 10
        header.translatesAutoresizingMaskIntoConstraints = false

        let general = NSTabViewItem(identifier: "general")
        general.label = "通用"
        general.view = inset(makeGeneralSettings())
        tabs.addTabViewItem(general)

        let templates = NSTabViewItem(identifier: "templates")
        templates.label = "模板管理"
        templates.view = inset(manager.view)
        tabs.addTabViewItem(templates)
        tabs.delegate = self
        tabs.translatesAutoresizingMaskIntoConstraints = false

        let content = NSView()
        content.addSubview(header)
        content.addSubview(tabs)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            header.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            header.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            tabs.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 14),
            tabs.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            tabs.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            tabs.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16),
        ])
        return content
    }

    private func makeGeneralSettings() -> NSView {
        let manage = NSButton(title: "管理访达扩展…", target: self, action: #selector(openExtensionSettings))
        let extensionRow = NSStackView(views: [extensionIcon, extensionStatus, manage])
        extensionRow.alignment = .centerY
        extensionRow.spacing = 8
        let preferences = heading("访达菜单")
        let toolbar = heading("访达工具栏")
        let toolbarInstructions = hint("在访达选择「显示」→「自定义工具栏」，拖入或移出「Newlet 新建文件」。iCloud 云盘取不到目录时，可以在本地新建后再移入。")
        let selectionInstructions = hint("仅在操作时的访达仍位于前台时尝试选中文件。")

        let content = NSStackView(views: [
            extensionRow,
            preferences,
            checkbox("显示「新建文件」", feature: .newFile, action: #selector(toggleNewFile(_:))),
            checkbox("显示「复制路径」", feature: .copyPath, action: #selector(toggleCopyPath(_:))),
            checkbox("新建后在访达中选中文件", feature: .selectCreatedFile, action: #selector(toggleSelection(_:))),
            selectionInstructions,
            toolbar,
            toolbarInstructions,
        ])
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 8
        content.setCustomSpacing(20, after: extensionRow)
        content.setCustomSpacing(18, after: selectionInstructions)
        return content
    }

    private func inset(_ view: NSView) -> NSView {
        let container = NSView()
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: container.topAnchor, constant: 12),
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 10),
            view.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -10),
            view.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor, constant: -10),
        ])
        return container
    }

    private func heading(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        return label
    }

    private func hint(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.textColor = .secondaryLabelColor
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.widthAnchor.constraint(equalToConstant: 560).isActive = true
        return label
    }

    private func checkbox(_ title: String, feature: Feature, action: Selector) -> NSButton {
        let checkbox = NSButton(checkboxWithTitle: title, target: self, action: action)
        checkbox.state = feature.isEnabled ? .on : .off
        return checkbox
    }

    @objc private func openExtensionSettings() {
        FIFinderSyncController.showExtensionManagementInterface()
    }

    @objc private func showLicense() {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "开源许可证"
        alert.informativeText = "Newlet 基于 nikgrbn 的 Finder Menu，按 MIT 许可证使用。"
        alert.addButton(withTitle: "关闭")
        if let url = Bundle.main.url(forResource: "LICENSE", withExtension: nil),
           let license = try? String(contentsOf: url, encoding: .utf8) {
            let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 460, height: 190))
            scroll.hasVerticalScroller = true
            scroll.borderType = .bezelBorder
            let text = NSTextView(frame: scroll.bounds)
            text.string = license
            text.isEditable = false
            text.isVerticallyResizable = true
            text.autoresizingMask = [.width]
            text.textContainer?.widthTracksTextView = true
            text.textContainerInset = NSSize(width: 8, height: 8)
            scroll.documentView = text
            alert.accessoryView = scroll
        }
        alert.beginSheetModal(for: window)
    }

    @objc private func toggleNewFile(_ button: NSButton) {
        Feature.newFile.isEnabled = button.state == .on
    }

    @objc private func toggleCopyPath(_ button: NSButton) {
        Feature.copyPath.isEnabled = button.state == .on
    }

    @objc private func toggleSelection(_ button: NSButton) {
        Feature.selectCreatedFile.isEnabled = button.state == .on
    }
}
