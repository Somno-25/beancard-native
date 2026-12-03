# 豆卡 BeanCard · iOS 纯原生版（v1.1.0）

为自家烘焙咖啡爱好者打造的离线 iOS 原生工具：**生豆入库 → 极速烘一炉 → 熟豆赏味追踪 → 豆卡与热敏豆签**。

豆库保存在本机。连接 Brew Guide 后，可以通过 WebDAV 读取已有豆库，离线时仍可制卡和打印。

### 连接 Brew Guide

1. 在 Brew Guide 完成一次 WebDAV 上传。
2. 打开豆卡的「设置 → Brew Guide 同步」，分别填写相同的 HTTPS 服务器地址、远程目录、用户名和应用密码。目录可以留空，也可以包含中文或多级路径。
3. 点「读取并同步豆库」，核对生豆和熟豆数量。同名记录可选关联已有本机豆子，再点「确认同步」。
4. 此后在 Brew Guide 维护库存，在豆卡手动刷新或开启「回到豆卡时自动刷新」。断开连接会清除本机保存的连接信息。

## 功能概览

- **双视图豆库（brew-guide 极简风）**：顶部仅保留「熟豆 / 生豆」，跟随系统自动切换浅色 / 深色主题（也可在设置里手动锁定）。
- **浏览与操作优先**：
  - 点开熟豆直接展示实时渲染的高清豆卡、模板/尺寸切换、导出与一键扣减克数 / 标记喝完；
  - 点开生豆直接展示标签原图、剩余库存进度、醒目的「烘一炉」按钮及历史烘焙炉次。
- **三套纯 SwiftUI 精品模板 × 五种尺寸**：
  - 模板：`纸感豆卡`、`深色档案`、`热敏豆签`（纯黑白 1-bit 高对比，专为豆袋/豆罐热敏贴纸设计），支持个人烘焙署名；
  - 尺寸：`3:4`、`1:1`、`9:16` 电子分享卡 + `50×70mm`、`40×60mm` 贴纸尺寸；
  - 导出：3x 高清 PNG（存相册 / 系统分享给微信、小红书、热敏打印机 App）+ 精确毫米矢量 PDF（AirPrint 直打）。
- **离线文档扫描 + 苹果本机 AI**：
  - 系统 `VNDocumentCameraViewController` 自动框选生豆标签并做透视纠偏，自动留存原图；
  - Vision OCR（已修复 EXIF 方向）+ Apple `FoundationModels`（`@Generable`）端侧结构化提取，规则引擎离线兜底。
- **数据安全**：本地原子写 + `.bak` 备份，支持导出/导入含照片的完整归档文件，完全兼容旧版与网页版 JSON。

## 代码结构

| 目录 | 职责 |
|---|---|
| `BeanCard/App` | `BeanCardApp` 入口、`RootView`（动态浅深主题） |
| `BeanCard/Model` | `GreenBean`、`RoastBatch`、`RoastedBean`、`CardStyle`、`AppPreferences`、`BeanPhase`、`Flavor`、`BeanDims` |
| `BeanCard/Store` | `BeanDatabase`、`StoreFile`（原子写 / 照片存储 / 含图归档）、`BeanStore`、`WebImport` |
| `BeanCard/Render` | `CardSpec`、`CardCanvasView`（三套纯 SwiftUI 模板）、`CardExporter`（PNG / 毫米 PDF / AirPrint） |
| `BeanCard/OCR` | `DocumentScanner`、`VisionOCR`、`LabelExtractor`（FoundationModels + 规则）、`LabelParser`、`LabelScanner` |
| `BeanCard/UI` | `LibraryView`、`RoastedDetailView`、`GreenDetailView`、`RoastEditor`、`ScanSheet`、`CardPreviewView`、`SettingsSheet`、`Theme`、`Components` |
| `BeanCardTests` | `LabelParserTests`、`StoreTests`（含旧 JSON 兼容、完饮扣减、含图备份、纯 SwiftUI 导出测试） |

## 安装与自签

每次推送 `main` 分支后，GitHub Actions（`macos-26`）会自动运行 `xcodegen`、编译、执行全部单测，并发布未签名 IPA 到 Releases。

1. 前往仓库 Releases 下载最新的 `BeanCard-v0.3.0.<build>-unsigned.ipa`
2. Windows/Mac 打开 Sideloadly，连线 iPhone，拖入 IPA 并用 Apple ID 签名安装
3. iPhone：设置 → 通用 → VPN 与设备管理 → 信任证书
