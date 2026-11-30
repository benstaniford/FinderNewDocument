# New Document for Finder

Adds a Windows-style **New Document ▸** submenu to Finder. Right-click the empty
background of any Finder window, or a folder, and choose a document type. The
extension creates `New Word Document.docx` (or `New Word Document 2.docx`, …)
there and selects it, so you can press Return to rename it.

Out of the box the menu offers Text, Markdown, Word, Excel and PowerPoint. **Any
file you drop into the templates folder becomes a menu item**, like Windows'
`ShellNew`:

```
~/Library/Application Support/NewDocument/Templates/
```

The menu item takes its name from the file name: `Invoice.numbers` appears as
"Invoice" and creates `New Invoice.numbers`. Delete or rename files there to
change the menu. The menu also has an "Open Templates Folder" item.

You can also add a **New Document** toolbar button: View › Customize Toolbar…
and drag it in. This is handy in List or Column view, where there's little
empty background to right-click.

### Cloud folders (OneDrive, iCloud Drive, Dropbox…)

Finder doesn't show third-party right-click items inside cloud-synced folders
(File Provider domains), so **use the toolbar button there**. In those folders
Finder doesn't tell the extension which folder is open either. Instead,
New Document.app quietly asks Finder for its front window. The first time,
macOS asks whether "New Document" may control Finder; click Allow. If you
click Don't Allow, you can change it later in System Settings › Privacy &
Security › Automation.

## Download a build

GitHub Actions builds every push for Apple Silicon, Intel and universal. Get
the zips from the run's *Artifacts* section, or from
[Releases](../../releases) for `v*` tags. The builds are ad-hoc signed, not
notarised, so clear the quarantine flag after unzipping:

```sh
xattr -dr com.apple.quarantine "New Document.app"
mv "New Document.app" ~/Applications/ && open ~/Applications/"New Document.app"
```

Then click *Extension Settings…* in the app and switch the extension on.

## Build and install

You only need the Xcode Command Line Tools. The full Xcode app and an Apple
Developer account are not required.

```sh
make install      # builds, copies to ~/Applications, registers + enables the extension
```

If the menu doesn't appear, open **New Document.app** and click
*Extension Settings…*, or check System Settings › General › Login Items &
Extensions. Other targets:

| Command          | What it does                                              |
|------------------|-----------------------------------------------------------|
| `make build`     | Build `build/New Document.app` (universal, ad-hoc signed)  |
| `make status`    | Show whether the extension is registered/enabled (`+`)    |
| `make reset`     | Re-register the extension and relaunch Finder             |
| `make uninstall` | Disable and remove the app                                |
| `make templates` | Regenerate the blank Office templates (Python, no Office) |

The extension logs startup, created files and errors to
`~/Library/Logs/NewDocument.log`.

Set `DEST=/Applications/New\ Document.app` to install somewhere else, or
`SIGN_ID="Developer ID Application: …"` to sign with a real certificate.

## Releasing

```sh
./scripts/make-release
```

The script bumps the patch number in `VERSION` (v0.0.1, v0.0.2, …), then
commits, tags and pushes. The tag triggers the GitHub Actions build, which
publishes the Apple Silicon, Intel and universal zips as a GitHub Release.
The working tree must be clean. For a minor or major bump, push a tag such
as `v0.1.0` yourself with a matching `VERSION` file; the next
`make-release` continues from there.

## How it works

- `FinderExtension/FinderSync.swift` is a Finder Sync extension
  (`FIFinderSync`) that watches `/` and every mounted volume, and provides the
  context and toolbar menus.
- `Shared/TemplateStore.swift` lists the templates, picks a free file name and
  copies the template. The host app compiles the same file too.
- `HostApp/main.swift` is a minimal app that carries the extension. It fills
  the templates folder on first launch and shows whether the extension is on.
  It also handles `x-newdocument:` URLs (`Shared/HostRequest.swift`) for the
  two jobs the extension can't do itself: showing an error alert, and asking
  Finder over Apple Events which folder is open.
- Finder Sync extensions must be sandboxed. This one has a temporary-exception
  entitlement so it can write into any folder you right-click. That's fine for
  a local build, but the Mac App Store wouldn't accept it.

## Licence

GPL-3.0. See `LICENSE`.
