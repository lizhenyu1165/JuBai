<p align="center">
  <img width="100%" src="assets/jubai.png" alt="JuBai · An orange cat and a white rabbit sharing a laptop">
</p>

<h1 align="center">JuBai · One-click Codex account switching</h1>

<p align="center">Manage multiple accounts on Windows and macOS. Keep your projects and resume local conversations.</p>

<p align="center">
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Setup.exe"><img width="31%" src="assets/windows.svg" alt="Download Windows x64 installer"></a>&#160;
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-macOS-arm64.dmg"><img width="31%" src="assets/macos.svg" alt="Download macOS for Apple silicon"></a>&#160;
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Portable.zip"><img width="31%" src="assets/portable.svg" alt="Download Windows x64 portable ZIP"></a>
</p>

<p align="center">
  <a href="https://github.com/lizhenyu1165/JuBai/releases/tag/v2.3.0">v2.3.0</a>　·　<a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/SHA256SUMS.txt">SHA-256</a>　·　<a href="docs/windows.md">Windows guide</a>　·　<a href="docs/macos.md">Mac guide</a>　·　<a href="README.md">简体中文</a>
</p>

## What JuBai does

- **Switch accounts in one click.** JuBai detects the current local account on launch. While a saved login is valid, select **切换** (Switch) to use it without signing in again.
- **Reopen Codex automatically.** If Codex is running, JuBai asks it to quit normally and reopens it after a successful switch. If Codex is closed, it stays closed and you get a confirmation.
- **Resume local conversations.** Projects and local sessions stay in place. No copying or importing is required. Open the session list in **设置** (Settings) and choose a thread your current account can access.
- **Back up sessions before each switch.** JuBai keeps the three most recent backups. You can also create a backup manually and check that it’s readable.
- **Recover from a failed switch.** JuBai verifies the target account. If verification fails and no other process has changed the login file, JuBai tries to restore the previous login.

Give each account a photo and a nickname. An optional **three-second countdown** lets you cancel if you picked the wrong account.

## Download and install

| Download | Requirements | Installation |
| --- | --- | --- |
| [Windows installer](https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Setup.exe) | Windows 10 / 11 x64 | Run the installer. No administrator privileges required. |
| [Windows portable ZIP](https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Portable.zip) | Windows 10 / 11 x64 | Extract the ZIP and run `橘白.exe`. |
| [Mac disk image](https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-macOS-arm64.dmg) | macOS 14 or later, Apple silicon | Open the DMG and drag **橘白** to Applications. |

Install a supported official Codex desktop app first. Windows requires the Microsoft Store package and .NET Framework 4.8. Windows builds are unsigned. The Mac app is ad hoc signed and has not been notarized by Apple. Your system may warn or block launch.

## First switch

The interface is in Simplified Chinese.

1. Open JuBai, check the email address and save the current login if prompted.
2. Select **添加账号** (Add account) and let the account owner sign in through the browser.
3. Save your work and click **切换** next to the account you want. JuBai stops if Codex refuses to quit or a terminal or editor extension is still using it.

> [!IMPORTANT]
> Only clients that share the same local login switch together. Confirm the account and workspace in the profile menu before sending messages. JuBai cannot merge cloud accounts or sync chats across computers.
>
> Resuming a conversation may send earlier messages to the active workspace. Only share content you have permission to share. Windows session ZIPs are unencrypted. The default Mac backups are encrypted.

---

<p align="center">
  <a href="SECURITY.md">Data handling</a>　·　<a href="https://github.com/lizhenyu1165/JuBai/issues">Issues</a>　·　<a href="CONTRIBUTING.md">Contributing</a>　·　<a href="LICENSE">MIT</a>
</p>
<p align="center"><sub>JuBai is an independent open-source project unaffiliated with OpenAI.</sub></p>
