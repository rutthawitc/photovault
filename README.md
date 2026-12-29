<div align="center">

<img src="docs/icon.png" width="128" alt="Photo Vault icon">

# Photo Vault

**A private, encrypted photo library for Windows and macOS,<br>written in Blood with its native UI.**

![Platforms: Windows and macOS](https://img.shields.io/badge/platforms-Windows%20%7C%20macOS-333333)
![Built with Blood 0.0.26](https://img.shields.io/badge/Blood-0.0.26-b3261e)
![Encryption: AES-256-GCM](https://img.shields.io/badge/encryption-AES--256--GCM-2e7d32)
![Languages: English and Thai](https://img.shields.io/badge/languages-English%20%7C%20%E0%B9%84%E0%B8%97%E0%B8%A2-1565c0)

<img src="docs/library.png" width="800" alt="The photo library, with a sidebar of collections and a grid of pictures">

</div>

## Features

- **Encrypted:** AES-256-GCM, with keys protected by Argon2id.
- **Locked down:** auto-lock, password-locked folders, hidden photos, and a window that stays out of screenshots.
- **Organised:** folders with covers, favorites, search, sorting and a trash.
- **A proper viewer:** zoom, rotate and slideshow.
- **Easy to get in and out:** drag and drop, folder import, export and encrypted backups.

<div align="center">
<img src="docs/viewer.png" width="800" alt="A picture open in the viewer, with zoom, rotate, slideshow, hide, move and export controls">
</div>

## Run

| | Open | The vault is stored in |
|---|---|---|
| Windows | `build\PhotoVault.exe` | `%LOCALAPPDATA%\PhotoVault` |
| macOS | `build/Photo Vault.app` | `~/Library/Application Support/PhotoVault` |

Set `PHOTO_VAULT_DIR` to use another folder.

## Build and test

Built with Blood 0.0.26.

### Windows

LLVM must be on `PATH`, for example `C:\Program Files\LLVM\bin`.

    blood build photo_vault.main -o build/PhotoVault.exe
    blood test

### macOS

Needs macOS 15 or later on Apple silicon, and the Xcode command line tools (`xcode-select --install`). If `blood` isn't on `PATH`, set `BLOOD` to it.

    scripts/build-mac.sh
    scripts/test-mac.sh

The app is signed only for the machine that built it. It isn't notarised, so a copy sent to another Mac is blocked until its owner allows it in **System Settings > Privacy & Security**.

## Good to know

On macOS, read "Trash" for "Recycle Bin", "Mac" for "PC", and ⌘ for Ctrl. HEIC photos need nothing extra. Hiding the window from screenshots and screen sharing hasn't been checked on macOS, and newer capture tools may ignore it.

- Forgotten passwords can't be recovered, for the vault or for a folder.
- Importing encrypts a copy. Photo Vault then offers to move the originals to the Recycle Bin, after checking each encrypted copy against its original. They stay readable until you empty the Recycle Bin.
- **Settings > Back up vault** makes an encrypted copy of everything. Keep it on another drive.
- **Restore from a backup** is on the password screen. A vault already on the PC is moved into a `replaced` folder, not deleted.
- A backup keeps the password it was made with, even if you change the vault's password later. That password opens the backup, but not the vault as it is after the change.
- iPhone HEIC photos need the HEIF Image and HEVC Video extensions from the Microsoft Store. The original file is what gets stored and exported.
- Drop photos or folders on the window to import them. Folders are searched for photos, including their subfolders.
- Rotating changes how a photo is shown. The stored file, and so an export, stays as it was.
- **Use as folder cover** appears for a photo that's in a folder. A cover is never shown for a folder locked with a password, or for a hidden photo until you unlock Hidden.
- The app is in English and Thai. Switch on the password screen or in Settings. Windows' own language is the default.
- Exported photos are not encrypted.
- Photos use AES-256-GCM, with keys protected by Argon2id. Blood is early software and its cryptography has not been audited, so keep a backup of anything important.

## Shortcuts

Ctrl+I import, Ctrl+N new folder, Ctrl+L lock, Esc to go back.

In an open photo: arrow keys to move between photos, mouse wheel or + and - to zoom, drag to move around, double-click or 0 to reset, R to rotate, Space for a slideshow.
