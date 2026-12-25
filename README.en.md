<p align="center">
  <img src="assets/jubai.png" width="100%" alt="JuBai · An orange tabby and a white rabbit sharing one keyboard">
</p>

<p align="center"><a href="README.md">简体中文</a>　·　<a href="https://github.com/lizhenyu1165/JuBai/releases">Releases</a>　·　<a href="LICENSE">MIT</a></p>

# Switch accounts. Pick up the thread.

**JuBai is a local Codex account switcher for Windows and macOS.** Two people can take turns on one computer, each signing in with their own account. Your projects stay where you left them. If a conversation is available locally and your account has access, you can pick up where you stopped.

The name comes from the orange tabby and white rabbit on the cover. They share a keyboard.

## It remembers what was open

If Codex is running when you click **切换** (Switch), JuBai asks it to quit normally, waits for it to exit, backs up local sessions, switches accounts and verifies the result before reopening Codex.

If Codex was closed, you get a confirmation and it stays closed. A rejected quit request or a busy terminal stops the switch. You handle any save prompts yourself.

## Get started

The interface is in Simplified Chinese. Build from the repository root.

**Windows x64** · PowerShell and .NET Framework 4.8. Switching requires the supported Microsoft Store desktop package.

```powershell
.\windows\build.ps1 -Test
.\windows\build\橘白.exe
```

**macOS 14+** · Apple silicon and Xcode Command Line Tools. The build script creates a locally signed app and refuses to overwrite an existing bundle.

```bash
zsh macos/test.command
zsh macos/build.command "$PWD/橘白.app"
open "$PWD/橘白.app"
```

Check the email shown on launch. If prompted, save the current login first. Select **添加账号** (Add account) and let the account owner complete the browser sign-in. Save your work and finish active tasks before switching. Use **设置** (Settings) to find local conversations and check the last three backups.

> [!IMPORTANT]
> JuBai manages local login state. It cannot merge cloud accounts or sync computers. Verify the active account and workspace in the official app, especially if it uses a separate login. Only resume conversations you have permission to share. Windows session ZIPs are unencrypted. The default macOS backups are encrypted and depend on the local Keychain.

JuBai is an independent project unaffiliated with OpenAI. Never attach login files or backups to a public issue. [Data handling](SECURITY.md) · [Contributing](CONTRIBUTING.md)
