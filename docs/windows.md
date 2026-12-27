# 在 Windows 上使用橘白

适用于 Windows 10 或 11 x64，需有 .NET Framework 4.8 和受支持的 Microsoft Store 版官方桌面应用。

- **[安装版](https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/JuBai-2.4.0-Windows-x64-Setup.exe)** 适合日常使用。关闭旧版橘白，运行安装向导，完成后从开始菜单打开「橘白」。默认安装到当前用户目录，可在系统的「已安装的应用」中卸载。
- **[便携版](https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/JuBai-2.4.0-Windows-x64-Portable.zip)** 解压压缩包，在解压后的文件夹里运行 `橘白.exe`。不注册安装项。登录和备份仍按 Windows 用户存放。

两个版本选一个即可。程序和安装包目前未做发布者签名，Windows 可能提示或阻止运行。请核实来源及[校验值](https://github.com/lizhenyu1165/JuBai/releases/download/v2.4.0/SHA256SUMS.txt)。卸载程序不会删除已保存的登录和历史备份。

[第一次使用](#第一次使用) · [找回上次的工作](#找回上次的工作)

## 核对下载文件

打开下载文件所在的文件夹，在这里启动 PowerShell。根据你下载的版本，选择对应的一行运行。

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath '.\JuBai-2.4.0-Windows-x64-Setup.exe'
Get-FileHash -Algorithm SHA256 -LiteralPath '.\JuBai-2.4.0-Windows-x64-Portable.zip'
```

把结果与发布页 `SHA256SUMS.txt` 里同名文件的值比较，字母大小写不影响结果。如果数值不同，请勿运行。校验值用于比对文件内容，不能替代发布者签名。

## 从源码构建（可选）

需要 64 位 Windows、.NET Framework 4.8 和 PowerShell。实际切换依赖 Microsoft Store 安装的 OpenAI.Codex 桌面应用，以及它随附的 Codex 客户端。构建和模拟测试不需要登录。

在仓库根目录运行以下命令。

```powershell
.\windows\build.ps1 -Test
.\windows\build\橘白.exe
```

只编译可去掉 `-Test`。编译器、WPF 和依赖程序集都取自 Windows 自带的 .NET Framework。测试只操作 `windows/build/` 下的模拟账号与会话。运行时保留 `橘白.exe` 一个文件即可，程序已内嵌图标和界面。

## 第一次使用

1. 在 Codex 完成个人账号登录，打开橘白，核对首页的邮箱。如果没有识别到账号，点右上角刷新。
2. 选择「添加账号」，由账号本人在浏览器完成登录。给相似邮箱设置不同的头像或备注。
3. 保存工作，等当前任务结束，再在「其他账号」中点「切换」。首次操作会要求确认。
4. 切换后请在应用头像菜单核对账号和工作区。如果客户端单独登录，请在客户端内切换。

## 找回上次的工作

项目还在原位置。侧栏没有显示项目时，重新打开原来的文件夹。「设置」里的「继续旧对话」会启动 `codex resume --all`，可从本机记录中选择会话。可用范围取决于客户端版本和当前账号的权限。

## 遇到问题

- **退出被拒绝。** 看看是否有保存提示。独立运行的 Codex 终端和编辑器插件需要你自行关闭。如果系统无法单独请求应用退出，请从托盘退出 ChatGPT 再试。手动退出后再点切换，应用就会保持关闭。
- **无法读取登录。** 当前版本需要可识别的本机文件式登录和受支持的客户端接口。如果官方客户端已管理多个会话，请直接使用官方账号菜单。不要粘贴令牌或手动交换登录文件。
- **已切换但没有打开。** 核对橘白的提示和应用当前状态。如果原本开着且未重新启动，可以点一次「打开 Codex」。打开后核对身份。
- **备份有误。** 在「设置」里打开「管理备份」，先检查可读性。请保留原文件。可读性通过不保证数据库逻辑完整，也不会自动恢复数据。

## 增量备份

首次备份按 1 MiB 分块压缩会话和索引。之后未变化的文件直接复用原记录，变化的文件只写入新的数据块。手动和自动备份合计保留最近 3 次变化。相同内容不会反复占用备份名额。

- `.jb3` 是快照清单，数据存放在同目录下的 `Blocks-v3`。移动备份时请保留整个目录。
- 想单独保存一份，打开「设置 → 管理备份」，选择「导出 ZIP」。旧版 ZIP 也会保留，可以直接检查。请把 ZIP 解压到空文件夹，避免覆盖当前会话。
- 退出 Codex 前会检查备份盘剩余空间。可用空间低于 256 MiB 时停止。实际用量取决于新数据的大小及压缩率，写入途中空间不足也会停止切换。

## 文件位置

| 内容 | 位置 |
| --- | --- |
| 账号副本和本机备注 | `%LOCALAPPDATA%\CodexLocalSwitch\profiles` |
| 会话快照、共享分块和旧版 ZIP | `%LOCALAPPDATA%\CodexLocalSwitch\history` |
| 活动登录 | `CODEX_HOME` 指向的本机 Codex 目录，默认是 `%USERPROFILE%\.codex` |

登录副本受 Windows 当前用户的 DPAPI 保护。本地会话备份和导出的 ZIP 均未加密。只移除橘白保存的登录记录，不会注销官方客户端，也不会删除本机会话。

[返回首页](../README.md)
