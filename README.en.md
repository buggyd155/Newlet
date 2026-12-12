<div align="center">
  <img src="docs/images/newlet-icon.png" width="96" height="96" alt="Newlet’s blue and white mouse icon">
  <h1>Newlet</h1>
  <p><strong>Create files from Finder’s right-click menu.</strong></p>
  <p>Free and open source · Works offline · Apple silicon</p>
  <p>
    <a href="https://github.com/buggyd155/Newlet/releases"><strong>Download Newlet</strong></a>
    &nbsp;·&nbsp;
    <a href="#install">Installation guide</a>
    &nbsp;·&nbsp;
    <a href="README.md">简体中文</a>
  </p>
</div>

<p align="center">
  <a href="docs/images/newlet-context-menu.png"><img src="docs/images/newlet-context-menu.png" width="760" alt="Full Finder window with the New File submenu and supported formats"></a>
  <br>
  <sub>Right-click an empty area in Finder and open New File. The app interface is in Simplified Chinese.</sub>
</p>

## Create a file

Right-click an empty area in a local Finder folder, choose **新建文件** (New File), and pick a format. Newlet creates the file right there and numbers duplicate names.

- **Office documents**　Create Word, Excel, and PowerPoint files without installing Office. Use a compatible app to open and edit them.
- **Text and templates**　Create plain text and Markdown files, or import a file as a template to create fresh copies of its contents.
- **Finder shortcuts**　Create files from the toolbar, or copy the full paths of the current folder and selected items from the context menu.

<p align="center">
  <a href="docs/images/newlet-toolbar-light.png"><img src="docs/images/newlet-toolbar-light.png" width="760" alt="Newlet’s blue and white mouse button opens the file menu beside a list of example files"></a>
  <br>
  <sub>Click the blue and white mouse button in the toolbar to create a file in the current folder.</sub>
</p>

## Install

1. Download `Newlet.dmg` from [GitHub Releases](https://github.com/buggyd155/Newlet/releases).
2. Open the disk image, drag `Newlet.app` to Applications, then open Newlet.
3. Under **通用** (General), click **管理访达扩展** (Manage Finder Extension) and confirm the extension is enabled.

<p align="center">
  <a href="docs/images/newlet-settings.png"><img src="docs/images/newlet-settings.png" width="640" alt="Full Newlet General settings window showing the Finder extension is enabled"></a>
  <br>
  <sub>Check the Finder extension status in General settings.</sub>
</p>

> [!NOTE]
> The public preview uses a local signature and has yet to be notarized by Apple. macOS may ask for additional confirmation when you first open it. Download from this repository’s release page and verify the published SHA-256 checksums, or build it on your Mac. This version has been tested on one Apple silicon Mac. [Apple’s guidance on opening apps](https://support.apple.com/en-us/102445)

## Tips

- **Missing the toolbar button?** In Finder, choose **View → Customize Toolbar** and drag in **Newlet 新建文件**. In a narrow window, it may appear in the toolbar overflow menu.
- **Want starter content in every new file?** Import a file from **模板管理** (Template Management), then choose that template from the New File menu.
- **Missing the menu in iCloud Drive?** On the tested Mac, Finder did not supply the iCloud Drive folder to the extension. Create the file in a local folder, then move it to iCloud Drive.

<p align="center">
  <a href="docs/images/newlet-templates.png"><img src="docs/images/newlet-templates.png" width="640" alt="Full Newlet Template Management window showing the import control and enabled example templates"></a>
  <br>
  <sub>Import frequently used files in Template Management, then create copies from Finder.</sub>
</p>

<details>
<summary><strong>Build from source and uninstall</strong></summary>

With macOS Command Line Tools installed, run the following from the source directory.

```sh
./scripts/test.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/newlet-build.XXXXXX")
./scripts/build.sh "$work"
codesign --verify --strict --deep "$work/Newlet.app"
./scripts/install.sh "$work/Newlet.app"
```

The install script places Newlet in your user Applications folder and registers its Finder extension. Run `./scripts/uninstall.sh` to uninstall and keep your imported templates.

</details>

## About the project

Newlet grew out of a simple need: open a folder and create an office document right there. It is maintained by [buggyd155](https://github.com/buggyd155) and developed with assistance from Codex.

Questions and suggestions are welcome in [GitHub Issues](https://github.com/buggyd155/Newlet/issues). For a bug report, include your macOS version, Newlet version, and steps to reproduce the issue. Sample files and paths are enough.

Newlet is released under the [MIT License](LICENSE). It is based on [Finder Menu 1.5.6](https://github.com/nikgrbn/finder-menu/tree/3276924ec50b7e97908bf30992576352386fa75e) by nikgrbn and preserves the upstream copyright notice.
