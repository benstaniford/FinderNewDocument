import AppKit
import FinderSync

/// The host app carries the Finder extension. Opened by the user, it seeds the
/// templates folder and shows whether the extension is switched on. Opened by
/// the extension (an `x-newdocument:` URL), it does that one job, windowless,
/// and quits.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private let status = NSTextField(labelWithString: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        do { try TemplateStore.seedUserFolder() } catch {
            NSLog("Seeding templates failed: \(error)")
        }
        buildMenu()
        // Launched to handle a URL from the extension: stay out of the way.
        let launchedByUser = notification.userInfo?[NSApplication.launchIsDefaultUserInfoKey] as? Bool ?? true
        if launchedByUser {
            buildWindow()
            refreshStatus()
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    // MARK: Requests from the extension

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            switch HostRequest(url: url) {
            case .create(let template)?: create(from: Template(url: template))
            case .error(let message, let detail)?: showAlert(message, detail: detail)
            case nil: NSLog("Ignoring unknown URL \(url)")
            }
        }
        if window == nil { NSApp.terminate(nil) }
    }

    private func create(from template: Template) {
        guard let folder = frontFinderFolder() else {
            showAlert("Couldn’t tell which folder to create “\(template.newFileName(number: 1))” in.",
                      detail: "Allow “New Document” to control Finder in System Settings › Privacy & Security › Automation, or right-click inside the folder instead.")
            return
        }
        do {
            let url = try TemplateStore.createDocument(from: template, in: folder)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            showAlert("Couldn’t create “\(template.newFileName(number: 1))” in “\(folder.lastPathComponent)”.",
                      detail: error.localizedDescription)
        }
    }

    /// The folder in Finder's front window (or the Desktop if none is open).
    /// The first use shows macOS's "allow New Document to control Finder" prompt.
    private func frontFinderFolder() -> URL? {
        let source = """
            tell application "Finder"
                if (count of Finder windows) is 0 then return POSIX path of (desktop as alias)
                return POSIX path of (target of front Finder window as alias)
            end tell
            """
        var error: NSDictionary?
        guard let path = NSAppleScript(source: source)?.executeAndReturnError(&error).stringValue else {
            NSLog("Asking Finder for its front window failed: \(error ?? [:])")
            return nil
        }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    private func showAlert(_ message: String, detail: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.informativeText = detail
        alert.runModal()
    }

    func applicationDidBecomeActive(_ notification: Notification) { refreshStatus() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func refreshStatus() {
        if FIFinderSyncController.isExtensionEnabled {
            status.stringValue = "✅ The Finder extension is on. Right-click inside any Finder window and choose New Document."
        } else {
            status.stringValue = "⚠️ The Finder extension is off. Click “Extension Settings…” and switch on New Document."
        }
    }

    private func buildWindow() {
        let title = NSTextField(labelWithString: "New Document for Finder")
        title.font = .boldSystemFont(ofSize: 15)

        let info = NSTextField(wrappingLabelWithString:
            "Every file in the templates folder appears in Finder’s New Document menu. "
            + "Add, rename or delete files there to change the menu.")
        status.lineBreakMode = .byWordWrapping
        status.maximumNumberOfLines = 0
        status.preferredMaxLayoutWidth = 420
        info.preferredMaxLayoutWidth = 420

        let buttons = NSStackView(views: [
            NSButton(title: "Extension Settings…", target: self, action: #selector(openSettings)),
            NSButton(title: "Open Templates Folder", target: self, action: #selector(openTemplates)),
            NSButton(title: "Restore Default Templates", target: self, action: #selector(restoreTemplates)),
        ])
        buttons.spacing = 8

        let stack = NSStackView(views: [title, status, info, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)

        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.title = "New Document"
        window.contentView = stack
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
    }

    private func buildMenu() {
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit New Document", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let appItem = NSMenuItem()
        appItem.submenu = appMenu
        let main = NSMenu()
        main.addItem(appItem)
        NSApp.mainMenu = main
    }

    @objc private func openSettings() {
        FIFinderSyncController.showExtensionManagementInterface()
    }

    @objc private func openTemplates() {
        _ = try? TemplateStore.seedUserFolder()
        NSWorkspace.shared.open(TemplateStore.userFolder)
    }

    @objc private func restoreTemplates() {
        do {
            let n = try TemplateStore.seedUserFolder()
            let alert = NSAlert()
            alert.messageText = n == 0 ? "All the default templates are already there." : "Restored \(n) template(s)."
            alert.runModal()
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
