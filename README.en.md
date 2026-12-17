<p align="center"><img src="docs/images/icon.png" width="88" alt=""></p>

# Árbol · Process manager for macOS

[Español](README.md) · **English** · [MIT license](LICENSE)

Find out which app started a process and preview what would close if you ended its entire branch. Árbol displays the Mac’s process tree in a native table with live metrics, search, and an inspector for files, network connections, and threads.

![Árbol shows node selected under zsh, with vite and esbuild below it. An unresponsive app appears in red.](docs/images/arbol-en.png)

*App preview with sample data.*

## Install from the DMG

Download `Arbol-<version>-universal.dmg` from the [latest release](https://github.com/sergiolch/arbol-macos/releases/latest). It supports Apple Silicon and Intel Macs running macOS 14 or later. Open the DMG, drag **Arbol.app** to **Applications**, then eject the volume.

The app uses ad hoc signing without a Developer ID certificate or Apple notarization. macOS may block it from opening. You can also build it from source.

To verify the download, save the DMG and its matching `.sha256` file in the same folder. Open Terminal there and run the checksum command for your version. For 1.0.0, use `shasum -a 256 -c Arbol-1.0.0-universal.dmg.sha256`.

## Build and run

You need **macOS 14 or later** and Apple’s Command Line Tools. If the tools are missing, run `xcode-select --install` and finish the installation.

Download and extract the source archive or clone the repository. Open Terminal in the directory containing `build.sh` and run these commands as your regular user.

```sh
./build.sh
open Arbol.app
```

The script builds for your Mac’s architecture, generates the icon, and signs the app and its helper locally. You can move **Arbol.app** to Applications. Apple has not notarized this local build. To update it, quit Árbol, rebuild, and replace your previous copy.

## Find and end a process tree

In the preview, `zsh` started both `node` and `git`. In turn, `node` started `vite` and `esbuild`.

1. Press **⌘F** and search for `node`. The tree keeps its ancestors and descendants visible. You can also search by PID, user, or command.
2. Select the row and click its parent in **Info** to go up one level.
3. Right-click the process you want to review and choose an action.

| Action on `node` | Processes that receive a termination request |
| --- | --- |
| End Process | Only `node`. Its children may keep running. |
| End Process Tree | `node`, `vite`, and `esbuild`. The terminal and `git` stay outside the selection. |

The confirmation lists the entire branch and flags processes hidden by the filter. If the branch changes during review, Árbol asks for confirmation again. **End** sends `SIGTERM`. **Force Quit** sends `SIGKILL` and can cause unsaved work to be lost. Árbol never escalates to Force Quit automatically.

Termination starts with descendants and is not atomic. New processes can appear and services can restart. The tree shows the current parent reported by macOS. It does not retain a history of earlier parents.

## Inspect your Mac

- **Not Responding** shows only apps that macOS flags as unresponsive. Click again to return to the tree. Detection uses a private WindowServer interface that may change across macOS versions. A dash means the check is unavailable.
- **Open Files**, **Network**, and **Threads** show the file descriptors, IP connections, and threads that macOS lets you inspect.
- **CPU and memory** update every two seconds. In each row, 100% CPU represents one core and memory represents resident size. The global graph estimates active, wired, and compressed memory.
- **Navigation**. Use ← and → to navigate branches, ⌘R to refresh, and Esc to clear search. Click a column header to sort siblings.
- **Language**. Choose System, Español, or English from the globe menu. Árbol remembers the selection. System uses the first supported language in your macOS preferences and falls back to English.

## Privacy and permissions

Árbol processes data locally. **Authorize Access** requests a single snapshot of restricted details. Termination requests separate authorization when needed. Canceling authorization sends no termination signals. The helper runs on demand without installing a persistent service.

Command arguments can expose credentials. Redact private information before sharing screenshots or diagnostics. See the [security policy](SECURITY.md) to report a vulnerability.

## Development and license

Quit Árbol and run `./test.sh` to rebuild and test with temporary processes. See the [contributing guide](CONTRIBUTING.md) for the code layout and testing instructions.

Árbol is an independent project built with Swift, SwiftUI, AppKit, and C. It is available under the [MIT license](LICENSE).
