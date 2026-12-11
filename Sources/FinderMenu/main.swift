import Cocoa
import os
import Security

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "local.superright", category: "creation")
    private var receivedRequest = false
    private var settingsWindow: SettingsWindowController?
    private var quitWork: DispatchWorkItem?
    private var activeCreations = 0
    private let library = TemplateLibrary(
        applicationSupport: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0],
        publishMenu: TemplateMenuPreferences.publish
    )

    func applicationWillFinishLaunching(_ notification: Notification) {
        let mainMenu = NSMenu()
        let applicationMenu = NSMenu()
        let preferences = applicationMenu.addItem(withTitle: "设置…", action: #selector(showSettings), keyEquivalent: ",")
        preferences.target = self
        applicationMenu.addItem(.separator())
        applicationMenu.addItem(withTitle: "退出 Newlet", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let item = mainMenu.addItem(withTitle: "Newlet", action: nil, keyEquivalent: "")
        item.submenu = applicationMenu

        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        mainMenu.addItem(withTitle: "编辑", action: nil, keyEquivalent: "").submenu = editMenu

        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        mainMenu.addItem(withTitle: "窗口", action: nil, keyEquivalent: "").submenu = windowMenu
        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, !self.receivedRequest else { return }
            self.showSettings()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        receivedRequest = true
        quitWork?.cancel()
        guard sentByOurExtension() else {
            logger.notice("拒绝来源未通过验证的请求")
            finish()
            return
        }
        guard Feature.newFile.isEnabled else { finish(); return }
        let initiatingFinder = foregroundFinderPID()
        for url in urls {
            guard let request = CreationRequest(url: url) else {
                logger.notice("拒绝无效的新建请求")
                continue
            }
            activeCreations += 1
            library.workQueue.async {
                let result = Result { try self.library.createFile(for: request) }
                DispatchQueue.main.async {
                    self.completeCreation(result, initiatingFinder: initiatingFinder)
                }
            }
        }
        finish()
    }

    private func foregroundFinderPID() -> pid_t? {
        let application = NSWorkspace.shared.frontmostApplication
        return application?.bundleIdentifier == "com.apple.finder" ? application?.processIdentifier : nil
    }

    private func completeCreation(_ result: Result<URL, Error>, initiatingFinder: pid_t?) {
        switch result {
        case .success(let created):
            if Feature.selectCreatedFile.isEnabled, let initiatingFinder, foregroundFinderPID() == initiatingFinder {
                NSWorkspace.shared.activateFileViewerSelecting([created])
            }
            logger.notice("已创建模板文件")
        case .failure(let error):
            logger.error("创建失败")
            showError(error)
        }
        activeCreations -= 1
        finish()
    }

    private func finish() {
        guard settingsWindow == nil, activeCreations == 0 else { return }
        quitWork?.cancel()
        let work = DispatchWorkItem { NSApp.terminate(nil) }
        quitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func showError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "无法新建文件"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "好")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc private func showSettings() {
        quitWork?.cancel()
        if settingsWindow == nil {
            NSApp.setActivationPolicy(.regular)
            let controller = SettingsWindowController(library: library)
            controller.onClose = { [weak self] in
                self?.settingsWindow = nil
                self?.finish()
            }
            settingsWindow = controller
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.showWindow(nil)
    }

    // The audit token is available only while processing the system-delivered Apple Event.
    private func sentByOurExtension() -> Bool {
        guard let token = NSAppleEventManager.shared().currentAppleEvent?
                  .attributeDescriptor(forKeyword: AEKeyword(keySenderAuditTokenAttr))?.data,
              let ext = Bundle.main.builtInPlugInsURL?.appendingPathComponent("NewletFinder.appex")
        else { return false }
        var sender: SecCode?, bundled: SecStaticCode?, info: CFDictionary?, requirement: SecRequirement?
        guard SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributeAudit: token] as CFDictionary, [], &sender) == errSecSuccess,
              let sender,
              SecStaticCodeCreateWithPath(ext as CFURL, [], &bundled) == errSecSuccess,
              let bundled,
              SecStaticCodeCheckValidity(bundled, [], nil) == errSecSuccess,
              SecCodeCopySigningInformation(bundled, [], &info) == errSecSuccess,
              let cdhash = (info as? [String: Any])?[kSecCodeInfoUnique as String] as? Data,
              SecRequirementCreateWithString("cdhash H\"\(cdhash.map { String(format: "%02x", $0) }.joined())\"" as CFString,
                                             [], &requirement) == errSecSuccess
        else { return false }
        return SecCodeCheckValidity(sender, [], requirement) == errSecSuccess
    }

}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
