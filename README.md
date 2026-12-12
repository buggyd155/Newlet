<div align="center">
  <img src="docs/images/newlet-icon.png" width="96" height="96" alt="Newlet 的蓝白鼠标图标">
  <h1>Newlet · 新建一下</h1>
  <p><strong>在 Mac 访达里，右键新建文件。</strong></p>
  <p>免费开源 · 完全离线 · Apple 芯片 Mac</p>
  <p>
    <a href="https://github.com/buggyd155/Newlet/releases"><strong>下载 Newlet</strong></a>
    &nbsp;·&nbsp;
    <a href="#安装">安装指南</a>
    &nbsp;·&nbsp;
    <a href="README.en.md">English</a>
  </p>
</div>

<p align="center">
  <a href="docs/images/newlet-context-menu.png"><img src="docs/images/newlet-context-menu.png" width="760" alt="完整访达窗口，右键菜单已展开「新建文件」及支持的格式"></a>
  <br>
  <sub>在访达空白处右键，展开「新建文件」。</sub>
</p>

## 右键，新建

在本地文件夹空白处右键，打开「新建文件」，选一个格式。文件就在当前文件夹里，同名时会自动加编号。

- **办公文件**　直接新建 Word、Excel、PowerPoint。创建时无需安装 Office，编辑时用你平时用的兼容应用。
- **文本与模板**　内置 TXT 和 Markdown。常用文件可导入「模板管理」，以后每次新建就是一份带原有内容的副本。
- **顺手操作**　也可以从访达工具栏新建，或通过右键复制当前文件夹及选中项目的完整路径。

<p align="center">
  <a href="docs/images/newlet-toolbar-light.png"><img src="docs/images/newlet-toolbar-light.png" width="760" alt="访达右上角的蓝白鼠标按钮已展开，左侧列表展示已创建的示例文件"></a>
  <br>
  <sub>点击右上角的蓝白鼠标按钮，也能在当前文件夹新建文件。</sub>
</p>

## 安装

1. 在 [GitHub Releases](https://github.com/buggyd155/Newlet/releases) 下载 `Newlet.dmg`。
2. 双击打开，把 `Newlet.app` 拖到「应用程序」，然后打开 Newlet。
3. 在「通用」里点击「管理访达扩展」，确认 Newlet 的扩展已启用。

<p align="center">
  <a href="docs/images/newlet-settings.png"><img src="docs/images/newlet-settings.png" width="640" alt="完整的 Newlet 通用设置窗口，显示访达扩展已启用"></a>
  <br>
  <sub>打开「通用」，在这里检查访达扩展的状态。</sub>
</p>

> [!NOTE]
> 目前的公开预览版采用本地签名，尚未获得 Apple 公证。macOS 首次打开时可能需要额外确认。请从本项目的发布页下载并核对随包提供的 SHA-256，或在本机从源码构建。当前已在一台 Apple 芯片 Mac 上实测。[Apple 的应用打开说明](https://support.apple.com/zh-cn/102445)

## 使用小贴士

- **找不到工具栏按钮？** 在访达选择「显示 → 自定义工具栏」，把「Newlet 新建文件」拖进去。窗口较窄时，按钮可能折叠在右侧的双箭头里。
- **想把固定内容带进新文件？** 在 Newlet 的「模板管理」里导入一份现成文件，再从「新建文件」菜单选用它。
- **iCloud 云盘里看不到新建入口？** 本机实测中，访达没有把 iCloud 云盘的当前目录提供给扩展。可以先在本地文件夹创建，再移到 iCloud 云盘。

<p align="center">
  <a href="docs/images/newlet-templates.png"><img src="docs/images/newlet-templates.png" width="640" alt="完整的 Newlet 模板管理窗口，显示导入入口和已启用的示例模板"></a>
  <br>
  <sub>在「模板管理」导入常用文件，之后在访达里直接新建副本。</sub>
</p>

<details>
<summary><strong>从源码构建和卸载</strong></summary>

安装 macOS Command Line Tools 后，在源码目录运行以下命令。

```sh
./scripts/test.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/newlet-build.XXXXXX")
./scripts/build.sh "$work"
codesign --verify --strict --deep "$work/Newlet.app"
./scripts/install.sh "$work/Newlet.app"
```

安装脚本将 Newlet 放在当前用户的「应用程序」文件夹，并注册访达扩展。运行 `./scripts/uninstall.sh` 可卸载应用，已导入的模板会保留。

</details>

## 关于项目

Newlet 起于一个日常需求。打开文件夹后，想直接在这里新建一份办公文件。项目由 [buggyd155](https://github.com/buggyd155) 发起和维护，使用 Codex 辅助开发。

遇到问题或有使用建议，欢迎提交 [GitHub Issue](https://github.com/buggyd155/Newlet/issues)。反馈问题时请附上系统版本、Newlet 版本和复现步骤，示例文件和路径可以用测试数据。

项目按 [MIT 许可证](LICENSE) 发布，基于 nikgrbn 的 [Finder Menu 1.5.6](https://github.com/nikgrbn/finder-menu/tree/3276924ec50b7e97908bf30992576352386fa75e)，保留上游版权声明。
