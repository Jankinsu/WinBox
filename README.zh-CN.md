# WinBox

[English](README.md) | **简体中文**

WinBox 是一个轻量级 Windows 自动化工具集。目前提供 **AutoTheme**，按当地日出和日落自动切换 Windows 及跟随系统设置的应用的深浅色模式。地点可由 Windows 自动获取，也可固定为某个城市或自定义坐标。

AutoTheme 在本地计算日出和日落时间，通过 Windows 任务计划程序，以当前用户身份运行。日常运行无需管理员权限，也没有常驻后台进程。

## 快速开始

### 1. 获取项目

在 PowerShell 中克隆仓库并进入项目根目录。如果已经下载或克隆过，直接在项目根目录打开 PowerShell，继续第 2 步。

```powershell
git clone https://github.com/Jankinsu/WinBox.git
cd WinBox
```

### 2. 安装 AutoTheme

```powershell
.\src\AutoTheme\Install.ps1
```

如果出现 WinBox 定位窗口，点击 **Request Windows location**。如果 Windows 询问定位权限，选择允许即可。已有的固定城市或自定义坐标会继续生效。安装后请保留项目目录的位置，计划任务会通过绝对路径调用脚本。

### 3. 确认生效

安装摘要出现 `[完成] AutoTheme 已安装` 后，可查看生效地点和当天的切换时间。

```powershell
.\src\AutoTheme\Location.ps1 Status
```

摘要会显示生效地点和所在时区的当天切换时间。加 `-Details` 可以查看经纬度和定位诊断。此命令只读取状态，标签随区域格式语言显示为中文或英文。

## 常用操作

以下命令均在项目根目录运行，每项可单独粘贴执行。

### 启用或重新尝试自动定位

```powershell
.\src\AutoTheme\Location.ps1 Auto
```

这会从固定地点切换到自动定位，摘要会显示生效地点和任务更新结果。加 `-Verbose` 可以查看各项任务。

### 查看候选城市

```powershell
.\src\AutoTheme\Location.ps1 List
```

### 切换到固定城市

```powershell
.\src\AutoTheme\Location.ps1 Set -City '上海'
```

内置城市接受中文和英文名称。如果还没安装，执行这条命令也会创建计划任务。

### 添加自己的候选城市

```powershell
.\src\AutoTheme\Location.ps1 Add -City '成都' -Latitude 30.5728 -Longitude 104.0668
```

`Add` 只保存候选城市。要启用它，再用同一脚本执行 `Set -City '成都'`。自定义坐标、时区和日出日落偏移的配置见[地点指南](docs/auto-theme.md#location)。

### 立即同步主题

```powershell
.\src\AutoTheme\AutoTheme.ps1 -Mode Sync
```

要临时强制浅色或深色，可改用 `-Mode Light` 或 `-Mode Dark`。下次计划任务同步时，仍会按当时的日程设置主题。

## 工作方式与限制

- **日出和日落时**，计划任务会根据当时的时间应用深色或浅色。登录和受支持的唤醒事件也会同步主题。
- **自动定位模式下**，登录、受支持的唤醒事件和每日刷新都可更新位置。定位失败时沿用上次有效位置，没有有效记录时暂用西安。
- **电脑睡眠期间**，计划任务不会唤醒电脑。部分应用需要刷新或重启才能显示新主题，采用独立主题设置的应用可能继续使用自己的主题。

## 卸载

```powershell
.\src\AutoTheme\Uninstall.ps1
```

该命令移除 AutoTheme 的计划任务，保留本地地点配置和当前 Windows 主题。

## 详细文档

- [AutoTheme 使用与排查指南](docs/auto-theme.md)
- [架构与计划任务设计](docs/architecture.md)
- [Windows 定位验证步骤](docs/location-probe.md)

AutoTheme 脚本在 [`src/AutoTheme/`](src/AutoTheme/)，共用的任务辅助脚本在 [`src/Common/`](src/Common/)，PowerShell 测试在 [`tests/`](tests/)。后续规划包括网络诊断、SSH/SCP 辅助工具、系统工具和开发环境配置。
