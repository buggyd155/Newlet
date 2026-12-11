import Darwin
import Foundation

private let templates = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    .appendingPathComponent("Resources/Templates", isDirectory: true)

func testFinderPaths() {
    let directory = URL(fileURLWithPath: "/Users/测试/合同 样本", isDirectory: true)
    let file = directory.appendingPathComponent("中文 & 空格 #1.txt")
    let folder = directory.appendingPathComponent("下一级目录", isDirectory: true)
    let remote = URL(string: "https://example.invalid/document")!
    checkEqual(FinderPathCopy.directory.paths(target: directory, selectedItems: [file]), [directory.path])
    checkEqual(FinderPathCopy.selection.paths(target: directory, selectedItems: [file, folder]), [file.path, folder.path])
    checkEqual(FinderPathCopy.selection.paths(target: directory, selectedItems: []), [])
    checkEqual(FinderPathCopy.selection.paths(target: directory, selectedItems: [file, remote]), [])
    checkEqual(FinderPathCopy.directory.paths(target: nil, selectedItems: [file]), [])
    checkEqual(FinderPathCopy.directory.paths(target: remote, selectedItems: nil), [])
}

func testCreationRequests() {
    let directory = "/Users/测试/带空格 & #+%.😀"
    for template in BuiltinTemplate.allCases {
        let request = CreationRequest(directory: directory, template: .builtin(template))
        checkEqual(request?.url.flatMap(CreationRequest.init(url:)), request)
    }
    let custom = TemplateReference.custom(id: UUID(), revision: UUID())
    let request = CreationRequest(directory: directory, template: custom)
    checkEqual(request?.url.flatMap(CreationRequest.init(url:)), request)
    check(TemplateReference(rawValue: "custom:../../file") == nil, "自定义模板只接受 ID 和修订号")
    let invalid = [
        "another://newfile?path=/tmp&template=word",
        "superright://settings?path=/tmp&template=word",
        "superright://newfile/extra?path=/tmp&template=word",
        "superright://newfile:333?path=/tmp&template=word",
        "superright://user@newfile?path=/tmp&template=word",
        "superright://newfile?path=/tmp&template=word#extra",
        "superright://newfile?path=/tmp&template=word&name=new.docx",
        "superright://newfile?path=/tmp&path=/tmp&template=word",
        "superright://newfile?template=word&template=text",
        "superright://newfile?path=/tmp&template=unrecognized",
        "superright://newfile?path=%2Ftmp%2F%2E%2E&template=word",
        "superright://newfile?path=%2Ftmp%00&template=word",
        "superright://newfile?path=%2Ftmp%2F%2Ftest&template=word",
        "superright://newfile?path=tmp&template=word",
    ]
    for link in invalid {
        check(URL(string: link).flatMap(CreationRequest.init(url:)) == nil, "应拒绝无效参数")
    }
}

func testBuiltinCopy() throws {
    try withTempFolder { folder in
        for template in BuiltinTemplate.allCases {
            let source = templates.appendingPathComponent(template.rawValue).appendingPathExtension(template.fileExtension)
            let copy = try TemplateCopy.create(from: source, in: folder.path, baseName: template.baseName, extension: template.fileExtension)
            let original = try Data(contentsOf: source)
            let created = try Data(contentsOf: copy)
            checkEqual(created, original)
            checkEqual(copy.lastPathComponent, template.baseName + "." + template.fileExtension)
        }
        let contents = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        checkEqual(contents.count, BuiltinTemplate.allCases.count)
    }
}

func testConcurrentCopies() throws {
    try withTempFolder { folder in
        let source = templates.appendingPathComponent("word.docx")
        let original = Data("保留我".utf8)
        let existing = folder.appendingPathComponent("测试.docx")
        try original.write(to: existing)
        let dangling = folder.appendingPathComponent("测试 2.docx")
        let missing = folder.appendingPathComponent("不存在")
        try FileManager.default.createSymbolicLink(at: dangling, withDestinationURL: missing)
        let collisionDirectory = folder.appendingPathComponent("测试 3.docx")
        try FileManager.default.createDirectory(at: collisionDirectory, withIntermediateDirectories: false)

        let tasks = 16
        let lock = NSLock()
        var results: [Result<URL, Error>] = []
        DispatchQueue.concurrentPerform(iterations: tasks) { _ in
            let result = Result { try TemplateCopy.create(from: source, in: folder.path, baseName: "测试", extension: "docx") }
            lock.lock()
            results.append(result)
            lock.unlock()
        }

        let copies = try results.map { try $0.get() }
        checkEqual(Set(copies.map(\.lastPathComponent)), Set((4...(tasks + 3)).map { "测试 \($0).docx" }))
        let expected = try Data(contentsOf: source)
        for file in copies {
            let bytes = try Data(contentsOf: file)
            checkEqual(bytes, expected)
        }
        let originalBytes = try Data(contentsOf: existing)
        checkEqual(originalBytes, original)
        let linkTarget = try FileManager.default.destinationOfSymbolicLink(atPath: dangling.path)
        checkEqual(linkTarget, missing.path)
        let contents = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        checkEqual(contents.count, tasks + 3)
    }
}

func testRejectedCopies() throws {
    try withTempFolder { folder in
        let source = templates.appendingPathComponent("word.docx")
        let real = folder.appendingPathComponent("真实", isDirectory: true)
        let link = folder.appendingPathComponent("链接", isDirectory: true)
        let child = real.appendingPathComponent("子目录", isDirectory: true)
        try FileManager.default.createDirectory(at: child, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        for path in [link.path, link.path + "/子目录", child.path + "/..", source.path] {
            expectFailure({
                _ = try TemplateCopy.create(from: source, in: path, baseName: "样本", extension: "docx")
            }, "应拒绝链接、路径穿越或文件目标")
        }
        for name in ["../跳出", " ", "坏\u{0}名字", "斜/杠", "含:冒号"] {
            expectFailure({
                _ = try TemplateCopy.create(from: source, in: child.path, baseName: name, extension: "docx")
            }, "应拒绝非法文件名")
        }
        let linkedTemplate = folder.appendingPathComponent("模板链接.docx")
        try FileManager.default.createSymbolicLink(at: linkedTemplate, withDestinationURL: source)
        for invalidSource in [linkedTemplate, child, folder.appendingPathComponent("缺失.docx")] {
            expectFailure({
                _ = try TemplateCopy.create(from: invalidSource, in: child.path, baseName: "样本", extension: "docx")
            }, "应拒绝缺失或非普通文件模板")
        }
        expectFailure({
            _ = try TemplateCopy.create(from: source, in: child.path, baseName: String(repeating: "长", count: 300), extension: "docx")
        }, "应拒绝太长的文件名并清理本次暂存文件")
        if geteuid() != 0 {
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: child.path)
            defer { _ = chmod(child.path, 0o700) }
            expectFailure({
                _ = try TemplateCopy.create(from: source, in: child.path, baseName: "样本", extension: "docx")
            }, "应安全处理目录不可写")
        }
        let contents = try FileManager.default.contentsOfDirectory(atPath: child.path)
        check(contents.isEmpty, "失败后目标目录应为空")
    }
}
