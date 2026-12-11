import Darwin
import Foundation

func testTemplateLibrary() throws {
    try withTempFolder { folder in
        let output = try subfolder("新建位置", in: folder)
        let first = folder.appendingPathComponent("第一份.bin")
        let second = folder.appendingPathComponent("第二份.bin")
        let replacement = folder.appendingPathComponent("替换.BIN")
        let otherFormat = folder.appendingPathComponent("不同格式.txt")
        let firstBytes = Data([0, 11, 222, 255, 0])
        let secondBytes = Data([255, 0, 35, 128])
        let replacedBytes = Data([0, 254, 0, 35, 128, 178])
        try firstBytes.write(to: first)
        try secondBytes.write(to: second)
        try replacedBytes.write(to: replacement)
        try Data("不同类型".utf8).write(to: otherFormat)

        var menu: [TemplateMenuEntry] = []
        let library = TemplateLibrary(applicationSupport: folder) { menu = $0 }
        let original = try library.addFile(first)
        let additional = try library.addFile(second)
        try library.rename(original.menu.reference, title: "同名", baseName: "新建甲")
        try library.rename(additional.menu.reference, title: "同名", baseName: "新建乙")
        let beforeSort = try library.records()
        let alpha = beforeSort[0]
        let beta = beforeSort[1]
        try library.move(beta.menu.reference, by: -1)
        checkEqual(menu.map(\.id), [beta.menu.id, alpha.menu.id])
        checkEqual(menu.map(\.title), ["同名", "同名"])

        let relaunched = TemplateLibrary(applicationSupport: folder)
        let reloaded = try relaunched.records()
        checkEqual(reloaded, [beta, alpha])
        let alphaRequest = CreationRequest(directory: output.path, template: alpha.menu.reference)!
        let betaRequest = CreationRequest(directory: output.path, template: beta.menu.reference)!
        try checkFile(relaunched.createFile(for: alphaRequest), named: "新建甲.bin", contains: firstBytes)
        try checkFile(relaunched.createFile(for: betaRequest), named: "新建乙.bin", contains: secondBytes)

        expectCatalogError { try library.replace(alpha.menu.reference, with: otherFormat) }
        let rejected = try library.records()
        checkEqual(rejected, reloaded)

        try library.replace(alpha.menu.reference, with: replacement)
        expectCatalogError { _ = try relaunched.createFile(for: alphaRequest) }
        let replacedCatalog = try relaunched.records()
        let updated = replacedCatalog[1]
        let updatedRequest = CreationRequest(directory: output.path, template: updated.menu.reference)!
        try checkFile(relaunched.createFile(for: updatedRequest), named: "新建甲 2.bin", contains: replacedBytes)
        checkEqual(updated.menu.id, alpha.menu.id)
        check(updated.menu.revision != alpha.menu.revision, "替换后旧菜单必须失效")
        checkEqual(updated.fileExtension, "bin")
        check(!FileManager.default.fileExists(atPath: library.directoryURL.appendingPathComponent(alpha.storageName!).path),
              "替换后应移除受管的旧副本")

        try library.setEnabled(updated.menu.reference, false)
        let disabledCatalog = try library.records()
        let disabled = disabledCatalog[1]
        check(!disabled.menu.enabled, "停用须保存到模板库")
        let disabledRequest = CreationRequest(directory: output.path, template: disabled.menu.reference)!
        expectCatalogError { _ = try relaunched.createFile(for: disabledRequest) }
        try library.setEnabled(disabled.menu.reference, true)
        let enabledCatalog = try library.records()
        check(enabledCatalog[1].menu.enabled, "重新启用须保存到模板库")

        let extensionless = folder.appendingPathComponent("无扩展名")
        try firstBytes.write(to: extensionless)
        let extensionlessTemplate = try library.addFile(extensionless)
        let extRequest = CreationRequest(directory: output.path, template: extensionlessTemplate.menu.reference)!
        try checkFile(relaunched.createFile(for: extRequest), named: "无扩展名", contains: firstBytes)

        let blank = try library.addBlankText(title: "读书笔记", baseName: "笔记", suffix: "MD")
        checkEqual(blank.filename, "笔记.md")
        check(blank.storageName == nil, "空白文本以允许的格式保存定义")
        expectCatalogError { _ = try library.addBlankText(title: "不支持", baseName: "文档", suffix: "dwg") }

        let unrelated = library.directoryURL.appendingPathComponent("无关文件.txt")
        try secondBytes.write(to: unrelated)
        try library.remove(beta.menu.reference)
        expectCatalogError { _ = try relaunched.createFile(for: betaRequest) }
        try checkFile(first, named: "第一份.bin", contains: firstBytes)
        try checkFile(second, named: "第二份.bin", contains: secondBytes)
        try checkFile(replacement, named: "替换.BIN", contains: replacedBytes)
        try checkFile(unrelated, named: "无关文件.txt", contains: secondBytes)
        try checkFile(output.appendingPathComponent("新建乙.bin"), named: "新建乙.bin", contains: secondBytes)
    }
}

func testLibraryIntegrity() throws {
    try withTempFolder { folder in
        let library = TemplateLibrary(applicationSupport: folder)
        let source = folder.appendingPathComponent("样本.bin")
        let bytes = Data((0...255).map(UInt8.init))
        try bytes.write(to: source)
        let linked = folder.appendingPathComponent("链接.bin")
        try FileManager.default.createSymbolicLink(at: linked, withDestinationURL: source)
        expectFailure({ _ = try library.addFile(linked) }, "不能导入符号链接")
        expectFailure({ _ = try library.addFile(folder) }, "不能导入目录")
        let emptyOffice = folder.appendingPathComponent("空白.docx")
        try Data().write(to: emptyOffice)
        expectCatalogError { _ = try library.addFile(emptyOffice) }

        let directory = try subfolder("源目录", in: folder)
        let nested = directory.appendingPathComponent("测试.bin")
        try bytes.write(to: nested)
        let directoryLink = folder.appendingPathComponent("目录链接")
        try FileManager.default.createSymbolicLink(at: directoryLink, withDestinationURL: directory)
        expectFailure({
            _ = try library.addFile(directoryLink.appendingPathComponent("测试.bin"))
        }, "不能通过符号链接目录读取模板")

        let lock = NSLock()
        var failures: [Error] = []
        DispatchQueue.concurrentPerform(iterations: 12) { _ in
            do {
                let another = TemplateLibrary(applicationSupport: folder)
                _ = try another.addFile(source)
            } catch {
                lock.lock()
                failures.append(error)
                lock.unlock()
            }
        }
        check(failures.isEmpty, "独立模板库实例并行导入应全部成功")
        let records = try library.records()
        checkEqual(records.count, 12)
        checkEqual(Set(records.map { $0.menu.id }).count, 12)
        let payloads = try FileManager.default.contentsOfDirectory(atPath: library.directoryURL.path)
        checkEqual(payloads.filter { !$0.hasPrefix(".") }.count, 12)

        let catalog = library.directoryURL.appendingPathComponent(".catalog.json")
        try FileManager.default.removeItem(at: catalog)
        try FileManager.default.createSymbolicLink(at: catalog, withDestinationURL: source)
        expectFailure({ _ = try library.addFile(source) }, "不能跟随模板清单符号链接")
        try checkFile(source, named: "样本.bin", contains: bytes)
        let remaining = try FileManager.default.contentsOfDirectory(atPath: library.directoryURL.path)
        checkEqual(Set(remaining), Set(payloads))

        let alternative = try subfolder("隔离测试", in: folder)
        let unsafe = alternative.appendingPathComponent("SuperRight")
        try FileManager.default.createSymbolicLink(at: unsafe, withDestinationURL: library.directoryURL)
        expectFailure({
            _ = try TemplateLibrary(applicationSupport: alternative).records()
        }, "不能使用符号链接作为库目录")
    }
}

private func subfolder(_ name: String, in parent: URL) throws -> URL {
    let folder = parent.appendingPathComponent(name, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    return folder
}

private func checkFile(_ file: URL, named name: String, contains expected: Data) throws {
    let actual = try Data(contentsOf: file)
    checkEqual(file.lastPathComponent, name)
    checkEqual(actual, expected)
}

private func expectCatalogError(_ operation: () throws -> Void) {
    do {
        try operation()
        check(false, "预期模板库拒绝操作")
    } catch {
        check(error is TemplateLibraryError, "意外错误：\(error)")
    }
}
