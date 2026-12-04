# Quick Create

A lightweight macOS menu bar utility: press **⌃⌥N** (Control + Option + N), type a name,
pick a file type, press **Return** — the file is created in the folder you're looking at
and selected in Finder.

Works offline. No account, no background server, no paid developer membership, and no
third-party code: only Apple frameworks (AppKit, SwiftUI, Carbon hot keys, CoreGraphics,
UniformTypeIdentifiers, ServiceManagement).

## Download

Grab `Quick-Create-<version>.zip` from the [Releases](../../releases) page, unzip it, and move
**Quick Create.app** to your Applications folder. It runs on Apple Silicon and Intel Macs
with macOS 14 (Sonoma) or later.

**First launch:** this build isn't notarized by Apple (that requires a paid Apple Developer
account), so macOS will say it can't verify the app. To open it anyway, once:

1. Double-click **Quick Create.app** and click **Done** (or **OK**) on the warning.
2. Open **System Settings › Privacy & Security**, scroll down, and click **Open Anyway** next to
   the message about Quick Create. Confirm with your password or Touch ID.

Or, in Terminal: `xattr -dr com.apple.quarantine "/Applications/Quick Create.app"`.
Prefer not to? Build it yourself from source (below) — locally built apps don't get this warning.

Quick Create then lives in the menu bar (no Dock icon). The first time you use it from Finder,
macOS asks whether Quick Create may control Finder — click **Allow**.

## Using it

| Where you press the shortcut | Where the item goes |
| --- | --- |
| A Finder window | The folder shown in the front window's selected tab |
| The Desktop (even with Finder windows open behind it) | Your Desktop folder |
| Any other app | The last Finder folder you were in |
| Finder Recents / Search / anything that isn't a folder | You're asked to choose a folder |

In the panel:

- Type a name. The extension is added for you (typing it yourself is fine, in any capitalization).
- **↑ / ↓** choose the type while you keep typing; or click a type. Double-click creates.
- **Return** creates, **Esc** closes, **⌘O** changes the folder, **⌘D** toggles favorite, **⌘,** opens Settings.
- The destination is always shown; **Change…** picks a different folder for this item only.
- If the name already exists, the panel offers the next free name (e.g. `Meeting Notes 2.docx`); press Return to accept or edit the name.

Types: Word (.docx), Excel (.xlsx), PowerPoint (.pptx), PDF, plain text, Markdown, CSV,
Jupyter Notebook (.ipynb, one empty Python cell), To-do list (.md with a heading and one
unchecked item), and Folder. Office files are generated as valid Office Open XML packages
in code, so Office doesn't need to be installed.

Settings (menu bar icon › Settings…): change the shortcut, open new files automatically,
launch at login (off by default), favorites, and custom templates (Quick Create keeps a
private copy, so moving the original is fine).

## Build, test, install

Requires macOS 14+ and Swift 6 (Xcode **or** just the Command Line Tools:
`xcode-select --install`).

```bash
./scripts/test.sh                       # automated tests (Swift Testing)
./scripts/build_app.sh                  # builds "Quick Create.app"
./scripts/install.sh                    # installs to ~/Applications and launches it
./scripts/package_release.sh            # universal (Apple Silicon + Intel) zip for a GitHub Release
```

One-time, optional: `./scripts/create_signing_identity.sh` creates a self-signed
"Quick Create Local Signing" identity in your login keychain. Builds signed with it keep the
same code identity, so macOS keeps Quick Create's Automation and Files & Folders permissions
across rebuilds. Without it the app is ad-hoc signed and macOS asks again after each rebuild.
Remove it with `security delete-identity -c "Quick Create Local Signing"`.

**Why the scripts build outside the project folder:** if the project sits in an
iCloud-synced folder (such as Desktop or Documents with "Desktop & Documents" sync on), iCloud
touches file metadata while the compiler reads files (SwiftPM then aborts with "modified during
the build") and adds extended attributes that `codesign` rejects. So the scripts mirror the
sources to `~/Library/Developer/QuickCreate/src` and build in
`~/Library/Developer/QuickCreate/{build,out,dist}`. The project folder stays the source of truth.

## Permissions

- **Automation › Finder** — asked once. Used to read which folder Finder is showing
  (`insertion location` / `target of front Finder window`) and to select the new item.
  If denied, Quick Create still works: it asks you to choose a folder.
- **Files and Folders** (Desktop/Documents/Downloads) — macOS may ask the first time you
  create something there.
- The global shortcut uses the Carbon `RegisterEventHotKey` API, which needs no
  Accessibility permission.

## Project layout

```
Sources/QuickCreateCore/   pure logic: naming, file generation, ZIP/OOXML writer, creation
                           without overwrite (O_EXCL / mkdir), templates, favorites, destination rules
Sources/QuickCreate/       the app: menu bar, hot key, Finder bridge, panel, settings
Tests/QuickCreateCoreTests/ automated tests
scripts/                   build / test / install / signing helpers, icon generator
Resources/AppIcon.icns
```

## Troubleshooting

Diagnostics (off by default) log each invocation's resolved destination and render the panel
to PNG files:

```bash
defaults write local.quickcreate.QuickCreate DiagnosticsEnabled -bool YES   # on
defaults delete local.quickcreate.QuickCreate DiagnosticsEnabled            # off
open ~/Library/Logs/"Quick Create"
```

## License

MIT — see [LICENSE](LICENSE).

## Uninstall

Quit from the menu bar, then delete `~/Applications/Quick Create.app`,
`~/Library/Application Support/Quick Create`, and
`defaults delete local.quickcreate.QuickCreate`.
