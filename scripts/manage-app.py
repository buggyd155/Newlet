"""本机 Newlet 应用安装与可恢复卸载。仅在当前账户的应用目录操作。"""

import argparse
import ctypes
import fcntl
import os
from pathlib import Path
import plistlib
import stat
import subprocess
import sys
import tempfile
import time

APPLICATIONS = Path.home() / "Applications"
INSTALLED = APPLICATIONS / "Newlet.app"
EXTENSION = Path("Contents/PlugIns/NewletFinder.appex")
HOST_EXECUTABLE = Path("Contents/MacOS/Newlet")
EXTENSION_EXECUTABLE = EXTENSION / "Contents/MacOS/NewletFinder"
APP_ID = "local.superright"
EXTENSION_ID = "local.superright.finder-extension"
EXPECTED_ENTITLEMENTS = {
    "com.apple.security.app-sandbox": True,
    "com.apple.security.temporary-exception.shared-preference.read-only": [APP_ID],
}
CODESIGN = "/usr/bin/codesign"
PLUGINKIT = "/usr/bin/pluginkit"
LSREGISTER = Path("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister")


def run(*arguments):
    result = subprocess.run(arguments, capture_output=True, check=False)
    if result.returncode:
        detail = result.stderr.decode(errors="replace").strip()
        raise OSError(f"{Path(arguments[0]).name} 执行失败（{result.returncode}）。{detail}")
    return result.stdout


def owned_directory(directory):
    info = directory.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o022:
        raise OSError(f"目录不是由当前账户独占写入的普通目录：{directory}")


def lock_operations():
    APPLICATIONS.mkdir(mode=0o755, exist_ok=True)
    owned_directory(APPLICATIONS)
    descriptor = os.open(
        APPLICATIONS / ".SuperRight.install.lock",
        os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, 0o600,
    )
    try:
        info = os.fstat(descriptor)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_nlink != 1 or info.st_mode & 0o077:
            raise OSError("安装锁权限不安全。")
        fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return descriptor
    except BaseException:
        os.close(descriptor)
        raise


def verify_bundle(app):
    for directory in [app, app / "Contents", app / EXTENSION.parent, app / EXTENSION, app / EXTENSION / "Contents"]:
        if directory.is_symlink() or not directory.is_dir():
            raise OSError("请选择结构完整的 Newlet.app 应用包。")
    host_info = app / "Contents/Info.plist"
    extension_info = app / EXTENSION / "Contents/Info.plist"
    for item in [host_info, extension_info]:
        if not stat.S_ISREG(item.lstat().st_mode):
            raise OSError("应用的属性列表不是普通文件。")
    run(CODESIGN, "--verify", "--strict", "--deep", app)
    with host_info.open("rb") as file:
        host = plistlib.load(file)
    with extension_info.open("rb") as file:
        extension = plistlib.load(file)
    version = host.get("CFBundleShortVersionString")
    if (
        host.get("CFBundleIdentifier") != APP_ID
        or host.get("CFBundleExecutable") != "Newlet"
        or extension.get("CFBundleIdentifier") != EXTENSION_ID
        or extension.get("CFBundleExecutable") != "NewletFinder"
        or extension.get("NSExtension", {}).get("NSExtensionPointIdentifier") != "com.apple.FinderSync"
        or not isinstance(version, str)
        or not version
        or version != extension.get("CFBundleShortVersionString")
    ):
        raise OSError("应用与访达扩展的标识或版本不匹配。")
    for bundle, expected in [(app, {}), (app / EXTENSION, EXPECTED_ENTITLEMENTS)]:
        xml = run(CODESIGN, "--display", "--entitlements", "-", "--xml", bundle)
        if (plistlib.loads(xml) if xml else {}) != expected:
            raise OSError("应用的签名权限与 Newlet 安全范围不符。")
    return version


def matching_processes(executable):
    expected = str(INSTALLED / executable)
    output = run("/bin/ps", "-ax", "-o", "pid=,uid=,comm=").decode(errors="replace")
    uid = str(os.getuid())
    pids = []
    for line in output.splitlines():
        fields = line.split(maxsplit=2)
        if len(fields) == 3 and fields[1:] == [uid, expected]:
            pids.append(int(fields[0]))
    return pids


def require_host_closed():
    if matching_processes(HOST_EXECUTABLE):
        raise OSError("请退出 Newlet 后再运行此命令。")


def stop_old_extensions(processes):
    for pid in set(processes).intersection(matching_processes(EXTENSION_EXECUTABLE)):
        try:
            os.kill(pid, 15)
        except ProcessLookupError:
            pass


def registration(version=None):
    wanted = f"{EXTENSION_ID}({version})" if version else f"{EXTENSION_ID}("
    listing = run(PLUGINKIT, "-m", "-A", "-D", "-vv", "-i", EXTENSION_ID).decode(errors="replace")
    match = ""
    for line in listing.splitlines():
        value = line.strip()
        if value.startswith("Path = "):
            if wanted in match and value.removeprefix("Path = ") == str(INSTALLED / EXTENSION):
                return match
        elif EXTENSION_ID in value and "(" in value:
            match = value
    return None


def register(version, previous=None):
    for retry in [False, True]:
        if retry:
            run(PLUGINKIT, "-r", INSTALLED / EXTENSION)
        if LSREGISTER.is_file():
            run(LSREGISTER, "-f", INSTALLED)
        run(PLUGINKIT, "-a", INSTALLED / EXTENSION)
        for _ in range(10):
            state = registration(version)
            if state:
                if previous and previous[0] in "+-" and state[0] != previous[0]:
                    election = "use" if previous[0] == "+" else "ignore"
                    run(PLUGINKIT, "-e", election, "-i", EXTENSION_ID)
                return registration(version) or state
            time.sleep(0.25)
    raise OSError("macOS 尚未确认已安装路径上的访达扩展。")


def archive_folder(prefix):
    root = APPLICATIONS / ".SuperRight-backups"
    root.mkdir(mode=0o700, exist_ok=True)
    owned_directory(root)
    if root.stat().st_mode & 0o077:
        raise OSError("Newlet 回退目录必须仅当前账户可访问。")
    return Path(tempfile.mkdtemp(prefix=prefix, dir=root))


def exchange(first, second):
    # Darwin renamex_np(2) 的 RENAME_SWAP 在同卷内原子交换两个目录。
    function = ctypes.CDLL(None, use_errno=True).renamex_np
    function.argtypes = (ctypes.c_char_p, ctypes.c_char_p, ctypes.c_uint)
    function.restype = ctypes.c_int
    if function(os.fsencode(first), os.fsencode(second), 0x00000002):
        code = ctypes.get_errno()
        raise OSError(code, "应用包原子交换失败：" + os.strerror(code))


def install(source):
    version = verify_bundle(source)
    previous_app = APPLICATIONS / "SuperRight.app"
    if previous_app.exists() or previous_app.is_symlink():
        raise OSError("请先用旧版卸载脚本移走 SuperRight.app，再安装 Newlet。旧版卸载会保留模板和设置。")
    had_install = INSTALLED.exists() or INSTALLED.is_symlink()
    old_version = None
    previous_election = None
    if had_install:
        owned_directory(INSTALLED)
        old_version = verify_bundle(INSTALLED)
        previous_election = registration(old_version)
        if source.samefile(INSTALLED):
            raise OSError("请选择安装目录以外已验签的应用包。")
    require_host_closed()
    old_processes = matching_processes(EXTENSION_EXECUTABLE)
    stage = archive_folder("install-") / "Newlet.app"
    run("/usr/bin/ditto", source, stage)
    if verify_bundle(stage) != version:
        raise OSError("暂存应用的版本不匹配。")
    require_host_closed()
    if had_install:
        exchange(INSTALLED, stage)
    else:
        stage.rename(INSTALLED)
    try:
        stop_old_extensions(old_processes)
        state = register(version, previous_election)
    except BaseException:
        if had_install:
            exchange(INSTALLED, stage)
            register(old_version, previous_election)
        else:
            INSTALLED.rename(stage)
            run(PLUGINKIT, "-r", INSTALLED / EXTENSION)
        raise
    print(f"已安装 Newlet {version}：{INSTALLED}")
    if had_install:
        print(f"前一版本可用于回退：{stage}")
    else:
        stage.parent.rmdir()
    print(f"访达扩展状态：{state}")
    if not state.startswith("+"):
        print("打开 Newlet，在「通用」中选择「管理访达扩展」检查是否已启用。")


def uninstall():
    if not INSTALLED.exists() and not INSTALLED.is_symlink():
        print("当前账户的固定路径上没有 Newlet。")
        return
    owned_directory(INSTALLED)
    version = verify_bundle(INSTALLED)
    require_host_closed()
    old_processes = matching_processes(EXTENSION_EXECUTABLE)
    previous_election = registration(version)
    archive = archive_folder("uninstall-") / "Newlet.app"
    run(PLUGINKIT, "-r", INSTALLED / EXTENSION)
    try:
        if LSREGISTER.is_file():
            run(LSREGISTER, "-u", INSTALLED)
        INSTALLED.rename(archive)
        stop_old_extensions(old_processes)
        for _ in range(10):
            if not registration():
                break
            time.sleep(0.25)
        else:
            raise OSError("系统仍在报告固定路径上的扩展。")
    except BaseException:
        if archive.exists():
            archive.rename(INSTALLED)
        register(version, previous_election)
        raise
    print(f"已卸载 Newlet {version}。可恢复副本：{archive}")
    print("模板库位于 ~/Library/Application Support/SuperRight/Templates，可在访达中管理。")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest="action", required=True)
    actions.add_parser("install").add_argument("app", type=Path)
    actions.add_parser("uninstall")
    arguments = parser.parse_args()
    if sys.platform != "darwin" or os.geteuid() == 0 or os.geteuid() != os.getuid():
        parser.exit(1, "请以本机普通 macOS 账户运行，直接使用当前登录账户。\n")
    try:
        descriptor = lock_operations()
        try:
            if arguments.action == "install":
                install(arguments.app.absolute())
            else:
                uninstall()
        finally:
            os.close(descriptor)
    except (OSError, ValueError, plistlib.InvalidFileException) as error:
        parser.exit(1, f"Newlet：{error}\n")


if __name__ == "__main__":
    main()
