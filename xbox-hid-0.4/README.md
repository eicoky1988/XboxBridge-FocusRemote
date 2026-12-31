# GBA4iOS Xbox HID Test 0.4

这是只作用于 GBA4iOS 的单应用输入模块。它不注入 SpringBoard，不修改系统蓝牙，也不影响开机。

## 安装

1. 在 iPad 上彻底关闭 GBA4iOS。
2. 用 Filza 安装 `GBAXboxHID_0.4-1_iphoneos-arm.deb`，覆盖旧版。
3. 不需要重启或注销。
4. 重新打开 GBA4iOS，进入游戏。

模块加载后会立刻在屏幕左下角显示一个独立悬浮提示：

```text
Xbox HID: waiting for app launch
```

进入游戏后应变成：

```text
Xbox HID: waiting
```

手柄连接成功后变成：

```text
Xbox HID: 045E:0B13 ready
```

如果仍然完全没有提示，检查 `/var/mobile/Documents/GBAXboxHID.loaded` 是否存在。

- 文件存在：模块已加载，问题在挂钩或窗口显示。
- 文件不存在：模块没有被 MobileSubstrate 加载。

## 按键

| Xbox | GBA |
|---|---|
| A | A |
| B | B |
| X / LB / LT | L |
| Y / RB / RT | R |
| View | Select |
| Menu / Xbox 圆标键 | Start |
| Share（上传图标） | GBA4iOS 暂停菜单 |
| 十字键 / 左摇杆 | 方向键 |

## 停用

在 Cydia 已安装列表卸载 `GBA4iOS Xbox HID Test`，然后彻底关闭并重新打开 GBA4iOS。无需重启设备。
