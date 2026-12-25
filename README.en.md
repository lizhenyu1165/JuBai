<p align="center">
  <img width="100%" src="assets/jubai.png" alt="JuBai · Two cups of tea, one keyboard, and a rainy night">
</p>

<h1 align="center">Switch accounts. Pick up the thread.</h1>

<p align="center">JuBai · A local Codex account switcher for Windows and macOS</p>

<p align="center">
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Setup.exe"><img width="31%" src="assets/windows.svg" alt="Download Windows x64 installer"></a>&#160;
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-macOS-arm64.dmg"><img width="31%" src="assets/macos.svg" alt="Download macOS for Apple silicon"></a>&#160;
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Portable.zip"><img width="31%" src="assets/portable.svg" alt="Download Windows x64 portable ZIP"></a>
</p>

<p align="center">
  <a href="https://github.com/lizhenyu1165/JuBai/releases/tag/v2.3.0">v2.3.0</a>　·　<a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/SHA256SUMS.txt">SHA-256</a>　·　<a href="docs/windows.md">Windows guide</a>　·　<a href="docs/macos.md">Mac guide</a>　·　<a href="README.md">简体中文</a>
</p>

## Two cups of tea. One keyboard.

One person wraps up for the day. The other sits down, ready to try one more idea from last night’s conversation.

Pick your avatar and click **切换** (Switch). JuBai keeps sign-ins separate and leaves your project folders and local history in place. If a thread is available on this computer and your account has access, you can pick up where you left off.

### As you left it

**Codex was open?** JuBai asks it to quit normally. Once it exits, JuBai backs up local sessions, switches accounts, verifies the login and reopens Codex. You handle any save prompts. A refused quit request or a busy terminal stops the switch.

**Codex was closed?** It stays closed. You get a confirmation, and that’s it.

### The little things

| When… | JuBai can help |
| --- | --- |
| Two emails look almost identical | Add a local nickname and a photo to each account. |
| You click too quickly | Enable a three-second countdown in Settings to give yourself time to cancel. |
| You need an earlier thread | Open the local session list from Settings. JuBai keeps the three most recent backups. |
| Verification fails | JuBai checks whether it can safely restore the original login. If another process has changed it, JuBai stops and asks you to check. |

## Download JuBai

**[Windows installer](https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Setup.exe)** · Install for the current user and launch **橘白** from Start. No administrator privileges required.

**[macOS disk image](https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-macOS-arm64.dmg)** · On Apple silicon with macOS 14 or later, open the DMG and drag **橘白** to Applications.

**[Windows portable ZIP](https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Portable.zip)** · Extract the archive and run `橘白.exe`. Login records and backups still live in your local user profile.

Both Windows packages target x64 and require .NET Framework 4.8 and the supported Microsoft Store desktop package. The Mac version requires a compatible official desktop app. The Windows builds are unsigned. The macOS app is ad hoc signed and has not been notarized by Apple. Your system may warn or block launch.

The interface is in Simplified Chinese. Check the email shown when you first open JuBai. Save the current login if prompted. Select **添加账号** (Add account) and let the account owner sign in through the browser. Save your work before switching.

> [!NOTE]
> JuBai manages local sign-ins. It cannot merge cloud accounts or sync computers. Confirm your account and workspace in the official app before sending messages. Only resume conversations you have permission to share. Windows session ZIPs are unencrypted. The default macOS backups are encrypted. Keep both login files and backups private.

---

<p align="center">
  <a href="SECURITY.md">Data handling</a>　·　<a href="https://github.com/lizhenyu1165/JuBai/issues">Issues</a>　·　<a href="CONTRIBUTING.md">Contributing</a>　·　<a href="LICENSE">MIT</a>
</p>
<p align="center"><sub>JuBai is an independent open-source project unaffiliated with OpenAI.</sub></p>
