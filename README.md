# XboxBridge FocusRemote 4.1

用蓝牙 Xbox 手柄在越狱 iPad 3 上选中桌面图标、打开 App、切换页面和返回主屏。主要适用于 **iPad3,1 · iOS 8.4.1 · armv7**。这是历史版本归档，未对其他系统或越狱环境做兼容性保证。

**[下载安装包](https://github.com/eicoky1988/XboxBridge-FocusRemote/releases/download/v4.1-archive.1/com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb) · [中文安装与卸载指南](docs/INSTALL.md) · [English guide](docs/INSTALL.en.md)**

> 使用前请先备份并确认有办法停用插件。项目使用私有 API，加载到 SpringBoard，可能导致桌面异常或无法正常启动。安装包中的程序与 6.0 核心相同，已正常使用该核心的设备无需为此降级或重装。

## 能做什么

| 按键 | 主屏 | App 内（实验功能） |
|---|---|---|
| 十字键 / 左摇杆 | 选择图标，含 Dock | 移动光标 |
| A | 打开所选应用 | 尝试点击 |
| X | 返回主屏 | 退出光标模式并返回主屏 |
| B | 模拟 Home 键 | 尝试从左边缘返回 |
| LB / RB | 上一页 / 下一页 | 切换按住状态 / 尝试上滑 |
| View | 关闭文件夹 | 光标居中 |
| Y / Menu | Spotlight / 锁屏 | — |

- 主屏偶尔会跳过图标或要按两次。在页面边缘遇到此问题时，可直接用 LB / RB 翻页。翻页后不保证选中第一个图标。
- 能移动光标并不代表 App 接受合成触摸。设置和部分第三方 App 中 A 键可能无效。
- 连接匹配设备时会启动触摸监听，尝试学习真实触摸。调试日志可能包含触摸坐标和应用标识。详见[日志说明](docs/INSTALL.md#日志与隐私)。

## 版本与完整性

v4.1-archive.1 是归档标签，插件自身的版本仍为 **4.1**。请使用此标签的源码和附件。旧标签 v4.1 的源码和编码文件曾与原始安装包不一致。不要用旧源码压缩包构建。

安装包 `com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb` 共 38,574 字节。SHA-256 为

```text
626b1d5f06b7574f0fe71ae21959c63b1d1cde893f265b7e79ec768562caf616
```

- 从 WorkBuddy 的历史文件中找回了[对应源码](src/FocusRemote.mm)。在核对环境中，重新编译的 armv7 动态库与原包内文件逐字节一致，SHA-256 为 `c35946e99b692c7d5d81a8502981f5d7ba2bd8befa73788fd34275867101b204`。
- 包内只有 FocusRemote.dylib 和 FocusRemote.plist 两个安装文件。过滤器仅指定 `com.apple.springboard`。不含 FocusTouch、全局 UIKit 过滤器或安装脚本。
- 一致性校验不能证明设备启动安全。历史签名元数据无法通过本机 macOS 的 codesign 检查，不能据此认定有可信签名。

## 开发者核验

在仓库根目录运行 `sh build.sh`。需要 macOS、Python 3、Command Line Tools 和位于 /Applications/Xcode.app 的 Xcode。复核使用 Apple clang 17.0.0 (1700.0.13.5)、macOS SDK 15.5 的头文件、支持 armv7 的 ld 1230.1，目标为 armv7-apple-ios8.4.0。

脚本复现历史编译参数和元数据。历史参数会触发 SDK 不匹配及 dynamic_lookup 弃用警告。脚本比较原包 SHA-256、包信息、过滤器和动态库，任一不符均退出失败。其他工具链可能产生不同的字节。输出仅供离线比对，不会生成新安装包、上传文件或操作 iPad。

## English

Xbox controller navigation for the home screen of a jailbroken iPad 3 running iOS 8.4.1. This archive restores the matching source for the original 4.1 binary. In-app taps and directional focus are unreliable. Read the [installation, privacy and recovery notes](docs/INSTALL.en.md) before use.

[MIT License](LICENSE)


## 附加组件：GBA4iOS Xbox HID 0.4

GBA4iOS 手柄直连测试模块，不注入 SpringBoard，不影响系统启动。

- 安装包：[xbox-hid-0.4/GBAXboxHID_0.4-1_iphoneos-arm.deb](xbox-hid-0.4/GBAXboxHID_0.4-1_iphoneos-arm.deb)
- 源码与说明：[xbox-hid-0.4/README.md](xbox-hid-0.4/README.md)
- 校验值：[xbox-hid-0.4/SHA256SUMS.txt](xbox-hid-0.4/SHA256SUMS.txt)
