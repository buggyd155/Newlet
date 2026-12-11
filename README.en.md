# Newlet

[简体中文](README.md)

Create Word, Excel, PowerPoint, plain text, and Markdown files from Finder’s right-click menu. Import a file as a template to create a fresh copy of its contents whenever you need one.

The app runs offline on Apple silicon Macs. Creating the built-in office formats requires no Office installation. Use a compatible app to open and edit the new files. The interface is in Simplified Chinese.

## Install

Download `Newlet.dmg` from [GitHub Releases](https://github.com/buggyd155/Newlet/releases), open it, and drag `Newlet.app` into Applications. Open the app, then choose **通用** (General) → **管理访达扩展** (Manage Finder Extension) to check that the extension is enabled.

The release uses a local signature and has yet to be notarized by Apple. macOS may ask for additional confirmation before opening it. Download from this project’s release page, check the published checksum, and follow Apple’s instructions if prompted. You can also build from source. This version has been tested on one Apple silicon Mac. Other Mac and macOS configurations still need testing. [Apple’s guidance on opening apps](https://support.apple.com/en-us/102445)

## Use

- Right-click an empty area in a local Finder folder, select **新建文件** (New File), and choose a format. Existing files are kept and duplicate names are numbered.
- To use your own template, choose **模板管理** (Template Management) → **导入文件…** (Import File), or drag a file into the template list. Pick that template from the New File menu to create a copy.
- Use the Finder toolbar for the same formats. In a narrow Finder window, the button may appear in the toolbar overflow menu.
- Copy the current folder path or paths for selected items from the context menu.

On the tested Mac, Finder did not expose the current iCloud Drive folder to the extension. Create the file in a local folder first, then move it to iCloud Drive.

## Build from source

With macOS Command Line Tools installed, run the following from the extracted source directory.

```sh
./scripts/test.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/finder-build.XXXXXX")
./scripts/build.sh "$work"
codesign --verify --strict --deep "$work/Newlet.app"
./scripts/install.sh "$work/Newlet.app"
```

The install script places the app in your user Applications folder and registers its Finder extension. Use `./scripts/uninstall.sh` to uninstall. Your imported templates are kept. If you already installed SuperRight, use its original uninstall script before installing Newlet. Newlet can use the previous app’s templates and settings.

## Feedback and license

Open a [GitHub issue](https://github.com/buggyd155/Newlet/issues) with your macOS version, app version, and steps to reproduce the issue. Use sample files and paths when reporting a problem.

Distributed under the [MIT License](LICENSE), with the upstream copyright notice preserved. Based on Finder Menu 1.5.6 by nikgrbn. Developed with assistance from Codex. [Upstream commit](https://github.com/nikgrbn/finder-menu/tree/3276924ec50b7e97908bf30992576352386fa75e)
