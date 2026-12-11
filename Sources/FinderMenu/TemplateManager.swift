import AppKit

final class TemplateManager: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private let library: TemplateLibrary
    private let table = NSTableView()
    private let status = NSTextField(labelWithString: "")
    private var records: [CustomTemplate] = []
    private(set) var isBusy = false

    private lazy var addButton = button("导入文件…", action: #selector(importFile))
    private lazy var textButton = button("添加空白文本…", action: #selector(addBlankText))
    private lazy var folderButton = button("打开模板目录", action: #selector(openFolder))
    private lazy var editButton = button("编辑名称…", action: #selector(editTemplate))
    private lazy var replaceButton = button("替换文件…", action: #selector(replaceTemplate))
    private lazy var toggleButton = button("停用", action: #selector(toggleTemplate))
    private lazy var upButton = button("上移", action: #selector(moveTemplateUp))
    private lazy var downButton = button("下移", action: #selector(moveTemplateDown))
    private lazy var deleteButton = button("删除…", action: #selector(deleteTemplate))

    init(library: TemplateLibrary) {
        self.library = library
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func loadView() {
        let heading = NSTextField(labelWithString: "自定义模板")
        heading.font = .boldSystemFont(ofSize: NSFont.systemFontSize + 2)

        let addRow = NSStackView(views: [addButton, textButton, folderButton])
        let actions = NSStackView(views: [editButton, replaceButton, toggleButton, upButton, downButton, deleteButton])
        addRow.spacing = 8
        actions.spacing = 8

        configureTable()
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scroll.widthAnchor.constraint(equalToConstant: 624),
            scroll.heightAnchor.constraint(equalToConstant: 194),
        ])

        status.textColor = .secondaryLabelColor
        status.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        let stack = NSStackView(views: [heading, addRow, scroll, actions, status])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        view = stack
        updateControls()
    }

    func reloadTemplates() {
        perform { _ in nil }
    }

    private func configureTable() {
        table.delegate = self
        table.dataSource = self
        table.usesAlternatingRowBackgroundColors = true
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.allowsColumnReordering = false
        table.rowHeight = 25
        table.target = self
        table.doubleAction = #selector(editTemplate)
        table.setAccessibilityLabel("自定义模板列表")
        table.registerForDraggedTypes([.fileURL])

        for (id, title, width) in [("title", "菜单名称", 230.0), ("filename", "默认文件名", 267.0), ("enabled", "状态", 85.0)] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            column.title = title
            column.width = width
            column.minWidth = 60
            table.addTableColumn(column)
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { records.count }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        guard let column else { return nil }
        let template = records[row]
        let value: String
        switch column.identifier.rawValue {
        case "title": value = template.menu.title
        case "filename": value = template.filename
        default: value = template.menu.enabled ? "已启用" : "已停用"
        }
        let label = NSTextField(labelWithString: value)
        label.lineBreakMode = .byTruncatingTail
        label.toolTip = value
        return label
    }

    func tableViewSelectionDidChange(_ notification: Notification) { updateControls() }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int,
                   proposedDropOperation operation: NSTableView.DropOperation) -> NSDragOperation {
        guard !isBusy, !droppedFiles(info).isEmpty else { return [] }
        tableView.setDropRow(-1, dropOperation: .on)
        return .copy
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int,
                   dropOperation: NSTableView.DropOperation) -> Bool {
        let files = droppedFiles(info)
        guard !isBusy, !files.isEmpty else { return false }
        importFiles(files)
        return true
    }

    private func droppedFiles(_ info: NSDraggingInfo) -> [URL] {
        let files = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        return files as? [URL] ?? []
    }

    private var selected: CustomTemplate? {
        let row = table.selectedRow
        return records.indices.contains(row) ? records[row] : nil
    }

    private func updateControls() {
        let selection = selected
        for button in [addButton, textButton, folderButton] {
            button.isEnabled = !isBusy
        }
        for button in [editButton, replaceButton, toggleButton, deleteButton] {
            button.isEnabled = !isBusy && selection != nil
        }
        toggleButton.title = selection?.menu.enabled == false ? "启用" : "停用"
        upButton.isEnabled = !isBusy && table.selectedRow > 0
        downButton.isEnabled = !isBusy && table.selectedRow >= 0 && table.selectedRow < records.count - 1
        status.stringValue = isBusy ? "正在处理模板…" : "可把普通文件拖到模板列表。"
    }

    private func button(_ title: String, action: Selector) -> NSButton {
        NSButton(title: title, target: self, action: action)
    }

    private func perform(_ action: @escaping (TemplateLibrary) throws -> UUID?, completion: (() -> Void)? = nil) {
        guard !isBusy else { return }
        isBusy = true
        updateControls()
        let previousID = selected?.menu.id
        library.workQueue.async {
            let result = Result { try action(self.library) }
            let catalog = Result { try self.library.records() }
            DispatchQueue.main.async {
                self.isBusy = false
                if case .success(let records) = catalog {
                    self.records = records
                    self.table.reloadData()
                    let preferredID = (try? result.get()) ?? previousID
                    if let row = records.firstIndex(where: { $0.menu.id == preferredID }) {
                        self.table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                        self.table.scrollRowToVisible(row)
                    } else {
                        self.table.deselectAll(nil)
                    }
                }
                self.updateControls()
                switch (result, catalog) {
                case (.failure(let error), _), (_, .failure(let error)): self.showError(error)
                default: completion?()
                }
            }
        }
    }

    private func showError(_ error: Error) {
        guard let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = "无法完成模板操作"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "好")
        alert.beginSheetModal(for: window)
    }

    private func chooseFile(title: String, multiple: Bool, completion: @escaping ([URL]) -> Void) {
        guard let window = view.window else { return }
        let panel = NSOpenPanel()
        panel.title = title
        panel.prompt = multiple ? "导入" : "替换"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = multiple
        panel.resolvesAliases = false
        panel.canDownloadUbiquitousContents = false
        panel.canResolveUbiquitousConflicts = false
        panel.beginSheetModal(for: window) { response in
            if response == .OK { completion(panel.urls) }
        }
    }

    @objc private func importFile() {
        chooseFile(title: "选择模板文件", multiple: true) { self.importFiles($0) }
    }

    private func importFiles(_ files: [URL]) {
        perform { library in
            var lastID: UUID?
            var failures: [String] = []
            for file in files {
                do {
                    lastID = try library.addFile(file).menu.id
                } catch {
                    failures.append("\(file.lastPathComponent) · \(error.localizedDescription)")
                }
            }
            if !failures.isEmpty {
                let summary = failures.prefix(5).joined(separator: "\n")
                let extra = failures.count > 5 ? "\n另有 \(failures.count - 5) 个文件未导入。" : ""
                throw ImportFailure(description: summary + extra)
            }
            return lastID
        }
    }

    private struct ImportFailure: LocalizedError {
        let description: String
        var errorDescription: String? { description }
    }

    @objc private func addBlankText() { editNames(of: nil) }

    @objc private func editTemplate() {
        guard let selected, !isBusy else { return }
        editNames(of: selected)
    }

    private func editNames(of template: CustomTemplate?) {
        guard let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = template == nil ? "添加空白文本模板" : "编辑模板名称"
        alert.informativeText = template == nil
            ? "支持 TXT、Markdown、CSV、TSV 和 LOG。其他格式请导入实际文件。"
            : "默认文件名只填写名称部分。"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")
        let title = NSTextField(string: template?.menu.title ?? "")
        let base = NSTextField(string: template?.baseName ?? "")
        let suffix = NSTextField(string: template?.fileExtension ?? "txt")
        suffix.isEditable = template == nil
        let fields = NSGridView(views: [
            [NSTextField(labelWithString: "菜单名称"), title],
            [NSTextField(labelWithString: "默认文件名"), base],
            [NSTextField(labelWithString: "扩展名"), suffix],
        ])
        fields.rowSpacing = 10
        fields.columnSpacing = 12
        title.setAccessibilityLabel("菜单名称")
        base.setAccessibilityLabel("默认文件名")
        suffix.setAccessibilityLabel("扩展名")
        title.widthAnchor.constraint(equalToConstant: 240).isActive = true
        fields.frame.size = fields.fittingSize
        alert.accessoryView = fields
        alert.window.initialFirstResponder = title
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            let menuTitle = title.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let baseName = base.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let fileExtension = suffix.stringValue
            self.perform { library in
                if let template {
                    try library.rename(template.menu.reference, title: menuTitle, baseName: baseName)
                    return template.menu.id
                }
                return try library.addBlankText(title: menuTitle, baseName: baseName, suffix: fileExtension).menu.id
            }
        }
    }

    @objc private func replaceTemplate() {
        guard let selected else { return }
        chooseFile(title: "选择同一扩展名的替换文件", multiple: false) { files in
            guard let file = files.first else { return }
            self.perform { library in
                try library.replace(selected.menu.reference, with: file)
                return selected.menu.id
            }
        }
    }

    @objc private func toggleTemplate() {
        guard let selected else { return }
        perform { library in
            try library.setEnabled(selected.menu.reference, !selected.menu.enabled)
            return selected.menu.id
        }
    }

    @objc private func moveTemplateUp() { moveTemplate(by: -1) }
    @objc private func moveTemplateDown() { moveTemplate(by: 1) }

    private func moveTemplate(by offset: Int) {
        guard let selected else { return }
        perform { library in
            try library.move(selected.menu.reference, by: offset)
            return selected.menu.id
        }
    }

    @objc private func deleteTemplate() {
        guard let selected, let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = "删除「\(selected.menu.title)」？"
        alert.informativeText = "将删除 Newlet 模板库中的副本。"
        alert.addButton(withTitle: "删除")
        alert.addButton(withTitle: "取消")
        alert.buttons.first?.hasDestructiveAction = true
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            self.perform { library in
                try library.remove(selected.menu.reference)
                return nil
            }
        }
    }

    @objc private func openFolder() {
        perform { _ in nil } completion: {
            NSWorkspace.shared.open(self.library.directoryURL)
        }
    }
}
