<p align="center">
  <img width="100%" src="assets/jubai.png" alt="橘白 · 橘猫和白兔共用一台电脑">
</p>

<h1 align="center">橘白 · 一键切换 Codex 账号</h1>

<p align="center">支持 Windows 和 macOS。切换前自动备份，换号后保留本地项目和对话。</p>

<p align="center">
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Setup.exe"><img width="31%" src="assets/windows.svg" alt="下载 Windows x64 安装版"></a>&#160;
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-macOS-arm64.dmg"><img width="31%" src="assets/macos.svg" alt="下载 macOS Apple 芯片版"></a>&#160;
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Portable.zip"><img width="31%" src="assets/portable.svg" alt="下载 Windows x64 便携版"></a>
</p>

<p align="center">
  <a href="https://github.com/lizhenyu1165/JuBai/releases/tag/v2.3.0">v2.3.0</a>　·　<a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/SHA256SUMS.txt">SHA-256</a>　·　<a href="docs/windows.md">Windows 指南</a>　·　<a href="docs/macos.md">Mac 指南</a>　·　<a href="README.en.md">English</a>
</p>

## 核心功能

- **一键换号。** 橘白启动时自动识别当前账号。只要登录还有效，点「切换」就能换到另一个已保存的账号，免去重复登录。
- **自动退出和重开。** Codex 开着时，橘白会先请求正常退出，切换成功后再打开。原本没开时，只提示切换结果。
- **换号后继续旧对话。** 项目文件和本地会话留在原处，不用复制或导入。从「设置」打开会话列表，选中当前账号能访问的对话就能接着聊。
- **切换前自动备份。** 保留最近 3 份本机会话备份，可手动备份、检查可读性。
- **登录验证与回退。** 橘白会核对目标账号。验证失败且登录文件未被其他程序改动时，会尝试恢复原登录。

每个账号都能设置独立头像和备注。还可以开启 **3 秒取消倒计时**，点错账号时直接取消。

## 下载安装

| 版本 | 系统要求 | 安装方式 |
| --- | --- | --- |
| [Windows 安装版](https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Setup.exe) | Windows 10 / 11 x64 | 运行安装向导，无需管理员权限 |
| [Windows 便携版](https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Portable.zip) | Windows 10 / 11 x64 | 解压后运行 `橘白.exe` |
| [Mac 版](https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-macOS-arm64.dmg) | macOS 14 及以上，Apple 芯片 | 打开 DMG，将「橘白」拖入「应用程序」 |

请先安装受支持的官方 Codex 桌面应用。Windows 需要 Microsoft Store 版客户端和 .NET Framework 4.8。Windows 安装包未做发布者签名，Mac 应用仅有本地签名，未经 Apple 公证，系统可能提示或阻止运行。

## 第一次切换

1. 打开橘白，核对当前邮箱，按提示保存登录。
2. 点「添加账号」，由账号本人在浏览器完成登录。
3. 保存工作，点目标账号旁的「切换」。如果 Codex 拒绝退出，或终端、编辑器插件仍在占用，橘白会停止切换。

> [!IMPORTANT]
> 只有共用本机登录的客户端才会跟随切换。发送消息前，请在头像菜单核对账号和工作区。橘白不合并云端账号，也不跨电脑同步聊天。
>
> 继续旧对话可能会将历史内容发送到当前工作区，请先确认有权共享。Windows 的会话 ZIP 未加密，Mac 默认使用加密备份。

---

<p align="center">
  <a href="SECURITY.md">数据与安全</a>　·　<a href="https://github.com/lizhenyu1165/JuBai/issues">反馈问题</a>　·　<a href="CONTRIBUTING.md">参与开发</a>　·　<a href="LICENSE">MIT</a>
</p>
<p align="center"><sub>橘白是独立开源项目，与 OpenAI 无隶属关系。</sub></p>
