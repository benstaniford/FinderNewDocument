import AppKit
import FinderSync
import os

private let log = Logger(subsystem: "FinderNewDocument", category: "extension")

/// Logs to the unified log and appends to ~/Library/Logs/NewDocument.log
/// (startup, files created, failures), which is easier to find than Console.
private func trace(_ message: String) {
    log.notice("\(message, privacy: .public)")
    let url = TemplateStore.realHome.appendingPathComponent("Library/Logs/NewDocument.log")
    let line = "\(Date()) \(message)\n"
    if let handle = try? FileHandle(forWritingTo: url) {
        handle.seekToEndOfFile()
        handle.write(Data(line.utf8))
        try? handle.close()
    } else {
        try? Data(line.utf8).write(to: url)
    }
}

/// Adds a "New Document ▸" submenu to Finder's right-click menu (window
/// background, or a single selected folder) and to an optional toolbar button.
@objc(FinderSync)
final class FinderSync: FIFinderSync {
    /// Templates shown in the last menu. Finder sends back only the clicked
    /// item's tag, so the action looks the template up here.
    private var menuTemplates: [Template] = []
    /// Folder the last menu was opened for.
    private var menuTarget: URL?

    override init() {
        super.init()
        updateMonitoredFolders()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            center.addObserver(self, selector: #selector(volumesChanged), name: name, object: nil)
        }
        trace("Extension started; watching \(FIFinderSyncController.default().directoryURLs.map(\.path).sorted())")
    }

    @objc private func volumesChanged(_ note: Notification) {
        updateMonitoredFolders()
    }

    /// Watch the whole disk plus every mounted volume, so the menu shows up everywhere.
    private func updateMonitoredFolders() {
        var urls: Set<URL> = [URL(fileURLWithPath: "/")]
        let volumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
        urls.formUnion(volumes)
        // Cloud folders (OneDrive, iCloud Drive, Dropbox…) are File Provider
        // domains; name them explicitly in case "/" alone doesn't reach them.
        let cloud = TemplateStore.realHome.appendingPathComponent("Library/CloudStorage", isDirectory: true)
        let cloudFolders = (try? FileManager.default.contentsOfDirectory(
            at: cloud, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        urls.formUnion(cloudFolders)
        FIFinderSyncController.default().directoryURLs = urls
    }

    // MARK: Toolbar button

    override var toolbarItemName: String { "New Document" }
    override var toolbarItemToolTip: String { "Create a new document in this folder" }
    override var toolbarItemImage: NSImage {
        NSImage(systemSymbolName: "doc.badge.plus", accessibilityDescription: "New Document")
            ?? NSImage(named: NSImage.addTemplateName)!
    }

    // MARK: Menu

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        let controller = FIFinderSyncController.default()

        switch menuKind {
        case .contextualMenuForContainer, .toolbarItemMenu:
            menuTarget = controller.targetedURL()
        case .contextualMenuForItems:
            // Only offer it when exactly one real folder (not a package) is selected.
            guard let selected = controller.selectedItemURLs(), selected.count == 1,
                  isPlainFolder(selected[0]) else { return nil }
            menuTarget = selected[0]
        default:
            return nil
        }
        // Inside cloud (File Provider) folders such as OneDrive, Finder doesn't
        // say which folder the toolbar menu is for. Offer the menu anyway and
        // ask Finder for its front window when an item is chosen.
        guard menuTarget != nil || menuKind == .toolbarItemMenu else { return nil }

        menuTemplates = TemplateStore.load()
        let items = NSMenu(title: "New Document")
        for (index, template) in menuTemplates.enumerated() {
            let item = NSMenuItem(title: template.title, action: #selector(createDocument(_:)), keyEquivalent: "")
            item.tag = index
            item.image = template.icon
            items.addItem(item)
        }
        if !menuTemplates.isEmpty { items.addItem(.separator()) }
        items.addItem(NSMenuItem(title: "Open Templates Folder", action: #selector(openTemplatesFolder(_:)), keyEquivalent: ""))

        if menuKind == .toolbarItemMenu { return items }

        let menu = NSMenu(title: "")
        let parent = NSMenuItem(title: "New Document", action: nil, keyEquivalent: "")
        parent.image = toolbarItemImage
        parent.submenu = items
        menu.addItem(parent)
        return menu
    }

    private func isPlainFolder(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return values?.isDirectory == true && values?.isPackage != true
    }

    // MARK: Actions

    @objc private func createDocument(_ sender: NSMenuItem) {
        guard menuTemplates.indices.contains(sender.tag) else { return }
        let template = menuTemplates[sender.tag]
        guard let folder = menuTarget else {
            // Cloud folder via the toolbar: Finder didn't say where we are, and
            // the sandbox blocks asking it, so let the host app do it.
            trace("No target folder; handing \(template.title) to the host app")
            NSWorkspace.shared.open(HostRequest.create(template: template.url).url)
            return
        }
        do {
            let url = try TemplateStore.createDocument(from: template, in: folder)
            trace("Created \(url.path)")
            // Select it so the user can press Return to rename, as on Windows.
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            trace("Could not create \(template.title) in \(folder.path): \(error.localizedDescription)")
            showError("Couldn’t create “\(template.newFileName(number: 1))” in “\(folder.lastPathComponent)”.",
                      detail: error.localizedDescription)
        }
    }

    @objc private func openTemplatesFolder(_ sender: NSMenuItem) {
        do {
            try TemplateStore.seedUserFolder()
            NSWorkspace.shared.open(TemplateStore.userFolder)
        } catch {
            showError("Couldn’t open the templates folder.", detail: error.localizedDescription)
        }
    }

    /// Extensions can't reliably show a modal alert (it can end up hidden and
    /// hang the extension), so the host app shows it.
    private func showError(_ message: String, detail: String) {
        NSWorkspace.shared.open(HostRequest.error(message: message, detail: detail).url)
    }
}
