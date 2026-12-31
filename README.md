# Dolphy iOS（简体中文 · Enhanced 移植版）

Dolphy 是一个 SwiftUI 编写的 iOS 工具箱，灵感来自 Android 版 Dolphy，并按照未越狱 iPhone 的真实能力做了裁剪。界面为全屏原生分辨率，默认语言为**简体中文**。

本仓库是 `robz1234-dev/Dolphy-app-iOS-` 的 fork，在原 V5 基础上：

- 把原法语文案与界面全部汉化为简体中文（含提示、错误信息、工具名、权限说明）；
- 从 [cameleonnbss/dolphy-enhanced](https://github.com/cameleonnbss/dolphy-enhanced) v3.9（GPL-3.0）移植了 **NFC/RFID 卡片数据库**（90 种卡片家族，中文说明，标注 iPhone 可读写情况，可按名称/标准/ATQA/SAK/AID/用途搜索）；
- 移植了 **词表 / 字典工具**（内置 Enhanced 词表资源，本机导入 TXT、4 种掩码规则生成、分享导出，全程离线）；
- 版本号升至 6.0，最低 iOS 17，未签名 CI 构建。

## 功能（V6）

- **BLE 扫描**：附近的 BLE 设备、RSSI、广播服务、厂商数据、GATT 连接与浏览。
- **NFC 工具**：读写 NDEF 标签（文本/网址）、本地历史记录。
- **二维码工具**：文本/网址与 Wi-Fi 二维码生成、分享、相机扫描。
- **局域网（LAN）**：Bonjour 发现设备与服务、本机 IP、常用端口测试。
- **Dolphy 聊天**：附近 iPhone 之间离线聊天（MultipeerConnectivity）。
- **投屏与本地服务器**：AirPlay 选台 + iPhone 提供的本地网页与访问二维码。
- **红外目录**：参考红外码、收藏、复制、导入 Flipper `.ir` 文件（iPhone 无红外发射器，不能发射）。
- **NFC 卡片数据库**：90 种卡片的频率、标准、存储、安全、ATQA/SAK/AID 与 iPhone 可读性（来自 Enhanced 3.9）。
- **词表 / 字典工具**：内置常用密码与路由器默认密码表，导入 TXT，按掩码生成并导出（来自 Enhanced 3.9 的 WordlistGenerator）。
- **设备与实用工具**：电池、存储、屏幕、亮度、指南针、音调发生器、SHA-256、Base64、UUID、密码生成。
- **三星电视遥控**：Wi-Fi 连接确认、令牌记忆、完整按键（频道、信号源、菜单、节目指南、播放控制等）。
- **语言与开源致谢**：列出 Enhanced 的 16 种语言及当前支持状态、GPL-3.0 归属。
- 手电筒、振动、强调色、深色全屏界面。

## iOS 限制（未移植的 Enhanced 功能）

红外发射（iPhone 无红外发射器）、自由广播载荷的 BLE 广告/垃圾广播、蓝牙 HID 键鼠、NFC 卡片模拟/UID 克隆、125 kHz RFID（iPhone 无低频读卡器）、任意代码插件（Python/DEX）、干扰器与攻击类功能，以及 root 检测，均不包含。

读取 NFC 需要签名中包含 `com.apple.developer.nfc.readersession.formats`（见 `Dolphy.entitlements`）；重签 IPA 时请保留该 entitlement。

## 语言

默认且完整的界面语言为简体中文。Dolphy Enhanced 原版其余 15 种语言（en/fr/ar/de/es/hi/id/it/ja/ko/pl/pt/ru/tr/uk）未迁移；技术标识（ATQA、SAK、AID、协议名）、SF Symbol 名称、用户输入与设备返回的数据保持原文。

## 使用 AltStore / Sideloadly 自签名安装

1. 从 GitHub Actions 的 `Dolphy-IPA` 工件下载未签名 `Dolphy.ipa`；
2. 用你自己的 Apple ID 重签：AltStore（AltServer 侧载）、Sideloadly 或爱思助手等均可；
3. **保留原 entitlements**（含 NFC），否则 NFC 读取不可用；免费 Apple ID 通常不支持 NFC 能力，需付费开发者账号（或 TrollStore 等按其说明安装）；
4. 免费账号签名 7 天有效，需定期刷新；本应用不索要任何证书或密码。

## 构建

用 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 从 `Project.yml` 生成工程：

```bash
xcodegen generate
open Dolphy.xcodeproj
```

iOS 17+、Swift 5、Bundle ID `com.roby.dolphy`、版本 6.0（build 60）。GitHub Actions 推送 `main` 自动以 Release 无签名构建并上传 `Dolphy.ipa` 工件。

## 许可

本仓库及移植的 Enhanced 数据/代码以 GNU GPL v3.0 发布，见 `Resources/LICENSE-GPL-3.0.txt`。原 iOS 移植版作者 Roby；卡片库与词表来自 cameleonnbss/dolphy-enhanced v3.9（GPL-3.0）。
