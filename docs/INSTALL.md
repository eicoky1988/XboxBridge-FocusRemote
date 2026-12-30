# XboxBridge FocusRemote 4.1 安装与卸载

适用于已有越狱环境的 iPad 3。只想查看源码或已有正常工作的 6.0 核心，可以跳过安装。4.1 与 6.0 的动态库和加载配置相同，切换版本不能解决跳图标或 App 内 A 键失效。

## 一、安装前逐项确认

1. 在「设置 → 通用 → 关于本机」检查系统。项目对应 iPad 3 Wi-Fi 版（iPad3,1，armv7）和 iOS 8.4.1。其他机型、系统及越狱组合未验证。
2. 在 Cydia 的「已安装」中确认有 Cydia Substrate / MobileSubstrate（包名 mobilesubstrate），并确认 Filza 能打开 .deb 文件。插件不会出现独立桌面图标。无需开启 VoiceOver。
3. 先确认 Xbox 无线手柄能在「设置 → 蓝牙」连接，并能作为 HID 设备被系统识别。代码按厂商 ID 0x045E 筛选，仍依赖具体手柄的报告格式。仅有蓝牙连接提示不能证明兼容。
4. 完成重要资料备份，准备可用的插件停用、卸载途径。若设备刚恢复、没有可用的救援途径或仍会反复白苹果，请先停止。
5. 如果已装其他 FocusRemote 或 FocusTouch 测试版，先在 Cydia 卸载对应软件包，按提示处理，确认桌面正常且无残留。勿叠装。若当前 4.1 已能正常使用，跳过重装。

## 二、在电脑端下载并核对

在 [GitHub 发布页](https://github.com/eicoky1988/XboxBridge-FocusRemote/releases/tag/v4.1-archive.1) 展开 **Assets**，只下载 `com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb`。Source code 的 ZIP 和 tar.gz 是源码。不要使用旧缓存或自行改名的文件。

在 Mac 上，若文件保存在默认「下载」目录，打开「终端」执行

```sh
cd "$HOME/Downloads"
shasum -a 256 com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb
```

输出第一列应完整等于下面这串值。任何一位不同都停止安装。

```text
626b1d5f06b7574f0fe71ae21959c63b1d1cde893f265b7e79ec768562caf616
```

## 三、传到 iPad

可用已有的 Filza 文件传输功能，将文件保存至 `/var/mobile/Media/Downloads`。也可以使用已配置好 pymobiledevice3 的 Mac 通过 USB 传输。

1. 在 Filza 点路径栏，进入 `/var/mobile/Media`，确认存在 Downloads 文件夹。没有时在这里新建一个。若已有同名文件，先移走旧文件。
2. 用数据线只连接目标 iPad，解锁并按需信任自己的电脑。在电脑「下载」目录中运行 `pymobiledevice3 usbmux list`。列表为空时先检查连接，暂停传输。
3. 确认目标设备在线后运行

```sh
pymobiledevice3 afc push com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb /Downloads/com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb
```

普通 AFC 以 `/var/mobile/Media` 为起点。因此在 **Filza** 里要打开 **`/var/mobile/Media/Downloads`**。这里和 Mac 的「下载」、iPad 根目录的 /Downloads 是不同位置。普通文件传输无需 OpenSSH 或 AFC2。

## 四、安装并确认生效

1. 保持手柄关闭。在 Filza 里点收到的 .deb，核对包名 `com.xboxbridge.focusremote`、版本 4.1、架构 iphoneos-arm。
2. 点「安装 / Install」一次，等到安装结束。若提示依赖缺失、签名异常或安装失败，请停止，保留错误信息。不要强行安装。
3. 在 Cydia 的「已安装」里确认 XboxBridge FocusRemote 4.1。加载新插件需要重新载入桌面。若安装器提供「重新启动 SpringBoard / Respring」，使用一次即可。若桌面已重新载入，不必重复。无需例行强制重启。
4. 确认能解锁、触屏正常且桌面没有循环刷新。若刚开机，请等到开机满 60 秒再连接手柄。代码在能读取开机时间时会忽略最初 60 秒的手柄输入，插件初始化仍可能更早发生。
5. 在「设置 → 蓝牙」连接手柄，回到桌面，短按方向键后松开，用 A 打开一个应用，再用 X 返回。用 LB / RB 单独测试翻页。完整操作见[按键表](../README.md#能做什么)。

**没反应时**，先查 Cydia 的版本和蓝牙连接，确认已重新载入桌面。如果桌面正常、进入设置后光标能移动但 A 无效，这是已知限制，请改用触屏。无需为此反复安装或重启。

## 五、卸载与异常恢复

- **能正常操作**时，关闭手柄，打开 Cydia → 已安装 → XboxBridge FocusRemote → 更改 → 移除 → 确认。按提示重新载入桌面，再检查是否能正常解锁。
- **桌面循环崩溃或白苹果**时，如果当前越狱环境支持 Substrate 禁用启动，可在启动出现苹果标志时按住音量加，直至出现锁屏。此时可能没有 Safe Mode 字样。若已卡死，可以按住电源和 Home 至重新出现苹果标志后松开，再立即按住音量加。不要持续反复强制重启。
- **已能进入系统但 Cydia 卸载失败**时，在 Filza 打开 `/Library/MobileSubstrate/DynamicLibraries/`。确认文件名后，只把下列两个文件移动到该目录之外的新备份文件夹。保留其他插件，之后用 Cydia 完成卸载。

```text
FocusRemote.dylib
FocusRemote.plist
```

如果仍然不能进入系统，请停止重复尝试。普通 AFC 的媒体目录无法移除系统插件。只有此前已验证能访问上述系统路径的救援工具才适合使用。不要在 Finder 或 iTunes 选择「恢复」或「更新」来卸载插件。

## 日志与隐私

手柄连接后会启动触摸监听以学习真实事件。日志可能包含手柄输入、触摸位置、设备事件标识和打开的应用。日志写入 `/var/mobile/Documents/FocusRemote.log`，失败时尝试 `/tmp/FocusRemote.log`，并使用系统日志。初始化还会清理旧版 `/var/mobile/Documents/FocusRemote.calib`。请勿在公开问题中直接上传完整日志或个人设备信息。
