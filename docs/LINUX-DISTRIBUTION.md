# TelexMini for Ubuntu and Linux: click-to-run builds

## Choosing a format

- **AppImage** (`TelexMini-2.4.1-rc5-x86_64.AppImage`): no package installation required. In Files, open Properties > Permissions and permit running as a program (or run `chmod +x TelexMini-2.4.1-rc5-x86_64.AppImage` once). Double-click the file. On first launch, the Overview page has **Linux input source setup**; choose **Install input engine**, review the permission-free per-user action and confirm. This copies the GUI into `~/.local/opt/telexmini`, installs the IBus/Fcitx5 adapters into the user's `~/.local` paths and creates a TelexMini entry in Applications.
- **Ubuntu .deb** (`telexmini_2.4.1~rc5_amd64.deb`): double-click to install with the distribution's package manager (the OS may request administrator authorization **once for package installation**). Then launch **TelexMini** from Applications. On Overview, choose **Install input engine**. Unlike the AppImage path, it installs **only** per-user native engine files; the `.deb` already owns the app launcher, icon and GUI under `/opt/telexmini`. Apt upgrades will not be shadowed by a second user GUI.

**Important:** Neither package automatically changes the active keyboard or bypasses GNOME/KDE input-source controls. After installing the engine, choose **Open Input Sources**, add TelexMini in the operating system's Keyboard/Input Methods settings, then select the input source. A sign-out/sign-in may be necessary for a first-time source registration. Keep an English/ABC fallback available.

On GNOME, IBus is the usual framework. On KDE or Fcitx5 setups, choose TelexMini in Fcitx5 Configuration. TelexMini detects the common runtime and provides a shortcut to the corresponding configuration tool when installed.

**AppImage runtime:** Most current systems run it directly. Some older AppImage runtimes may require FUSE libraries; if a specific system displays a FUSE error, consult <https://docs.appimage.org/user-guide/troubleshooting/fuse.html>. The `.deb` is a fallback for Ubuntu users.

## Build and QA

Build these files **on the Linux target** (prefer a stable Ubuntu LTS build environment to maximize ABI compatibility). The existing Ubuntu 26.10 test VM may produce binaries which are too new for earlier Ubuntu releases:

```bash
bash linux_ime/build.sh all
bash tools/build-flutter-ui-linux.sh
bash tools/package-linux.sh
bash tools/fetch-linux-appimagetool.sh
APPIMAGETOOL="$PWD/build/tools/appimagetool-x86_64.AppImage" \
  bash tools/build-linux-distributions.sh
bash tools/qa-linux-distributions.sh
```

Output files: `build/linux-distributions/`. The AppImage tool is fetched from the official **versioned** GitHub release and its GitHub-published SHA-256 digest is checked.

The packaging command never calls sudo, edits the user's live keyboard, or copies a personal dictionary into the package. The QA script tests both packages using temporary fake HOME directories.

## Ubuntu 26.10 Fcitx5 typing and crash fixes (RC4)

- Fcitx5 now uses **Direct Commit** for clients advertising the Fcitx5 `SurroundingText` capability. Characters are committed directly with `commitString()`; tone/Telex changes retract only suffix characters previously emitted by TelexMini with `deleteSurroundingText()`. It never injects global keyboard events or requests privileged access.
- Other clients retain the existing preedit fallback for compatibility. On those apps text can still be underlined; no universal guarantee is possible without risking data loss in clients that do not implement delete-surrounding.
- The native addon is `telexmini.so` (not `libtelexmini.so`), matching Fcitx5's `Library=telexmini` search. Earlier RC packages failed to load the addon even though the menu listed it.
- On GNOME/Wayland, launching `fcitx5-configtool` from TelexMini clears inherited library and Qt plugin paths and selects `QT_QPA_PLATFORM=wayland`. This avoids attempting an unauthorized XCB display, which can cause Qt6 to abort with `QMessageLogger::fatal()`. It does not modify system Qt packages.
- Run `bash linux_ime/build.sh all` for the portable core cases and Direct Commit simulator regression. Test real input with `tieengs vieetj` in Firefox Snap/Wayland, Text Editor, LibreOffice, and password fields before releasing.

## Quality gates / current limitations

- Linux portable native composer and Flutter automated tests must pass before shipping.
- IBus integration and Fcitx5 addon registration are distinct from real typing in third-party apps. Manually validate TextEdit equivalent, browser, terminal, LibreOffice, password fields, and both GNOME/Wayland and KDE/X11 before a general Linux release.
- Confirm on the **oldest** supported Ubuntu LTS, not just a new Ubuntu VM. AppImage does not magically remove glibc compatibility constraints.
- No global low-level hook or privileged desktop service is installed. `autoStart` is opt-in and `~/.local` user data survives `.deb` removal unless separately removed by the user.
