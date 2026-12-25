<p align="center">
  <img width="100%" src="assets/jubai.png" alt="橘白 JuBai · 雨夜，一盏灯，两杯茶，一块键盘">
</p>

<h1 align="center">换个账号，接着聊。</h1>

<p align="center">橘白 · Windows 与 macOS 上的 Codex 本地账号切换工具</p>

<p align="center">
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Setup.exe"><img width="31%" src="assets/windows.svg" alt="下载 Windows x64 安装版"></a>&#160;
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-macOS-arm64.dmg"><img width="31%" src="assets/macos.svg" alt="下载 macOS Apple 芯片版"></a>&#160;
  <a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Portable.zip"><img width="31%" src="assets/portable.svg" alt="下载 Windows x64 便携版"></a>
</p>

<p align="center">
  <a href="https://github.com/lizhenyu1165/JuBai/releases/tag/v2.3.0">v2.3.0</a>　·　<a href="https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/SHA256SUMS.txt">SHA-256</a>　·　<a href="docs/windows.md">Windows 指南</a>　·　<a href="docs/macos.md">Mac 指南</a>　·　<a href="README.en.md">English</a>
</p>

## 一盏灯，两杯茶，一块键盘。

两个人轮流用一台电脑。一个人刚收工，另一个人坐下来，想接着昨晚那句「这个办法再试一次」。

打开橘白，认准头像，点 **「切换」**。各自的登录分开保存，项目还在原来的文件夹里。只要本机保留了那段对话、当前账号有权继续，就可以从上次停下的地方接着聊。

### 记得你离开时的样子

**Codex 开着，回来时也开着。** 橘白请求它正常退出，等它真正关好，再备份、切换、核对账号，最后重新打开。遇到保存提示，由你决定。退出被拒绝，或者还有终端和编辑器插件在用，切换就会暂停。

**Codex 关着，就让它关着。** 比如睡前顺手把账号切回去。换好了，橘白告诉你一声，不会突然亮起另一个窗口。

### 给容易出错的地方，多留一步

| 你在意的事 | 橘白怎么做 |
| --- | --- |
| 两个邮箱长得太像 | 设一张自己的头像，写个只有这台电脑看得到的备注。 |
| 手比眼睛快 | 在设置里打开三秒倒计时，点错了还能取消。 |
| 想找回之前聊过的内容 | 在设置里打开会话列表。切换前自动备份，最近三份可以随时检查。 |
| 切换没成功 | 先核对登录状态。只有能安全恢复时才尝试回退，遇到外部更改会停下来提示。 |

## 选一个版本，直接用

**[Windows 安装版](https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Setup.exe)**　适合日常使用。运行安装向导，之后从开始菜单打开「橘白」。不需要管理员权限。

**[Mac 版](https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-macOS-arm64.dmg)**　适用于 Apple 芯片和 macOS 14 及以上版本。打开磁盘映像，把「橘白」拖进「应用程序」。

**[Windows 便携版](https://github.com/lizhenyu1165/JuBai/releases/download/v2.3.0/JuBai-2.3.0-Windows-x64-Portable.zip)**　解压后双击 `橘白.exe`。免安装，账号和备份仍保存在本机用户目录里。

Windows 两个版本均面向 x64，需要 .NET Framework 4.8 和受支持的 Microsoft Store 版 Codex 桌面应用。Mac 版需要受支持的官方桌面应用。Windows 包未做发布者签名，Mac 包只做了本地签名，未经 Apple 公证，系统可能提示或阻止运行。

首次打开，核对邮箱，按提示保存当前登录。点「添加账号」，由账号本人在浏览器里登录。保存手头的工作，再切换。

> [!NOTE]
> 橘白管理本机登录，不合并云端账号，也不跨电脑同步聊天。发送消息前，请在应用头像菜单核对账号和工作区，确认有权继续使用这段对话。Windows 的会话 ZIP 未加密，Mac 默认使用加密备份。请妥善保管登录记录和备份。

---

<p align="center">
  <a href="SECURITY.md">数据与安全</a>　·　<a href="https://github.com/lizhenyu1165/JuBai/issues">反馈问题</a>　·　<a href="CONTRIBUTING.md">参与开发</a>　·　<a href="LICENSE">MIT</a>
</p>
<p align="center"><sub>橘白是独立开源项目，与 OpenAI 无隶属关系。</sub></p>
