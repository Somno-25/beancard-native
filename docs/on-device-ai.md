# 能不能用苹果本地 AI 读标签

结论先说：**能，但不是「调个接口」那么简单，有四道门，而且我们现在这道都还没过。**

---

## 1. 苹果给的是什么

iOS 26 起有 **Foundation Models** 框架：App 可以直接调用设备上那个驱动 Apple Intelligence 的模型，离线、免费、不上传。

```swift
import FoundationModels

let session = LanguageModelSession()
let r = try await session.respond(to: "把这段标签文字拆成字段")
```

iOS 27 又加了两样对「拍标签」关键的东西：

1. **图片输入**：`Attachment(image).label("label")`，可传 `UIImage`/`CGImage`/`CIImage`/`CVPixelBuffer`；
2. **`OCRTool`**：Vision 提供的系统工具，挂到会话上，模型需要文字时自己调它取词——不用我们先 `RecognizeTextRequest` 再拼字符串。

官方教程里的完整用法（书封识别，和豆袋标签是同一类问题）：

```swift
let session = LanguageModelSession(
    model: .default,
    tools: [OCRTool(name: "readLabel", description: "Read the printed text on a coffee label.")],
    instructions: "只写包装上印着的内容，不要编。"
)

@Generable
struct LabelFields {
    @Guide(description: "豆名，包装上最大的那行中文") var name: String
    @Guide(description: "产区，如 耶加雪菲") var region: String
    @Guide(description: "海拔，带单位") var altitude: String
}

let out = try await session.respond(generating: LabelFields.self) {
    "读这张标签，用 readLabel。只填印出来的信息。"
    Attachment(image).label("coffee label")
}.content
```

`@Generable` + `@Guide` 的意思是：**模型必须按这个 Swift 结构返回**，不用我们解析 JSON、不用正则。这一步正好顶替 `LabelParser` 里那一堆词表和优先级。

---

## 2. 四道门

| 门 | 要求 | 我们现在 |
|---|---|---|
| 系统 | 文本能力 iOS 26+；**图片输入与 OCRTool 要 iOS 27+** | 部署目标 iOS 17.0，得用 `@available` 分支 |
| 机型 | Apple Intelligence 机型：A17 Pro / A18 及以上（iPhone 15 Pro、16 全系、17 全系） | 取决于你手上这台 |
| 开关与地区 | 设置里 Apple Intelligence 必须打开；国行 11-04 起开发者 Beta，**12 月随 iOS 27.3 正式**，基座是「苹果本地模型 + 阿里千问」 | 国行现在多半是 Beta 或尚未开 |
| 构建 SDK | 编译这台 App 的 Xcode 必须有 FoundationModels / OCRTool 的 SDK | **实测：现在的包是用 `iPhoneOS18.5.sdk` 编的（macos-15 默认 Xcode 16.4），这个 SDK 里根本没有 FoundationModels** |

第四道门最容易漏：代码写了 `@available(iOS 26)`，但 CI 用旧 Xcode 编译，`#if canImport(FoundationModels)` 直接为假，**整个分支被编译掉**——你在 iPhone 上装的包，永远是「AI 不可用」。

所以真要上，第一步不是写调用，是**把 CI 换成带 Xcode 27 SDK 的镜像**（GitHub 已有 `xcode-27` 这个 runner label，`macos-26` 基线是 Xcode 26）。换镜像会牵动现有 13 项单测和出包流程，要单独验一轮。

---

## 3. 三条可落地的路线

### A. 全图多模态（最好，门槛最高）

`Attachment(image)` + `OCRTool` + `@Generable`，一步出结构化字段。需要 iOS 27 + 支持的机型 + 开着的 Apple Intelligence + Xcode 27 编译。

- 优点：透视歪了、反光、双语混排都能靠模型自己理解，不用我们做图像预处理。
- 缺点：`OCRTool` **模拟器不可用**，只能真机调；国行能不能用要等 12 月正式版；灰度期用户会看到「不可用」。

### B. 文本结构化（现在就能用，性价比最高）

我们自己用 Vision 出文字（已经在做，还做了行聚类），然后**把这段乱文字交给本地文本模型**抽字段：

```swift
let session = LanguageModelSession(instructions: "从OCR文本里抽字段，抽不到就留空，不许猜。")
let f = try await session.respond(generating: LabelFields.self) {
    "OCR 原文：\n\(visionText)"
}.content
```

- 只需要 iOS 26 + 机型支持，**不需要 Xcode 27 的图像 API**（但仍需能编译 FoundationModels 的 SDK）。
- 它治的正是现在最疼的部分：正则抽不出「批次号在第二行、海拔写在括号里、生豆商和产区挤在一行」这种混乱。
- 图像质量的活仍由 Vision 干，模型只负责「把一堆词归位」，这是语言模型的强项。

### C. 规则解析（现状，永远保留）

`LabelParser` 继续做兜底：AI 不可用、超时、返回空，都退回规则。**不要删**——它是离线、零延迟、结果可预测的那条路。

### D. 云模型（不在这次讨论里）

要联网、要 key、要花钱、图片出本机。之前分析过，¥0.001/张，但不是现在该走的路。

---

## 4. 建议

**先做 B，把 A 留成「设备支持就自动升级」的那一档。**

理由：

1. B 的收益有 80%，成本是 A 的三分之一：不用碰图像管线，`@Generable` 直接吃 Vision 的文字。
2. B 对国行友好：文本能力 iOS 26 就有，等 12 月正式版也不影响你现在自用。
3. A 的坑在灰度期：模拟器跑不了、国行未正式、机型不够就整块不可用——这个体验比「少一点智能」更糟。
4. 两者共用同一个出口：一个 `LabelExtractor` 协议，`RuleExtractor` / `LocalAIExtractor` / 未来 `VisionAIExtractor`。UI 只认「识别结果 + 用了哪条路」，设置页显示当前走的是哪条。

具体形态：

```
拍照 → Vision（放大/对比度/行聚类）
     → 有本地模型？ → @Generable 抽字段（1–3 秒）
     → 没有/失败？ → LabelParser 规则
     → 都给用户一张可改的草稿（已经在做）
```

设置里加一行「本机 AI：可用 / 不可用（原因）」，用 `SystemLanguageModel.default.availability` 直接读，比任何文档都准：

```swift
switch SystemLanguageModel.default.availability {
case .available:                        "可用"
case .unavailable(.deviceNotEligible):  "这台设备不支持"
case .unavailable(.appleIntelligenceNotEnabled): "Apple Intelligence 未开启"
case .unavailable(.modelNotReady):      "模型还在下载"
}
```

---

## 5. 真要动手的话，顺序

1. CI 换 `macos-26` / `xcode-27` 镜像，跑通现有 13 项单测 + 出包（独立一步，先不加 AI 代码）。
2. 加 `LabelExtractor` 协议，把现有 `LabelParser` 包成 `RuleExtractor`（纯重构，行为不变）。
3. 加 `LocalAIExtractor`：`#if canImport(FoundationModels)` + `@available(iOS 26, *)`，文本路径，超时 8 秒，失败回落规则。
4. 设置页加可用性探针；扫描结果页显示「识别：本机 AI / 规则」。
5. A 档（图像）等 12 月国行正式后再开，`@available(iOS 27, *)` 单独一分支。

---

## 6. 不确定的地方（别当已知）

- 国行第三方 App 能否调用 Foundation Models，官方没有明文，只能真机试。11-04 的 Beta 是给开发者的，但「开发者能测」不等于「第三方 App 能调」。
- `supportsLocale` 对中文的处理：文本模型支持 zh-Hans 是明确的，但字段抽取的准确率没有公开基准，得拿你自己的豆袋实测。
- 本地模型有上下文上限（约 4K token），整张标签的文字远小于这个数，不构成限制。


---

## 7. 当前实现状态（2026-11-21）

已经写进代码的部分：

- `BeanCard/OCR/LabelExtractor.swift`：统一的识别入口。顺序是
  **图 → (iOS 27) 交给模型读 → (否则) Vision 读字 + 模型归位 → (都不行) 规则**。
  `LabelDraft.engine` 记下这次用的是哪条路，扫描结果页顶部直接显示「本机 AI · 命中 9 项」。
- `LabelFields`（`@Generable`）：13 个字段 + 风味数组，每个都带 `@Guide` 说明「只填印出来的、不确定留空」。
- `AIStatusProbe`：设置页多了一行「本机 AI：可用 / 这台设备不支持 / Apple Intelligence 未开启 / 模型还在下载 / 这个包不含 AI（SDK 太旧）」。
- CI 从 `macos-15` 换到 `macos-26`（构建日志里会打印 Xcode 版本与 SDK，先确认 SDK ≥ 26）。

暂时没打开的部分：

- **iOS 27 的整图路径**（`Attachment(image)` + `OCRTool`）写在 `#if BEANCARD_AI_IMAGE` 里，默认不编。
  原因很实际：这些符号要 Xcode 27 的 SDK，而 `macos-26` 自带的是 Xcode 26。
  等 CI 确认有 Xcode 27（或手动在 project.yml 加 `BEANCARD_AI_IMAGE`），再开这一个开关即可，其余代码不动。

为什么先上文本路径：难的是「把一堆词归位」，不是「认字」。Vision 认字已经够用（还做了放大、对比度、行聚类），
把归位交给 `@Generable`，收益的 80% 到手，且 iOS 26 就能跑。
