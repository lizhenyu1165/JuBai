<p align="center">
  <img width="100%" src="assets/jubai.png" alt="橘白 · 橘猫和白兔共用一台电脑">
</p>

<h1 align="center">橘白 · Codex 账号管理软件</h1>

<p align="center">在同一台电脑上添加、保存和切换多个 Codex 账号。想用哪个账号，就在橘白里点「切换」。<br>支持 Windows 和 macOS。</p>

<p align="center">
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/JuBai-2.4.0-Windows-x64-Setup.exe"><img width="31%" src="assets/windows.svg" alt="下载 Windows x64 安装版"></a>&#160;
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/JuBai-2.4.0-macOS-arm64.dmg"><img width="31%" src="assets/macos.svg" alt="下载 macOS Apple 芯片版"></a>&#160;
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/JuBai-2.4.0-Windows-x64-Portable.zip"><img width="31%" src="assets/portable.svg" alt="下载 Windows x64 便携版"></a>
</p>

<p align="center">
  <a href="https://github.com/lizhenyu1165/JuBai/releases/tag/v2.4.0">v2.4.0</a>　·　<a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/SHA256SUMS.txt">SHA-256</a>　·　<a href="docs/windows.md">Windows 指南</a>　·　<a href="docs/macos.md">Mac 指南</a>　·　<a href="README.en.md">English</a>
</p>

## 怎么切换 Codex 账号

1. **保存当前账号。** 打开橘白，它会自动识别本机登录的 Codex 账号。核对邮箱，按提示保存登录。
2. **添加其他账号。** 点「添加账号」，由账号本人在浏览器里完成登录。每个账号都可以单独设置头像和备注。
3. **选择要用的账号。** 保存手头的工作，点目标账号旁的「切换」。只要登录仍然有效，来回切换都不用重新登录。

Codex 原本开着，橘白会先请求正常退出，切换成功后自动重开。原本没开，就只提示切换结果。如果 Codex 拒绝退出，或有终端、编辑器插件仍在占用，橘白会停止切换。

## 切换后，项目和对话还在吗？

项目文件和本地会话都留在原处，不需要复制或导入。打开「设置」里的会话列表，就能继续当前账号有权访问的本机对话。

**切换前自动做压缩增量备份。** 第一次备份会处理已有会话和索引。之后只保存有变化的数据块，没有变化就复用上次备份。最近 3 次有变化的快照会保留，旧版备份也能继续检查。

切换后会核对目标账号，验证失败且登录状态未被其他程序改动时，会尝试恢复原登录。

## 下载安装

| 版本 | 系统要求 | 安装方式 |
| --- | --- | --- |
| [Windows 安装版](https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/JuBai-2.4.0-Windows-x64-Setup.exe) | Windows 10 / 11 x64 | 运行安装向导，无需管理员权限 |
| [Windows 便携版](https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/JuBai-2.4.0-Windows-x64-Portable.zip) | Windows 10 / 11 x64 | 解压后运行 `橘白.exe` |
| [Mac 版](https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/JuBai-2.4.0-macOS-arm64.dmg) | macOS 14 及以上，Apple 芯片 | 打开 DMG，将「橘白」拖入「应用程序」 |

请先安装受支持的官方 Codex 桌面应用。Windows 需要 Microsoft Store 版客户端和 .NET Framework 4.8。Windows 安装包未做发布者签名，Mac 应用仅有本地签名，未经 Apple 公证，系统可能提示或阻止运行。

> [!IMPORTANT]
> 只有共用本机登录的客户端才会跟随切换。发送消息前，请在头像菜单核对账号和工作区。橘白不合并云端账号，也不跨电脑同步聊天。
>
> 继续旧对话可能会将历史内容发送到当前工作区，请先确认有权共享。Windows 的本地备份和导出 ZIP 未加密，Mac 默认使用加密备份。

---

<p align="center">
  <a href="SECURITY.md">数据与安全</a>　·　<a href="https://github.com/lizhenyu1165/JuBai/issues">反馈问题</a>　·　<a href="CONTRIBUTING.md">参与开发</a>　·　<a href="LICENSE">MIT</a>
</p>
<p align="center"><sub>橘白是独立开源项目，与 OpenAI 无隶属关系。</sub></p>
