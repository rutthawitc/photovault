# Photo Vault

A Windows photo vault written in Blood with its native UI.

## Run

Open `build\PhotoVault.exe`. The vault is stored in `%LOCALAPPDATA%\PhotoVault`; set `PHOTO_VAULT_DIR` to use another folder.

## Build and test

LLVM must be on `PATH`, for example `C:\Program Files\LLVM\bin`.

    blood build photo_vault.main -o build/PhotoVault.exe
    blood test

## Good to know

- Forgotten passwords can't be recovered, for the vault or for a folder.
- Importing encrypts a copy. Photo Vault then offers to move the originals to the Recycle Bin, after checking each encrypted copy against its original. They stay readable until you empty the Recycle Bin.
- **Settings > Back up vault** makes an encrypted copy of everything. Keep it on another drive.
- **Restore from a backup** is on the password screen. A vault already on the PC is moved into a `replaced` folder, not deleted.
- A backup keeps the password it was made with, even if you change the vault's password later.
- iPhone HEIC photos need the HEIF Image and HEVC Video extensions from the Microsoft Store. The original file is what gets stored and exported.
- Exported photos are not encrypted.
- Photos use AES-256-GCM, with keys protected by Argon2id. Blood is early software and its cryptography has not been audited, so keep a backup of anything important.

## Shortcuts

Ctrl+I import, Ctrl+N new folder, Ctrl+L lock, arrow keys to move between photos, Esc to go back.
