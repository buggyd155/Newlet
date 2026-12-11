import Darwin
import Foundation

var failures = 0

func check(_ condition: @autoclosure () -> Bool, _ message: String, file: StaticString = #fileID, line: UInt = #line) {
    guard !condition() else { return }
    failures += 1
    print("  失败 \(file):\(line) \(message)")
}

func checkEqual<T: Equatable>(_ actual: T, _ expected: T, file: StaticString = #fileID, line: UInt = #line) {
    check(actual == expected, "实际 \(actual)，预期 \(expected)", file: file, line: line)
}

func withTempFolder(_ test: (URL) throws -> Void) throws {
    // Foundation removes the /private prefix from the resolved path of system temp directories.
    guard let resolved = realpath(NSTemporaryDirectory(), nil) else { throw POSIXError(.ENOENT) }
    defer { free(resolved) }
    let root = URL(fileURLWithPath: String(cString: resolved), isDirectory: true)
    let folder = root.appendingPathComponent("NewletTests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    try test(folder)
}

func expectFailure(_ operation: () throws -> Void, _ message: String) {
    do {
        try operation()
        check(false, message)
    } catch {
        check(error is TemplateCopyError, "意外错误类型：\(error)")
    }
}

let tests: [(String, () throws -> Void)] = [
    ("通信参数验证", testCreationRequests),
    ("访达空白处与选中项的完整路径", testFinderPaths),
    ("五种内置模板的复制", testBuiltinCopy),
    ("并发递增及链接防覆盖", testConcurrentCopies),
    ("非法名称、路径、权限与异常清理", testRejectedCopies),
    ("自定义模板管理、内容一致及停用保护", testTemplateLibrary),
    ("模板库并行写入、异常隔离和来源验证", testLibraryIntegrity),
]
for (name, run) in tests {
    let before = failures
    do {
        try run()
    } catch {
        failures += 1
        print("  失败 \(error)")
    }
    print(failures == before ? "通过  \(name)" : "失败  \(name)")
}
exit(failures == 0 ? 0 : 1)
