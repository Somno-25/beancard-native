# 豆卡 · 原生 iOS（SwiftUI）

生豆 → 烘焙 → 熟豆 → 卡片。这是原生实现，**不是 WKWebView 套壳**：
除了「把一张卡画出来」那一步交给 WebKit，其余全部是 SwiftUI + Swift。

## 为什么还留着 WebView

三套模板的排版规则（按 token 折行、标点避头尾、两行均衡、字号自适应缩）调了很久，
在网页版里已经验证过 27 张卡、386 个文字节点不越界不重叠。重写成 SwiftUI 的
`Canvas` 等于把这些坑再踩一遍，而且打印/导出的字体度量对不上。

所以分工是：

- **WebView**：只接收 `{template, size, payload}`，跑 `window.__bean.buildSVG()`，画一张 SVG，截图导出。
- **其余全部原生**：列表、搜索、筛选、表单、相册、相机、OCR、存储、JSON 导入导出。

`BeanCard/Resources/card/` 里的 `card.html` + `card.js` 由
`node tools/extract-card-js.js` 从网页原型里抽出来，**别手改**；改模板请改
`../prototype.html` 后重新抽。

## 目录

| 路径 | 内容 |
|---|---|
| `BeanCard/App` | 入口、根视图 |
| `BeanCard/Model` | 生豆/熟豆/烘焙记录、风味、五维、阶段计算 |
| `BeanCard/Store` | 存档、迁移、原子写、JSON 导入导出 |
| `BeanCard/Render` | `CardSpec`（数据→卡片字段）、`CardPayload`（→ JS 的 JSON）、`CardRenderer`（WebView + 截图） |
| `BeanCard/OCR` | Vision 识别 + 本地词表解析（不联网） |
| `BeanCard/UI` | 主题、列表、三个编辑页、拍照录入、设置 |
| `BeanCardTests` | 13 个单测：解析、存档、阶段边界、导入重连外键 |
| `tools/extract-card-js.js` | 从网页原型抽出卡片渲染脚本 |

## 界面怎么来的

抄的是 brew-guide 的调子，不是抄像素：

- 深灰底 `#171717`，层次靠 `#1B1B1B` / `#202020` / `#262626` 三级面板。
- 分隔线是 7% 白的发丝线，不用 `Divider()`（默认太亮）。
- 字号只有 11 / 12 / 13 / 15 四档，数字一律等宽。
- 颜色只做状态：养豆琥珀、赏味绿、衰退红、生豆蓝。大面积永远只有中性灰。
- 底部操作栏：发丝线上边框 + 中间短竖线分隔两个动作，和 brew-guide 一致。
- 详情不跳页面，全是 sheet。

## 跑起来

```bash
brew install xcodegen
xcodegen generate          # 生成 BeanCard.xcodeproj
open BeanCard.xcodeproj
```

或者直接 push，GitHub Actions（`.github/workflows/build-native.yml`）会编译、跑单测，
并打出未签名 IPA 挂到 Release 上。本机没有 Xcode，所以**编译只能靠 CI 验证**。

## 装到手机上（自签）

1. 打开 <https://github.com/Yan-nian/beancard-native/releases/latest>，下载 `BeanCard-v*-unsigned.ipa`。
2. Windows 装 [Sideloadly](https://sideloadly.io/)，iPhone 用数据线连上（首次要先在手机上「信任此电脑」）。
3. 把 ipa 拖进 Sideloadly，Apple ID 填自己的（免费账号即可），点 Start。
4. 手机上：设置 → 通用 → VPN 与设备管理 → 信任你的开发者证书。
5. 免费账号签名 **7 天过期**，过期后重复第 3 步；用付费开发者账号则是 1 年。

> 也能用 AltStore / TrollStore（后者需要特定系统版本）。数据都在 App 沙盒里，
> **重签覆盖安装不会丢数据，删掉 App 会丢**——所以设置页的「导出 JSON」要偶尔点一次。

## 已知限制

- 最低 iOS 17.0（用了 `@Observable` 与 `PhotosPicker`）。
- 卡片导出走 WebView 截图，2x 输出 1200×1600；3x 打印精度还没做。
- OCR 只做整张标签，没有透视矫正；标签弯曲或反光时识别率会掉。
- 五维全为 0 时卡面不画结构块（不编数据），这时卡上会留一块空白。
