# PooNiX - Discord Phoenix Patcher

> Verified, rollback-safe byte patcher for **Discord Phoenix** — bypasses the Nitro client-side requirement.

<p align="center">
  <img src="https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-blue?style=flat-square" alt="Platform">
  <img src="https://img.shields.io/badge/PowerShell-5.1%2B-blue?style=flat-square" alt="PowerShell">
  <img src="https://img.shields.io/badge/build-0.1.0.2208-orange?style=flat-square" alt="Build">
</p>

---

## Supported Discord Phoenix Version

This patcher supports **ONLY Discord Phoenix version `0.1.0.2208`**.

| Version | Compatibility | Link |
|---|---|---|
| 0.1.0.2208 | Supported | [Download](https://drive.google.com/file/d/1TmkAT0NkTj2c7sKp7U9-o3t2HMIu-uqu/view?usp=sharing) |


> ⚠️ **Important:**
- This patcher is designed specifically for build `0.1.0.2208`. Other versions are not supported and will fail the SHA-256 and binary signature verification checks.
- Requires Administrator. Refuses to run unelevated.
- A verified backup is always created before any write.

---

## ✨ What It Does

Gates several Nitro-only features behind a client-side check. This patcher applies **two minimal byte patches**:

| Patch | Offset | Original → Replacement |
|---|---|---|
| `access_gate` | `0x49B3DFB` | `55 56 57` → `B0 02 C3` |
| `build_expiry` | `0x7FE5B60` | `0F B6 42 11 48 83 F8 03` → `31 C0 89 01 48 89 C8 C3` |

Verifies size + SHA-256 → verifies offsets → backs up → patches → re-verifies. Rolls back on any failure.

---

## 🚀 Usage

⚠️ Open **PowerShell as Administrator** (right-click Start → *Terminal (Admin)*).
```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "irm 'https://raw.githubusercontent.com/AggressiveUser/PooNiX/refs/heads/master/PooNiX.ps1' | iex"
```

⚠️ Custom path Command:

```powershell
.\PooNiX.ps1 -Executable "D:\DiscordPhoenix\app\Discord.exe"
```

⚠️ If PowerShell Policy blocks the script:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```
🖥️ What You'll See

```powershell
PS C:\Users\AggressiveUser\Desktop> .\PooNiX.ps1
    ____              _   ___ _  __
   / __ \____  ____  / | / (_) |/ /
  / /_/ / __ \/ __ \/  |/ / /|   /
 / ____/ /_/ / /_/ / /|  / //   |
/_/    \____/\____/_/ |_/_//_/|_|
             GitHUB: AggressiveUser
Discord Patcher [Phoenix Without Nitro]
Note: Only Support Discord Build Version 0.1.0.2208

  [+] Administrator privileges confirmed.

  [*] Target executable:
      C:\Users\AggressiveUser\AppData\Local\DiscordPhoenix\app\Discord.exe

  [*] Checking if Discord Phoenix is running...
  [+] Discord Phoenix is not running.

  [*] Verifying file size...
      Actual:   518388664 bytes
      Expected: 518388664 bytes
  [+] File size matches.

  [*] Computing SHA-256 (this may take a few seconds)...
      Actual: F4186CF28CB5289C0E6764DE11EEF8F91CB205B72284050582AA29B3C0E5CA33
  [+] SHA-256 matches the supported clean build.

  [*] Checking patch signatures before writing anything...
      access_gate: offset 0x49B3DFB
        found:    55 56 57
        expected: 55 56 57
  [+]   'access_gate' signature OK.
      build_expiry: offset 0x7FE5B60
        found:    0F B6 42 11 48 83 F8 03
        expected: 0F B6 42 11 48 83 F8 03
  [+]   'build_expiry' signature OK.

  [*] Preparing verified backup of the original EXE...
      Backup location: C:\Users\AggressiveUser\AppData\Local\DiscordPhoenix\patcher-backups\F4186CF28CB5289C\Discord.exe
      Creating new backup...
  [+] Backup created and SHA-256 verified.
  [+] Backup path: C:\Users\AggressiveUser\AppData\Local\DiscordPhoenix\patcher-backups\F4186CF28CB5289C\Discord.exe

  [*] Applying byte patches...
      Writing 'access_gate' at 0x49B3DFB: 55 56 57 -> B0 02 C3
      Writing 'build_expiry' at 0x7FE5B60: 0F B6 42 11 48 83 F8 03 -> 31 C0 89 01 48 89 C8 C3
  [*] Verifying final SHA-256...
      Actual:   03F3F33A75A088FCCD6CAF1D86923BF35A6D1ED07DFD72816BED04186066BB67
      Expected: 03F3F33A75A088FCCD6CAF1D86923BF35A6D1ED07DFD72816BED04186066BB67
  [+] Final SHA-256 matches the expected patched build.

  ------------------------------------------------------------------
  SUCCESS
  ------------------------------------------------------------------
  Fixes applied permanently.
  Backup: C:\Users\AggressiveUser\AppData\Local\DiscordPhoenix\patcher-backups\F4186CF28CB5289C\Discord.exe
  ------------------------------------------------------------------
PS C:\Users\AggressiveUser\Desktop>
```

---

## Who Cares ? 
**To un-patch:** close Phoenix, copy `Discord.exe` from the backup folder over `app\Discord.exe`.

---

## 📋 Requirements

- Windows 10 / 11
- PowerShell 5.1+
- Administrator privileges
- **Discord Phoenix `0.1.0.2208`** — no other build supported

---


## ⚠️ Disclaimer

Not affiliated with Discord Inc. or the Discord Phoenix project.

- Patching violates Discord's Terms of Service and may result in account termination.
- This bypasses a **client-side** gate only — the server-side Nitro entitlement check still runs, so some features may misbehave or break.
- Provided **as-is**, for educational use only. No warranty. Use at your own risk.
- **If you want Nitro, buy Nitro.** This is not a substitute.

---

## 📌 Version Policy

**Only `0.1.0.2208` is supported.** New Phoenix builds shift code and hashes — this patcher will report `UNSUPPORTED BUILD` and refuse to run. PRs adding new builds are welcome; include the new SHA-256, file size, and disassembly around both patched functions.
