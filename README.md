# 豆卡 · iOS 原生（SwiftUI）

这是「真 App」的骨架：**先只有数据层 + 文件结构**，界面等你确认后再写。

和 `../ipa/` 那个壳的区别：

| | `ipa/`（套壳） | `ios-native/`（这个） |
|---|---|---|
| 界面 | 整个 App 是一个 WKWebView 加载网页 | SwiftUI 原生视图 |
| 卡片渲染 | 网页画完整个界面 | 只有卡片那一块用 WKWebView 渲染 SVG |
| 导出 PNG | `<a download>` 不触发，用不了 | CoreGraphics 生成 → `PHPhotoLibrary` 存相册 |
| 数据 | 网页 localStorage | 应用沙盒里的 JSON 文件 + 原子写 + 备份 |
| 拍照识别 | 桥接 Vision | 直接 `Vision` + 纯 Swift 解析 |

---

## 1. 文件结构

```
ios-native/
├── README.md                        ← 本文件
├── project.yml                      ← XcodeGen 工程描述（CI 里生成 .xcodeproj）
├── BeanCard/
│   ├── App/
│   │   ├── BeanCardApp.swift        ← @main，只做注入
│   │   └── RootView.swift           ← 占位视图（确认结构后替换成三栏）
│   ├── Model/                       ← 纯值类型，不 import SwiftUI
│   │   ├── GreenBean.swift          ← 生豆
│   │   ├── RoastBatch.swift         ← 一次烘焙（入豆/出豆/失重率/成本）
│   │   ├── RoastedBean.swift        ← 熟豆
│   │   ├── BeanPhase.swift          ← 养豆 / 赏味 / 衰退 + 剩余天数
│   │   ├── Flavor.swift             ← 风味词表与配色
│   │   └── CardStyle.swift          ← 模板 × 尺寸 × 五维定义
│   ├── Store/
│   │   ├── BeanDatabase.swift       ← 三张表 + schema 版本 + 迁移
│   │   ├── StoreFile.swift          ← 磁盘读写（原子写 + .bak + 导入导出）
│   │   └── BeanStore.swift          ← @Observable 单一数据源 + CRUD
│   ├── Render/
│   │   ├── CardSpec.swift           ← 熟豆+生豆 → 卡面数据（唯一的换算处）
│   │   └── CardPayload.swift        ← 给 JS 模板的 JSON 形状（和网页 v2 对齐）
│   ├── OCR/
│   │   ├── LabelParser.swift        ← 纯函数：文字 → 字段（可单测）
│   │   ├── VisionOCR.swift          ← Vision 封装，async/await
│   │   └── LabelScanner.swift       ← 拍照 → 文字 → 字段
│   └── Support/
│       ├── Info.plist
│       └── Assets.xcassets/         ← 图标 + AccentColor
├── BeanCardTests/
│   ├── LabelParserTests.swift       ← 用真实标签文字做用例
│   └── StoreTests.swift             ← 增删改、迁移、坏文件容错
└── .github/workflows/build-native.yml  （在仓库根，见 §5）
```

**分层规则（只有三条）：**

1. `Model/` 不 import SwiftUI、不碰磁盘、不知道 UI 存在。
2. `Render/` 只做「数据 → 卡面数据」的换算，不画像素。
3. `Store/` 是唯一写文件的地方；视图永远通过 `BeanStore` 改数据。

## 2. 数据层设计

### 2.1 三张表，不是一张

网页 v2 用的是 `green / roasts / roasted` 三张表加外键。原生照抄，理由一样：**一次烘焙同时改两支豆**（生豆扣库存、熟豆新增），放一张表里就得靠字段猜。

```swift
struct BeanDatabase: Codable {
    var schema = 2
    var greens: [GreenBean] = []
    var roasts: [RoastBatch] = []
    var roasted: [RoastedBean] = []
}
```

### 2.2 为什么是 JSON 不是 Core Data / SwiftData

- **可读、可 diff、可导入导出**：出问题能直接看文件，换机/换端（以后安卓）就是拷一个 JSON。
- 数据量小：一个人几百支豆，全量加载十几 KB，`SwiftData` 的迁移成本反而是负担。
- **失败可恢复**：原子写 + 每次写前留 `.bak`，比数据库损坏好救。

代价：没有增量查询、并发写要自己串行化。这个 App 两个都不需要。

### 2.3 阶段（养豆/赏味/衰退）算在 Model 里

经验值，按烘焙度给窗口期，**不是**业务规则外的魔法数字：

| 烘焙度 | 养豆 | 赏味 | 之后 |
|---|---|---|---|
| 浅烘 | 7 天 | 7–45 天 | 衰退 |
| 中烘 | 5 天 | 5–35 天 | 衰退 |
| 深烘 | 3 天 | 3–25 天 | 衰退 |

`BeanPhase.of(roastDate:level:now:)` 是纯函数，测试直接调。

### 2.4 卡面数据只有一个换算入口

`CardSpec.init(roasted:green:)` 把熟豆 + 关联生豆拍平成模板需要的字段（产区回溯、海拔没填就取生豆的、风味取熟豆没填则取生豆的偏好）。

```swift
struct CardSpec {
    var name, nameEn, country, region, farm: String
    var altitude: String, variety: String, process: String
    var roast: String, dateText: String, weightText: String
    var priceText: String
    var score: Double
    var flavors: [String]
    var dims: [Double]        // 酸质/甜感/醇厚度/余韵/干净度
    var story: String
    var style: CardStyle
}
```

界面只认 `CardSpec`，不认 `RoastedBean`。这样以后加「同一支豆出三种卡」只是换 `style`。

## 3. 渲染路线（重要取舍）

**第一阶段：卡片用局部 WKWebView 渲染 SVG。**

- 复用已经调好的三套模板（`prototype.html` 里的 `paper/chroma/archive`），不重写排版。
- 把 `CardSpec` 编成 JSON 传进去，调 `buildSVG()` 拿字符串，`WKWebView.loadHTMLString` 显示。
- 导出的矢量 SVG 同时给 CoreGraphics 出 PNG。

**第二阶段（可选）：纯 SwiftUI 画卡。** 等到「想在卡上加拖拽/实时字体」时再做，那时模板已经稳定，重写一次成本可控。

看起来是「混血」，但这正是为了不在排版上重新踩一遍坑。整个 App 仍然只有一张卡是 WebView。

## 4. 现在写了什么、没写什么

**写了（数据层，可直接编译）：**
- 三个模型 + 阶段计算 + 风味词表 + 模板/尺寸枚举
- `BeanDatabase`（含 schema 2、v1 扁平数组迁移）
- `StoreFile`（原子写、`.bak`、导入导出、坏文件返回空库而不是崩）
- `BeanStore`（`@Observable`，CRUD，生豆→烘焙→熟豆的原子操作）
- `CardSpec` / `CardPayload`
- `LabelParser`（离线规则：产区/品种/处理法/海拔/批次/生豆商/含水率/密度/风味）+ `VisionOCR` + `LabelScanner`

**没写（等你确认）：**
- 三栏界面（生豆/烘焙/熟豆）、表单、抽屉
- 卡片 WebView 容器、导出相册
- 相机拍照页

## 5. 怎么验证它能编译

本机没有 Xcode，所以走 GitHub Actions（`macos-15` + XcodeGen + `xcodebuild build`，不签名）：

```
push → build-native.yml → xcodebuild -scheme BeanCard -destination 'generic/platform=iOS Simulator'
```

红了就说明我写的 Swift 有问题，我修到绿为止——**这就是「没 Mac 也能验证编译」的办法**。

## 6. 需要你拍板的两件事

1. **最低 iOS 版本**：我按 **iOS 17** 写（`@Observable` 要求 17）。你的手机如果是 iOS 17 以下，就得把 `@Observable` 换成 `ObservableObject`+`@Published`。
2. **卡片渲染先混血还是一步到位原生**：我建议先混血（复用模板），你如果介意「App 里还藏着网页」，那就直接上原生排版的第二阶段。
