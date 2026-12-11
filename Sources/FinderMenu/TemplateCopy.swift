import Darwin
import Foundation

enum TemplateCopyError: LocalizedError {
    case invalidDirectory
    case invalidName
    case invalidTemplate
    case noAvailableName
    case system(Int32)

    var errorDescription: String? {
        switch self {
        case .invalidDirectory: return "目标必须是现有文件系统目录，且路径中不能包含符号链接。"
        case .invalidName: return "模板的默认文件名无效。"
        case .invalidTemplate: return "请选择可读的普通文件。文件夹、符号链接和不可用的文件不能作为模板。"
        case .noAvailableName: return "该文件夹中的同名文件过多，请选择其他目录。"
        case .system(let code):
            switch code {
            case EACCES, EPERM, EROFS: return "没有权限在该位置创建文件，或该位置是只读的。"
            case ENOSPC, EDQUOT: return "可用磁盘空间不足，或已达到存储配额。"
            case ELOOP, ENOTDIR, ENOENT: return "目标目录已移动、不可用或包含符号链接。"
            case ENAMETOOLONG: return "目标路径或文件名过长。"
            case ENOTSUP: return "该位置不支持安全的新建操作。请选择普通本地文件夹。"
            default: return "无法创建文件。系统错误：\(code)。"
            }
        }
    }
}

enum TemplateCopy {
    static func create(from source: URL, in directory: String, baseName: String, extension suffix: String) throws -> URL {
        let input = try openSourceFile(source)
        defer { close(input) }
        return try create(from: input, in: directory, baseName: baseName, extension: suffix)
    }

    static func openSourceFile(_ source: URL) throws -> Int32 {
        guard source.isFileURL, !source.lastPathComponent.isEmpty else { throw TemplateCopyError.invalidTemplate }
        let directory = try openDirectory(source.deletingLastPathComponent().path)
        defer { close(directory) }
        return try openRegularFile(at: directory, name: source.lastPathComponent)
    }

    static func openRegularFile(at directory: Int32, name: String) throws -> Int32 {
        let input = openat(directory, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard input >= 0 else { throw TemplateCopyError.system(errno) }
        var sourceInfo = stat()
        guard fstat(input, &sourceInfo) == 0, sourceInfo.st_mode & S_IFMT == S_IFREG else {
            close(input)
            throw TemplateCopyError.invalidTemplate
        }
        return input
    }

    static func copyData(from input: Int32, to output: Int32) throws {
        guard fcopyfile(input, output, nil, copyfile_flags_t(COPYFILE_DATA)) == 0,
              fsync(output) == 0 else { throw TemplateCopyError.system(errno) }
    }

    static func create(from input: Int32, in directory: String, baseName: String, extension suffix: String) throws -> URL {
        guard TemplateNames.validName(base: baseName, extension: suffix) else { throw TemplateCopyError.invalidName }
        let destination = try openDirectory(directory)
        defer { close(destination) }
        let stagingName = ".superright-\(UUID().uuidString)"
        guard mkdirat(destination, stagingName, 0o700) == 0 else { throw TemplateCopyError.system(errno) }
        var stageInfo = stat()
        guard fstatat(destination, stagingName, &stageInfo, AT_SYMLINK_NOFOLLOW) == 0 else {
            throw TemplateCopyError.system(errno)
        }
        defer { removeStaging(stagingName, from: destination, matching: stageInfo) }

        let stage = openat(destination, stagingName, O_RDONLY | O_NOFOLLOW | O_DIRECTORY | O_CLOEXEC)
        guard stage >= 0 else { throw TemplateCopyError.system(errno) }
        defer { close(stage) }
        var openedStage = stat()
        guard fstat(stage, &openedStage) == 0, sameNode(stageInfo, openedStage),
              openedStage.st_uid == geteuid(), openedStage.st_mode & 0o077 == 0 else {
            throw TemplateCopyError.invalidDirectory
        }

        let tempName = "contents"
        let output = openat(stage, tempName, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o666)
        guard output >= 0 else { throw TemplateCopyError.system(errno) }
        defer {
            close(output)
            unlinkat(stage, tempName, 0)
        }
        try copyData(from: input, to: output)

        for number in 1...10_000 {
            let name = TemplateNames.filename(base: baseName, extension: suffix, number: number)
            guard name.utf8.count <= 255 else { throw TemplateCopyError.noAvailableName }
            if try publish(tempName, from: stage, as: name, in: destination) {
                return URL(fileURLWithPath: directory, isDirectory: true).appendingPathComponent(name)
            }
        }
        throw TemplateCopyError.noAvailableName
    }

    static func openDirectory(_ path: String) throws -> Int32 {
        guard CreationRequest.validDirectoryPath(path) else { throw TemplateCopyError.invalidDirectory }
        let flags = O_SEARCH | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC
        var directory = open("/", flags)
        guard directory >= 0 else { throw TemplateCopyError.system(errno) }
        for component in path.split(separator: "/") {
            let child = openat(directory, String(component), flags)
            let error = errno
            close(directory)
            guard child >= 0 else { throw TemplateCopyError.system(error) }
            directory = child
        }
        return directory
    }

    // Both publication operations fail if the destination exists, including a broken symlink.
    private static func publish(_ temporary: String, from stage: Int32, as name: String, in destination: Int32) throws -> Bool {
        if renameatx_np(stage, temporary, destination, name, UInt32(RENAME_EXCL)) == 0 { return true }
        var error = errno
        if error == ENOTSUP || error == ENOSYS || error == EINVAL {
            if linkat(stage, temporary, destination, name, 0) == 0 { return true }
            error = errno
        }
        if error == EEXIST { return false }
        throw TemplateCopyError.system(error)
    }

    private static func sameNode(_ lhs: stat, _ rhs: stat) -> Bool {
        lhs.st_dev == rhs.st_dev && lhs.st_ino == rhs.st_ino
    }

    private static func removeStaging(_ name: String, from parent: Int32, matching original: stat) {
        var current = stat()
        if fstatat(parent, name, &current, AT_SYMLINK_NOFOLLOW) == 0, sameNode(original, current) {
            unlinkat(parent, name, AT_REMOVEDIR)
        }
    }
}
