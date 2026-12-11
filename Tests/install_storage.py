"""在临时目录验证安装脚本的文件事务，不改变系统扩展注册。"""

import importlib.util
from pathlib import Path
import sys
import tempfile
from unittest.mock import patch

sys.dont_write_bytecode = True
script = Path(__file__).resolve().parents[1] / "scripts" / "manage-app.py"
spec = importlib.util.spec_from_file_location("manage_app", script)
app = importlib.util.module_from_spec(spec)
spec.loader.exec_module(app)


def expect_error(action):
    try:
        action()
    except OSError:
        return
    raise AssertionError("应拒绝操作")


with tempfile.TemporaryDirectory(prefix="superright-install-test-") as path:
    root = Path(path)
    applications = root / "Applications"
    installed = applications / "Newlet.app"
    source = root / "Source.app"
    with patch.object(app, "APPLICATIONS", applications), patch.object(app, "INSTALLED", installed):
        descriptor = app.lock_operations()
        try:
            expect_error(app.lock_operations)
        finally:
            app.os.close(descriptor)

        source.mkdir()
        (source / "version").write_text("0.9.0")
        installed.mkdir()
        (installed / "version").write_text("0.4.0")

        app.exchange(source, installed)
        assert (installed / "version").read_text() == "0.9.0"
        assert (source / "version").read_text() == "0.4.0"
        app.exchange(source, installed)

        with (
            patch.object(app, "verify_bundle", side_effect=lambda bundle: (bundle / "version").read_text()),
            patch.object(app, "require_host_closed"),
            patch.object(app, "matching_processes", return_value=[]),
            patch.object(app, "registration", return_value="+ 已启用"),
            patch.object(app, "register", side_effect=[OSError("模拟注册失败"), "+ 已恢复"]) as register,
        ):
            previous_app = applications / "SuperRight.app"
            previous_app.mkdir()
            expect_error(lambda: app.install(source))
            assert previous_app.is_dir()
            assert not register.called
            previous_app.rmdir()

            expect_error(lambda: app.install(source))
            assert (installed / "version").read_text() == "0.4.0"
            assert (source / "version").read_text() == "0.9.0"
            assert [call.args for call in register.call_args_list] == [("0.9.0", "+ 已启用"), ("0.4.0", "+ 已启用")]

        other = root / "sentinel"
        other.mkdir()
        archive_root = applications / ".SuperRight-backups"
        archive_root.rename(applications / ".saved-backups")
        archive_root.symlink_to(other, target_is_directory=True)
        expect_error(lambda: app.archive_folder("uninstall-"))
        assert not list(other.iterdir())

print("通过  安装锁、旧版共存检查、原子交换、注册失败回退及回退目录符号链接防护")
