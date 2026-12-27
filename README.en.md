<p align="center">
  <img width="100%" src="assets/jubai.png" alt="JuBai · An orange cat and a white rabbit sharing a laptop">
</p>

<h1 align="center">JuBai · Codex Account Manager</h1>

<p align="center">Save multiple Codex accounts on one computer. Pick the account you want to use and click Switch.<br>Available for Windows and macOS.</p>

<p align="center">
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/JuBai-2.4.0-Windows-x64-Setup.exe"><img width="31%" src="assets/windows.svg" alt="Download Windows x64 installer"></a>&#160;
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/JuBai-2.4.0-macOS-arm64.dmg"><img width="31%" src="assets/macos.svg" alt="Download macOS for Apple silicon"></a>&#160;
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/JuBai-2.4.0-Windows-x64-Portable.zip"><img width="31%" src="assets/portable.svg" alt="Download Windows x64 portable ZIP"></a>
</p>

<p align="center">
  <a href="https://github.com/lizhenyu1165/JuBai/releases/tag/v2.4.0">v2.4.0</a>　·　<a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/SHA256SUMS.txt">SHA-256</a>　·　<a href="docs/windows.md">Windows guide</a>　·　<a href="docs/macos.md">Mac guide</a>　·　<a href="README.md">简体中文</a>
</p>

## How to switch Codex accounts

JuBai’s interface is in Simplified Chinese.

1. **Save your current account.** JuBai detects the local Codex login when it opens. Check the email address and save the login if prompted.
2. **Add more accounts.** Select **添加账号** (Add account) and let the account owner sign in through the browser. You can give each account a photo and a nickname.
3. **Choose which account Codex uses.** Save your work, then click **切换** (Switch) next to the account you want. You can switch back and forth without signing in again while the saved logins remain valid.

If Codex is open, JuBai asks it to quit normally and reopens it after a successful switch. If Codex is closed, it stays closed. JuBai stops if Codex refuses to quit or a terminal or editor extension is still using it.

## What happens to projects and conversations?

Project files and local sessions stay in place. Open the session list in **设置** (Settings) to resume a local conversation your current account can access.

**Compressed incremental backups.** The first backup processes local history and indexes. Later switches save only changed blocks and reuse the previous snapshot if nothing changed. JuBai keeps the three most recent distinct snapshots. Older ZIP and CS2 backups remain readable.

It verifies the new account after switching. If verification fails and no other process has changed the login, JuBai tries to restore the previous one.

## Download and install

| Download | Requirements | Installation |
| --- | --- | --- |
| [Windows installer](https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/JuBai-2.4.0-Windows-x64-Setup.exe) | Windows 10 / 11 x64 | Run the installer. No administrator privileges required. |
| [Windows portable ZIP](https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/JuBai-2.4.0-Windows-x64-Portable.zip) | Windows 10 / 11 x64 | Extract the ZIP and run `橘白.exe`. |
| [Mac disk image](https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/JuBai-2.4.0-macOS-arm64.dmg) | macOS 14 or later, Apple silicon | Open the DMG and drag **橘白** to Applications. |

Install a supported official Codex desktop app first. Windows requires the Microsoft Store package and .NET Framework 4.8. Windows builds are unsigned. The Mac app is ad hoc signed and has not been notarized by Apple. Your system may warn or block launch.

> [!IMPORTANT]
> Only clients that share the same local login switch together. Confirm the account and workspace in the profile menu before sending messages. JuBai cannot merge cloud accounts or sync chats across computers.
>
> Resuming a conversation may send earlier messages to the active workspace. Only share content you have permission to share. Windows backups and ZIP exports are unencrypted. The default Mac backups are encrypted.

---

<p align="center">
  <a href="SECURITY.md">Data handling</a>　·　<a href="https://github.com/lizhenyu1165/JuBai/issues">Issues</a>　·　<a href="CONTRIBUTING.md">Contributing</a>　·　<a href="LICENSE">MIT</a>
</p>
<p align="center"><sub>JuBai is an independent open-source project unaffiliated with OpenAI.</sub></p>
