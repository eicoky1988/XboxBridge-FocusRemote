# XboxBridge FocusRemote

Xbox 无线手柄遥控越狱 iPad 的 MobileSubstrate 插件（iOS 8.4.1 / armv7 / iPad 3）。
不需要 VoiceOver，直接在 SpringBoard 内读取 HID 手柄数据，实现电视遥控器式的图标焦点导航。

> ⚠️ 严重警告：**不要安装本仓库任何 5.0 及以上版本**。5.0 存在开机崩溃缺陷（FocusTouch 注入范围过宽导致 SpringBoard 崩溃循环，即"白苹果后黑屏"）。本仓库只收录**最后一个稳定版本 4.1**。

## 功能（4.1）

- 左摇杆/十字键在主屏移动图标焦点，A 键打开 App
- 边缘翻页：焦点到最右列再按右 → 翻下一页并选中；最左列同理
- Dock 栏图标导航（已修正全局坐标）
- X 键回主屏，带模式去抖（避免转场期误判）
- App 内：圆点光标 + A 点按 / B 返回 / LB 按住 / RB 上滑（IOHID 触摸合成路线——**在部分设备上 App 内点击无效果，属已知限制**，主屏导航完全可用）

## 安装

1. 设备需已越狱（iOS 8.4.1，pangu/TaiG）并装有 MobileSubstrate（Cydia 自动装）
2. 用 Filza/iFile 打开 `com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb` 安装，或 SCP 到设备后：
   ```sh
   dpkg -i com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb
   su mobile -c uicache
   killall -9 SpringBoard
   ```
3. 打开 Xbox 手柄（长按西瓜键），蓝牙连上后即可在主屏导航

## 卸载

Cydia → 已安装 → XboxBridge FocusRemote → 卸载。

## 故障恢复

安装后若无法开机（本版本理论上不会，但以防万一）：
1. 强制重启（Home + 电源 10 秒）
2. 白苹果出现瞬间按住**音量+** → 进入安全模式（插件全部禁用）
3. Cydia 卸载本插件后重启

## 从源码构建

需要 macOS + Xcode（含 armv7 交叉编译工具链）：

```sh
cd source
sh build_mac.command
```

产物在 `packages/`，构建流程：clang armv7 交叉编译 → 自研 ad-hoc 签名 → Python 打 deb。

## 已知限制（4.1）

- App 内触摸合成在本测试设备（iPad 3 / iOS 8.4.1）上不能让"设置"等原生 App 响应 A 键点击——系统不接受 SpringBoard 发出的伪造 IOHID 触摸事件（已用真实触摸字段+真实 senderID 验证仍无效）
- 主屏图标导航、翻页、Dock 选择功能全部正常
- 仅支持 Xbox One S / Series 手柄的蓝牙 HID 报告格式

## 技术要点

- 注入 SpringBoard（`Filter.Bundles = com.apple.springboard`）
- IOKit HID 直接读取手柄报告（无 GameController 框架依赖，iOS 8 无此框架）
- 图标坐标用 `convertRect:toView:` 转全局坐标（修复 Dock/多页局部坐标重叠问题）
- 触摸合成走 `IOHIDEventCreateDigitizerFingerEventWithQuality`（iOS 8 真实签名）

## 免责声明

仅用于个人已越狱设备的研究与学习。安装即代表你理解越狱插件的风险；作者不对设备问题负责。刷机/越狱有风险，操作前请备份。
