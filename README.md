# Newlet · 新建一下

[English](README.en.md)

在访达的文件夹空白处右键，直接新建 Word、Excel、PowerPoint、TXT 或 Markdown。也可以把常用文件导入模板库，以后从菜单创建内容相同的副本。

应用面向 Apple 芯片 Mac，完全离线运行。生成内置的办公文件无需安装 Office。打开和编辑文件时，使用你平时用的兼容应用。

## 下载和安装

在 [GitHub Releases](https://github.com/buggyd155/Newlet/releases) 下载 `Newlet.dmg`，双击打开，把 `Newlet.app` 拖到「应用程序」文件夹。打开 App，在「通用」里点「管理访达扩展」，确认扩展已启用。

发行包使用本地签名，尚未获得 Apple 公证。首次打开时，macOS 可能要求额外确认。请从本项目的发布页下载，核对校验值，再按 Apple 的说明处理提示。也可以按下文在自己的 Mac 上从源码构建。当前版本已在一台 Apple 芯片 Mac 上实测，其他机型和系统版本仍待验证。[Apple 的应用打开说明](https://support.apple.com/zh-cn/102445)

## 使用

- **新建文件**　进入普通本地文件夹，在空白处右键，选「新建文件」及所需格式。同名文件会自动编号。
- **用自己的模板**　打开 App 的「模板管理」，点「导入文件…」或拖入一个文件。以后从右键菜单选择这个模板，就能生成一份内容相同的副本。
- **从工具栏新建**　点击访达工具栏上的按钮。窗口较窄时，可以在右侧双箭头的「更多工具栏项」里找到它。
- **复制路径**　在文件夹空白处右键，可复制当前文件夹路径。选择多个项目后可一次复制各自的完整路径。

本机测试中，iCloud 云盘未提供右键入口，工具栏也取不到当前目录。可以先在本地文件夹新建，再移到 iCloud 云盘。

## 从源码构建

使用 macOS Command Line Tools，在解压后的源码目录运行以下命令。

```sh
./scripts/test.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/finder-build.XXXXXX")
./scripts/build.sh "$work"
codesign --verify --strict --deep "$work/Newlet.app"
./scripts/install.sh "$work/Newlet.app"
```

安装脚本将 App 放在当前用户的「应用程序」文件夹，并注册访达扩展。打开 App 后可以在「通用」中查看扩展状态。需要卸载时可运行 `./scripts/uninstall.sh`。卸载会保留已导入的模板。此前安装过 SuperRight 的用户，请先用旧版的卸载脚本移走旧 App，再安装 Newlet。旧版模板和设置在这次改名中继续可用。

## 反馈与许可证

如遇到问题，请在 [GitHub Issues](https://github.com/buggyd155/Newlet/issues) 留下 macOS 版本、应用版本和复现步骤。路径、文件名等个人信息可以用测试数据替代。

项目按 [MIT 许可证](LICENSE) 发布。基于 nikgrbn 的 Finder Menu 1.5.6，保留上游版权声明。项目使用 Codex 辅助开发。[上游固定提交](https://github.com/nikgrbn/finder-menu/tree/3276924ec50b7e97908bf30992576352386fa75e)
