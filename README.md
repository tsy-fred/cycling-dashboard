# Cycling Catalog（CC）

原生 SwiftUI macOS 骑行记录看板 — 将 Garmin / WorkOutDoors 等 App 导出的 `.fit` 骑行文件拖入应用任意位置，自动解析并展示地图路线、骑行数据、通勤日历、车辆保养与 AI 分析。

> 本项目的 [Web 版本](web/) 已归档在 `web/` 目录，功能完整但不再迭代。仓库地址：[`tsy-fred/cycling-catalog`](https://github.com/tsy-fred/cycling-catalog)。

## 界面预览

以下截图由测试套件中的**虚构示例数据**自动渲染，不包含任何个人骑行记录或真实路线（无头预览环境不加载在线地图瓦片）。

### 总览地图与统计

提供左侧按月分组的骑行时间线与底部保养/通勤快捷区、顶部工具栏（AI 分析、导入/记录保养、设置），主区包含 MapKit 淡色/标准/卫星/混合底图、路线筛选、核心统计卡片、月度统计图表（支持里程 / 均速 / 次数切换）与最近骑行列表。

![Cycling Catalog 主窗口骑行总览（含侧栏、工具栏、地图、统计卡、月度图表与最近骑行）](docs/images/overview.png)

### 骑行日历与通勤

通过侧边栏直接进入日历视图，按自然日查看正式骑行与保养记录，并独立记录每日通勤里程（支持批量选择未记录工作日、覆盖单日里程与用车时间）。通勤数据保存在 `data/daily_rides.json`，不计入正式骑行统计、月度趋势或 AI 分析。

![Cycling Catalog 完整窗口 — 骑行日历与通勤记录](docs/images/calendar.png)

### 我的单车与保养

汇总车辆累计里程（正式骑行 + 日常通勤），内置日常自维护、小保养、大保养三类提醒规则，按里程、日期与骑行小时自动计算剩余周期与到期状态，支持记录/补录保养历史。

![Cycling Catalog 完整窗口 — 我的单车与保养提醒](docs/images/bike.png)

### 设置面板

统一管理外观主题（自动 / 明亮 / 暗调）、日常通勤默认距离、侧边栏保养提醒、保养周期、AI 服务（OpenAI / 本地 Ollama）与数据目录快捷操作。

![Cycling Catalog 设置窗口](docs/images/preferences.png)

## 版本说明

本应用采用**交付日期 + 长期递增 Build** 的版本格式：

```text
vYYYYMMDD · Build N
```

- `vYYYYMMDD` 表示生成交付包当天的本地日期，`Build N` 为长期递增的正整数（跨日、跨年不清零）。
- 日常开发、文档修改、单元测试和普通调试编译不分配新 Build；只有生成新的对外或自用交付包时才递增。
- 历史版本记录见 [docs/RELEASE-NOTES.md](docs/RELEASE-NOTES.md)，原生版实现约定见 [docs/IMPLEMENTATION.md](docs/IMPLEMENTATION.md)。

## 功能一览

| 功能 | 说明 |
|------|------|
| 地图首屏 | 进入即见所有路线总览，MapKit 淡色/标准/卫星/混合底图 |
| 统计卡片 | 里程、移动时间、均速、极速、爬升、消耗、平均心率与骑行次数一目了然 |
| 月度图表 | 分段切换月度里程（柱状）、均速（折线）与骑行次数（柱状），自动高亮峰值月份 |
| 骑行日历与通勤 | 按月查看骑行/保养标记，独立管理每日通勤里程 |
| 智能路线命名 | 自动识别起点终点，三种命名模式 + 地标辅助 |
| 绕圈检测 | 起点终点相同时自动进入绕圈模式，途经点标记 + 圈数统计 |
| 路线对比 | 选中同路线所有骑行，统一缩放聚焦与趋势对比 |
| 排序筛选 | 骑行列表按日期/距离/均速/爬升排序，统计区按月筛选 |
| 深色模式 | 跟随系统或手动切换明亮 / 暗调主题 |
| 我的单车与保养 | 正式骑行 + 通勤总里程、三类保养提醒、到期提示与历史补录 |
| 保养设置 | 可配置干性油/湿性油/蜡性润滑周期、项目启用状态、侧边栏显示和主题 |
| 分享图导出 | 1:1 / 3:4 比例，5 预设渐变 + 纯色 + 自定义背景 |
| Obsidian 同步 | `Cmd+Shift+S` 一键同步到知识库 |
| AI 骑行分析 | 原生检查器侧栏，支持单次评价、多条对比与连续追问（OpenAI 或本地 Ollama） |

## 安装与快速开始

系统要求：**macOS 14 (Sonoma)** 或更高版本。

### 方式一：下载 DMG 安装

1. 前往 [GitHub Releases](https://github.com/tsy-fred/cycling-catalog/releases) 下载最新的 `.dmg` 安装包。
2. 打开 `.dmg`，将 **Cycling Catalog.app** 拖入 `/Applications`。
3. 首次启动后，通过菜单栏「项目 > 选择项目文件夹」（`Cmd+P`）指向包含 `data/` 的数据目录。

### 方式二：本地从源码构建

```bash
git clone https://github.com/tsy-fred/cycling-catalog.git
cd cycling-catalog/CyclingDashboard

# 日常验收（增量 Debug 编译）
./build-app.sh debug

# 构建 Release App
./build-app.sh

# 从 Finder 或终端打开
open ".build/release/Cycling Catalog.app"
```

也可用 Xcode 直接打开 `CyclingDashboard/Package.swift`，使用 `Cmd+R` 增量编译或调试 SwiftUI 预览。

### 保养提醒说明

主界面侧边栏底部会显示已启用且选择展示的保养项目，包含进度条与剩余周期状态；点击可进入「我的单车」查看完整提醒与保养历史。

- 右上角「+」菜单可选择「记录保养」或「导入 FIT 文件」，记录保养支持补录历史时间。
- 默认内置三类项目：日常自维护、小保养（车店周期服务）、大保养（长期全面维护）。
- 设置中可选择干性油、湿性油或蜡性润滑，分别调整链条润滑提醒间隔，并单独控制启用状态与侧边栏显示。
- 第一次使用且尚未记录真实保养时，周期从第一条用车记录的时间开始计算。
- 保养数据保存在 `data/maintenance.json`，通勤数据保存在 `data/daily_rides.json`，均不会修改已有的 `data/rides.json`。

### AI 分析配置

主看板工具栏和骑行详情都提供「AI 分析」入口。点击后会在数据区右侧打开原生检查器边栏；可选择或更换主骑行，并继续添加其他路线、日期的骑行作为对比。所有配置统一位于系统「设置 > AI」：

- **OpenAI**：填写 API Key 后可点击「获取模型」，从账号可用列表中选择；密钥只保存在 macOS 钥匙串。
- **Ollama**：先执行 `ollama pull qwen3:8b` 并启动 Ollama，再切换到「Ollama（本地）」；不需要 API Key。

应用发送 FIT 解析后的骑行汇总与时序统计，不上传原始 FIT 或 Markdown 文件。「包含路线位置」开启时会额外发送最多 32 个抽样 GPS 点及对应传感器值。AI 回复可复制或保存为归属于主骑行的长期笔记。接口和提示词设计见 [docs/AI_ANALYSIS.md](docs/AI_ANALYSIS.md)。

## 开发与测试

日常修改后运行一次完整验收：

```bash
cd CyclingDashboard
./verify-app.sh
```

该脚本会先运行 Python 与 Swift 自动测试，再生成调试版 `.build/debug/Cycling Catalog.app`。

单独渲染虚构示例数据的 UI 预览图：

```bash
cd CyclingDashboard
mkdir -p /tmp/cc-readme-preview
CYCLING_PREVIEW_DIR=/tmp/cc-readme-preview swift test --filter AppearancePreviewTests
```

在 Xcode 中：

- `Cmd+U`：运行全部自动测试
- `Cmd+R`：编译并启动应用，进行界面验收

自动测试覆盖核心算法、旧版 JSON 兼容、三类保养规则迁移、保养周期计算、通勤与车辆里程、圈数优先级、骑行排序及路线趋势数据。地图交互、FIT 导入、保养记录、重命名、删除和分享仍需在发布前人工走查。

## 打包 DMG

```bash
cd CyclingDashboard
./package-dmg.sh
```

脚本会构建自带图标的 Release App，并生成 `.build/Cycling Catalog-macOS.dmg`。

当前工程是 Swift Package，Xcode 的 Archive 会将它视为可执行程序归档到 `Products/usr/local/bin`，不会自动生成标准 macOS App 或 DMG。日常开发仍可使用 Xcode；发布时使用上述脚本。

## 项目结构

```text
cycling-catalog/
├── CyclingDashboard/              # macOS 应用主工程（Swift Package）
│   ├── Package.swift
│   ├── Assets/AppIcon.png         # 应用图标母图
│   ├── Tests/                     # XCTest 自动测试（含虚构数据预览测试）
│   ├── Sources/
│   │   └── CyclingDashboard/
│   │       ├── App.swift                  # 入口 + 菜单栏 + 快捷键
│   │       ├── DashboardView.swift        # 主布局与导航框架
│   │       ├── SidebarView.swift          # 侧边栏（总览/日历/单车/保养）
│   │       ├── MapView.swift              # MapKit 总览地图
│   │       ├── RideMapView.swift          # 骑行详情地图
│   │       ├── ImportView.swift           # .fit 导入
│   │       ├── StatsSection.swift         # 统计卡片
│   │       ├── MonthlyChartView.swift     # 月度图表
│   │       ├── RideDetailView.swift       # 骑行详情
│   │       ├── Vehicle.swift              # 通勤与车辆里程模型
│   │       ├── VehicleViews.swift         # 骑行日历与我的单车视图
│   │       ├── AIAnalysisView.swift       # AI 分析检查器侧栏
│   │       ├── AIService.swift            # OpenAI / Ollama 请求层
│   │       ├── AISettingsView.swift       # AI 设置页
│   │       ├── DataStore.swift            # 数据层
│   │       ├── Models.swift               # 数据模型
│   │       ├── CoordinateTransform.swift  # WGS-84 ←→ GCJ-02
│   │       ├── Theme.swift                # 主题与配色 token
│   │       ├── MaintenanceModels.swift    # 保养规则、周期和数据模型
│   │       ├── MaintenanceSection.swift   # 侧边栏保养提醒
│   │       ├── MaintenanceRecordView.swift # 记录保养
│   │       ├── SettingsView.swift         # 通用、保养和数据设置
│   │       ├── Utils.swift                # 工具函数
│   │       └── ...
│   ├── build-app.sh               # 构建 .app（debug / release）
│   ├── package-dmg.sh             # 打包 .dmg
│   └── verify-app.sh              # 自动测试 + 调试构建
├── docs/
│   ├── images/                    # README 展示截图（虚构示例数据）
│   ├── AI_ANALYSIS.md             # AI 分析说明
│   ├── IMPLEMENTATION.md          # 原生版实现参考
│   └── RELEASE-NOTES.md           # 历史验收与交付记录
├── web/                           # 已归档浏览器版（不再迭代）
├── scripts/                       # FIT 解析与 Obsidian 同步脚本
├── data/                          # 本地个人数据（已 gitignore）
│   ├── rides.json                 # 正式骑行数据
│   ├── daily_rides.json           # 每日通勤数据
│   ├── locations.json             # 地标列表
│   └── maintenance.json           # 保养记录与提醒设置
└── config.example.json            # 配置模板
```

## 技术栈

| 层 | 技术 |
|:---|:---|
| 语言 | Swift 6 |
| UI | SwiftUI |
| 地图 | MapKit |
| 图表 | Swift Charts |
| 数据 | JSON（本地文件，写入前自动保留 `.backup`） |
| .fit 解析 | Python `fitparse`（桥接 `scripts/parse_fit.py`） |
| 地理编码 | OpenStreetMap Nominatim API |

## .fit 文件兼容性

| App | 状态 |
|:---|:---:|
| WorkOutDoors (iOS) | 完整支持 |
| Garmin Connect | 标准 FIT 协议 |
| Wahoo Fitness | 同上 |
| Strava 导出 | 同上 |

## 致谢

本项目始于 2026 年 5 月的一个浏览器原型，经多轮迭代演进为原生 macOS 应用。全程由 AI 对话驱动（Vibe Coding），零手工编码。Web 原型源码保留在 `web/` 目录供参考。

## 许可

MIT
