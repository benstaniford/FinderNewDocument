import AppKit
import UniformTypeIdentifiers

/// A file that can be used as the starting point for a new document.
/// "Word Document.docx" becomes the menu item "Word Document", which creates
/// "New Word Document.docx".
struct Template {
    let url: URL

    var title: String { url.deletingPathExtension().lastPathComponent }
    var fileExtension: String { url.pathExtension }

    var icon: NSImage {
        let type = UTType(filenameExtension: fileExtension) ?? .data
        let image = NSWorkspace.shared.icon(for: type)
        image.size = NSSize(width: 16, height: 16)
        return image
    }

    func newFileName(number: Int) -> String {
        var name = "New \(title)"
        if number > 1 { name += " \(number)" }
        return fileExtension.isEmpty ? name : "\(name).\(fileExtension)"
    }
}

enum TemplateStore {
    /// File name of the extension bundle inside the host app's PlugIns folder.
    static let extensionBundleName = "NewDocumentExtension.appex"

    /// The real home folder. In the sandboxed extension, `NSHomeDirectory()`
    /// points inside the container, so ask the password database instead.
    static var realHome: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    /// The user's templates folder: the Mac equivalent of Windows' ShellNew.
    static var userFolder: URL {
        realHome.appendingPathComponent("Library/Application Support/NewDocument/Templates", isDirectory: true)
    }

    /// The templates shipped inside the extension bundle.
    static var builtInFolder: URL? {
        let bundle = Bundle.main
        if bundle.bundleURL.pathExtension == "appex" {
            return bundle.resourceURL?.appendingPathComponent("Templates", isDirectory: true)
        }
        // Host app: look inside the embedded extension.
        return bundle.builtInPlugInsURL?
            .appendingPathComponent(extensionBundleName)
            .appendingPathComponent("Contents/Resources/Templates", isDirectory: true)
    }

    /// The templates to offer, sorted by title. Uses the user's folder, or the
    /// built-in set if that folder is missing or empty.
    static func load() -> [Template] {
        let user = templates(in: userFolder)
        if !user.isEmpty { return user }
        return builtInFolder.map(templates(in:)) ?? []
    }

    private static func templates(in folder: URL) -> [Template] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        return urls
            .map(Template.init(url:))
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// Copies the built-in templates into the user's folder, keeping any file
    /// that is already there. Returns the number of files copied.
    @discardableResult
    static func seedUserFolder() throws -> Int {
        let fm = FileManager.default
        try fm.createDirectory(at: userFolder, withIntermediateDirectories: true)
        guard let builtIn = builtInFolder else { return 0 }
        var copied = 0
        for template in templates(in: builtIn) {
            let dest = userFolder.appendingPathComponent(template.url.lastPathComponent)
            if !fm.fileExists(atPath: dest.path) {
                try fm.copyItem(at: template.url, to: dest)
                copied += 1
            }
        }
        return copied
    }

    /// Creates a new document from `template` inside `folder`, picking the
    /// first free name ("New Text Document.txt", "New Text Document 2.txt", ...).
    static func createDocument(from template: Template, in folder: URL) throws -> URL {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        fm.fileExists(atPath: template.url.path, isDirectory: &isDir)

        for number in 1... {
            let dest = folder.appendingPathComponent(template.newFileName(number: number))
            if fm.fileExists(atPath: dest.path) { continue }
            do {
                if isDir.boolValue {
                    // Package documents (e.g. .pages bundles) are folders.
                    try fm.copyItem(at: template.url, to: dest)
                    let now = Date()
                    try? fm.setAttributes([.creationDate: now, .modificationDate: now], ofItemAtPath: dest.path)
                } else {
                    // Write fresh bytes so the new file gets its own dates and no
                    // leftover extended attributes; fail if the name was taken meanwhile.
                    let data = try Data(contentsOf: template.url)
                    try data.write(to: dest, options: .withoutOverwriting)
                }
                return dest
            } catch CocoaError.fileWriteFileExists {
                continue
            }
        }
        fatalError("unreachable")
    }
}
