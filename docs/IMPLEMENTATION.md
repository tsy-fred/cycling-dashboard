# 骑行看板实现参考

路径和命令以仓库根目录为起点。

## Structure

```
cycling-dashboard/
├── CyclingDashboard/    # SwiftUI macOS app（主线）
│   ├── Package.swift
│   ├── Sources/
│   │   └── CyclingDashboard/
│   └── build-app.sh
├── web/                 # 浏览器版（已归档，不再迭代）
│   ├── server.py        # HTTP 服务器，所有 API 路由
│   ├── start.command    # 双击启动
│   ├── index.html       # 看板单页
│   ├── js/
│   │   ├── app.js       # 入口/上传/设置/算法
│   │   ├── charts.js    # Chart.js 图表渲染
│   │   ├── map.js       # Leaflet 地图/轨迹/热力图
│   │   ├── export.js    # 图片分享图 Canvas 导出
│   │   ├── locations.js # 地标管理/聚类
│   │   └── storage.js   # rides.json 加载器
│   ├── css/style.css
│   └── package.json     # fit-parser-bundle 构建
├── data/
│   ├── rides.json       # 所有骑行数据（本地个人数据，gitignore）
│   └── locations.json   # 地标列表
├── __processed__/       # 已归档 .fit（gitignore）
├── scripts/
│   ├── parse_fit.py     # FIT → JSON（只读）
│   ├── process_fit.py   # 批量导入
│   ├── merge_fit.py     # 合并断开骑行
│   └── sync_obsidian.py # 同步到 Obsidian
└── config.example.json  # 配置模板
```

## Tech Stack

| 层 | 选型 |
|---|---|
| macOS app | Swift 6 + SwiftUI |
| 地图（macOS） | MapKit |
| 图表（macOS） | Swift Charts |
| 数据（macOS） | SwiftData / JSON |
| 后端 | Python 3 + http.server |
| 前端 | 原生 ES Module |
| 地图 | Leaflet 1.9 + CARTO |
| 图表 | Chart.js 4.4.7 |
| FIT 解析（macOS） | Python fitparse（复用 `scripts/parse_fit.py`） |
| FIT 解析（浏览器） | fit-file-parser（`npm run build`） |
| FIT 解析（Python） | fitparse（只读） |
| 地理编码 | OpenStreetMap Nominatim |

## 0.5.0 原生界面与车辆里程

- 用户选定 A 版导航框架，要求强化橙色主题与交互细节。保留 NavigationSplitView、浅色地图和系统字体，重点操作、选择状态、里程和保养进度统一使用橙色层级。日历和我的单车在侧栏直接进入，AI 使用原生检查器。
- 通勤独立存入 data/daily_rides.json，每个本地自然日一条，初始 4 km，可在「设置 → 通用 → 日常通勤」修改，侧栏和日历共享 dailyKm，历史里程不随默认值改变。日历按天覆盖，可设用车时间；有 FIT 的日期提示核对。通勤不进入正式骑行、运动趋势、AI 或骑行时长。
- 保养里程按时间重算，同一时刻计入基准。maintenance.json 的 history 保存真实保养，旧文件只能恢复每项末次完成。timerRestarted 标识主动重新计时，未完成项目从第一条用车起算。历史补记早于现基准时只追加历史。
- 骑行、地标、通勤和保养文件写入前各保留上一版 .backup。手动恢复时退出应用，另存当前文件后将对应备份复制回原文件名。旧版本写入会丢弃新增的保养字段。
- 图标以 CyclingDashboard/Assets/AppIcon.png 为母图构建，禁止恢复旧的蓝绿自行车绘制逻辑。测试可指定已存在的 CYCLING_PREVIEW_DIR 目录渲染 SwiftUI 模拟数据组件供检查。
- 尚待实机验收侧栏与日历、拖入 FIT、AI 真服务、深浅色及窄窗口。后续方向包括曲线分段联动、流式分析、长期趋势与日志。

## macOS UI 实现约定

- 详情曲线先按已存储的完整轨迹计算累计距离，再抽样至最多 120 点并保留首尾；横轴终点使用轨迹累计距离（可能与 FIT 汇总里程略有差异），不扩展到整刻度。曲线卡片高度随内容增长。
- 工具栏使用单色 SF Symbols 原生矢量图标及悬停说明；详情返回在左侧导航位，右侧按 AI/分享/更多/设置排列；总览按 AI/添加/设置排列。绕圈、改名、删除放在更多菜单，删除在分隔线后并确认。设置始终在最右侧，与原生设置窗口/⌘ , 共用入口；保养区域不重复放置设置入口。
- 外观和保养配置即时保存；AI 服务/地址/模型/密钥/位置选项统一为草稿，保存才生效，支持还原和未保存提示。读取凭证失败时不能保存，保存先写钥匙串再写其他配置。保养重新计时仅重设当前基线，不标记为真实完成；重新计时及自定义项目删除均有确认。
- 导入弹窗通过 `ImportRequest` 和 `.sheet(item:)` 一起传递文件；解析及地点提示用请求 ID 隔离，换文件或关闭弹窗后忽略旧结果。
- 日期排序统一使用日期 + 开始时间 + ID；路线趋势图用骑行 ID 定位横轴，日期只作标签，避免同日/跨年分类重合。详情按骑行 ID 重建视图并同步存储记录。
- 地图默认 MapKit 淡色底图（muted emphasis，隐藏 POI），轨迹彩色加粗并加白色描边，不对整个地图去饱和；筛选路线时只绘制该路线。详情地图采用同样底图。
- 总览地图缓存投影后的 MKPolyline，仅在骑行记录变化时重建；详情使用原生 MKMapView 保留覆盖物和相机，滚轮交给外层页面，拖动仍可平移地图。
- 详情趋势区页头固定显示 240 pt 地图；各曲线悬停/点击/拖动共用完整轨迹最近点索引，显示对齐竖虚线、数值及地图圆点，联动不重置相机。图表仍按最多 120 点显示，定位使用完整轨迹累计距离。已通过三图/四图点击及拖动联动、详情地图平移和滚轮验收；真实鼠标悬停及持续拖动流畅度待人工体验，未测帧率。
- 详情曲线对缺失心率/踏频断线，零速度/真实零踏频保留，采用线性连接；新 FIT 导入用 null 保存缺失踏频，累计爬升优先采用设备 total_ascent（回退为正向海拔差和），GPS 最多 500 点并保留首尾。不回写历史 rides.json。

## 归档 Web 版

仅在维护归档或核对兼容性时使用，日常开发以原生版为准。

## Quick Start (Web)

```bash
cd web
pip3 install -r requirements.txt   # fitparse + certifi
npm install && npm run build       # fit-parser-bundle
python3 server.py                  # http://localhost:8080
```

## Server API

| 方法 | 路径 | 用途 |
|---|---|---|
| GET | `/config` | 读配置 |
| POST | `/config` | 写配置 |
| GET | `/locations` | 读地标 |
| POST | `/save` | 保存 rides.json |
| POST | `/upload` | 上传 .fit |
| GET | `/strava/connect` | OAuth 跳转 |
| POST | `/strava/upload` | 上传到 Strava |

4. 浏览器端 .fit >10MB 自动回退到服务端解析
