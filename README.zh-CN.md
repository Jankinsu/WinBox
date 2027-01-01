# WinBox

[English](README.md) | **简体中文**

一个主要基于 PowerShell 和 Windows 原生功能构建的轻量级 Windows 自动化工具集。

## 设计理念

- 优先使用 Windows 原生能力
- 保持轻量
- 不运行不必要的后台服务
- 支持脚本化操作
- 操作可撤销
- 模块化设计

## 当前工具

### AutoTheme

根据本地日出和日落时间切换 Windows 及应用的默认颜色模式。它通过短时运行的 PowerShell 任务完成操作，不会在后台常驻进程。

- 日出和日落时间在本地离线计算。
- 首次安装默认使用 Windows 自动定位。没有可用定位时暂用西安。
- 可用一条命令切换城市，也支持添加本地候选城市和手动填写坐标。
- 计划任务会在日出、日落、用户登录以及受支持的系统恢复事件后同步主题。
- 任务以当前用户身份运行，无需管理员权限。

## 快速开始

在 PowerShell 中从仓库根目录安装。在 WinBox 定位窗口点击 **Request Windows location**，若系统询问定位权限，选择允许即可。已有的固定城市或自定义坐标会继续生效。

```powershell
.\src\AutoTheme\Install.ps1
```

已安装的用户可以启用自动定位，也可以只查看当前地点和切换时间。

```powershell
.\src\AutoTheme\Location.ps1 Auto
.\src\AutoTheme\Location.ps1 Status
```

`Auto` 会更新计划任务并打印 `Effective location`。若定位点在候选城市 50 公里内，会显示附近城市和距离，否则显示经纬度。`Status` 可以随时查看生效地点、定位来源与当天的浅色和深色切换时间。

如果希望固定使用某个城市，直接运行 `Set` 即可。它也支持首次安装。每条命令可单独粘贴到 PowerShell。

```powershell
.\src\AutoTheme\Location.ps1 List
.\src\AutoTheme\Location.ps1 Set -City '上海'
.\src\AutoTheme\Location.ps1 Add -City '成都' -Latitude 30.5728 -Longitude 104.0668
.\src\AutoTheme\Location.ps1 Set -City '成都'
```

`Add` 只保存候选城市，`Set` 会保存选择、更新计划任务并立即同步主题。内置城市可用中文或英文名称，例如 `上海` 或 `Shanghai`。手动填写坐标、设置时区和日出日落偏移的方式见 [AutoTheme 指南](docs/auto-theme.md#location)。

卸载计划任务：

```powershell
.\src\AutoTheme\Uninstall.ps1
```

手动切换：

```powershell
.\src\AutoTheme\AutoTheme.ps1 -Mode Light
.\src\AutoTheme\AutoTheme.ps1 -Mode Dark
.\src\AutoTheme\AutoTheme.ps1 -Mode Sync
```

## 仓库结构

- `src/AutoTheme/`：主题切换、日出日落计算、配置、安装和卸载脚本。
- `src/Common/`：计划任务通用辅助函数。
- `docs/`：设计和使用文档。
- `tests/`：轻量级 PowerShell 检查。

## 计划任务与切换时间

Windows 运行时，计划任务会在计算出的日出或日落时间对应的分钟触发，目标是在五分钟内完成切换。日出和日落触发的任务都会运行 `Sync`，即使触发延迟或错过，也会根据当前时间选择正确模式。用户登录以及 Windows `Power-Troubleshooter` 恢复事件也会运行 `Sync`。要更改当前用户的桌面主题，Windows 必须处于唤醒状态且用户已登录；计划任务不会唤醒电脑。

恢复事件是否可用取决于硬件和 Windows 睡眠模式。如果系统没有发出恢复事件，用户下次登录时仍会通过登录同步纠正主题。

## 限制

- 坐标和时区必须对应同一地区。
- 极昼或极夜日期、无效的事件时间偏移以及不支持的时区会产生明确错误。
- 覆盖 Windows 默认颜色模式的应用可能不会遵循系统设置。
- 已经运行的应用可能需要刷新或重启后才会显示新的颜色模式。

## 后续规划

未来可能加入网络诊断、SSH/SCP 辅助工具、系统工具和开发环境配置。这些内容不属于首个版本。
