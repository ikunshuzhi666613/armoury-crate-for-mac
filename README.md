# Armoury Crate for Mac · v0.1.4

一个非官方、ROG 风格的原生 macOS 系统控制中心，用 Swift + SwiftUI 写成。
在 **ROG 枪神 7（G614 / i9-13980HX / RTX 4060 Laptop / 16 GB / macOS 26.7.4 黑苹果）** 上开发和实测。

> 非 ASUS 官方软件。不安装 kext，不联网；风扇控制使用本地 setuid root 的 ACPI 助手（`armouryfan`），M5 登录后台 Agent 用于 app 未运行时启动 Armoury Crate。两者都不联网。这是 **0.1.4 实验版本**，不是通用的 Armoury Crate 替代品。

![首页](docs/screenshots/dashboard.png)

## 这个版本能做什么

- **首页**：官方 枪神 7 产品图；系统使用率（CPU / GPU / 风扇 / 内存）、操作模式；单行设备区（侧边栏收起后显示 4 个、图标更大）。
- **设备**：只列本机和当前识别到的 ROG 外设；支持 HID 热插拔即时刷新。点击笔记本进入「系统设置」，点击键盘进入该键盘的「灯光 / 电量」详情页。
- **Aura Sync**：每台设备的开关 / 灯效 / 颜色 / 亮度 / 速度**改完即生效**；「同步设备」勾选启用神光同步的设备，「Aura灯效」里只列出所有已启用设备共同支持的灯效，切灯效 / 颜色即时写入；彩虹例外：龙鳞 Ace 鼠标与 ROG PELTA 耳机没有彩虹模式，可用彩色循环兼容。其它设备不支持时彩虹会隐藏并提示原因。
- **AniMe Vision**：左侧栏的 AniMe Vision 已从占位变为真实页面，复用 FLARE II ANIMATE 的 312 LED 点阵编辑器（实际排布为 37 列 × 12 行，每行从 2×行号 列开始，逐行错开）；键盘详情里的「AniMe 矩阵」标签仍然保留。已内置 9 段 ASUS 官方动画：2 段 ROG Logo（Armoury Crate 自带的常规 / Glitch 版 ROG 之眼）+ AniMe Vision 内容库 7 段 GIF（Halloween II / Love / Meta / Fighting Games 2022 / Play with me / Sagittarius / Electronic music）。默认打开「官方」模式会自动播放 ROG Logo；官方动画由应用级播放器接管，切到其他页面后仍会继续播放。
- **外围设备电量**：FALCHION 与 HARPE 可读剩余电量 / 充电状态（其余设备或型号无电池 / 未适配）。
- **设备显示名称可自定义**：设置 → 一般设置 → 更多设置 → 设备名称；CPU / GPU / 系统型号从系统信息读取。
- **浅色 / 深色 / 根据系统设置**：设置 → 一般设置 → 自定义主题，所有主要页面都有对应的浅色配色。
- **界面语言**：设置 → 一般设置 → 界面语言，可即时切换 简体中文 / English / 한국어 / 日本語 / Русский；界面文案（含带变量的动态字符串）跟随语言选择。
- **自定义背景**：自定义主题里的第六个主题选项（和内置主题并排）；选中后可选择背景图片，并用颜色选择器任意自定义主题色（不限于内置主题）。背景图片支持 PNG / JPEG / HEIC / TIFF，会复制到 Application Support，并在所有页面主内容区作为背景显示；可随时移除背景，恢复默认设置也会一并清除。
- **反馈**：设置 → 反馈，填写问题描述和可选联系方式后点击「发送反馈」，会打开已填好收件人 `lanyuan.qaq@gmail.com` 的邮件草稿，正文附带 ASUS HID 设备接口信息（VID:PID、usage page、灯效能力、输入监控权限、macOS / CPU / GPU 环境）和下方设备信息。发送前可预览/修改，不会自动发送；报告不包含序列号。
- **系统监控、游戏库、进程管理、设置**：沿用之前的页面与功能。
- **性能模式**：Mac / 静音 / 性能 / 增强 / 自定义。Mac 使用 macOS 默认电源配置并恢复固件自动风扇；静音固定 0%，性能使用固件自动风扇，增强固定 40%；自定义使用 Fan Xpert 页的自定义转速，不修改电源策略。
- **ACPI 三风扇**：识别 G614JV 的 CPU（CFAN）、GPU（GFAN）、南桥（SFAN）三把风扇，Fan Xpert 显示三路实时 RPM 与 0–100% 目标占空比。底层经 setuid root 的 `armouryfan` 助手读取 ACPI EC 转速并经 WMNB 写风扇曲线。助手随 app 内置（universal），在 Fan Xpert 点击「安装随包风扇助手」并输入一次管理员密码即可；也保留 `scripts/install_fan_helper.sh`。
- **M1–M5 独立快捷键**：设备 → 笔记本 → 系统设置 → 自定义快捷键。左侧点击 M1～M5、右侧单独设置动作（系统默认 / 无操作 / 音量加减 / 系统静音 / 循环性能模式 / 打开各页面）。识别 N-KEY 的 M1/M2 标准音量键和 M3～M5 的 ASUS 私有 HID usage 0x7C / 0xAE / 0x38；M5 默认绑定为打开 Armoury Crate（并由登录 LaunchAgent 监听，app 未运行时也能启动），M3/M4 默认无动作。N-KEY 的 M3～M5 可能附带 Consumer Power（0x0C:0x0030）而触发关机，应用启动时会用 hidutil 将该 usage 映射为未定义值来屏蔽；M1/M2 改绑时会拦截原音量事件，需要在「自定义快捷键」页授予「辅助功能」权限。设置即时生效并持久保存。
- **耳机详情（设备 → 点 ROG DELTA S）**：灯光页用实际支持的 5 种灯效和颜色开关；音量页可直接调 macOS 默认输出设备音量与静音。7.1 环绕、麦克风降噪等 macOS 无法设置，已移除。
- **鼠标详情（设备 → 点 ROG 龙鳞 Ace AimLab 合作版）**：灯光支持 4 种实际灯效、亮度、颜色、开关和重置；可通过 OMNI / USB 读取电量与充电状态。DPI、轮询率、直线修正、定位角度等 macOS 无法设置，已移除。
- **键盘详情（设备 → 点 FALCHION / FALCHION NX）**：灯光可以调 8 种实际支持的灯效、颜色、亮度、速度、开关和重置；FALCHION / FALCHION NX 还有电量页，显示剩余电量、充电状态和电池信息（Windows 的低电量警示/休眠/省电模式无法写入，已省略）。按键、触控条、固件更新等 macOS 不可用项已移除。
- **系统设置 · 灯光**：固件探测确认本机 N-KEY 是 per-key，支持 12 种真实灯效（恒亮 / 呼吸 / 闪烁 / 彩色循环 / 彩虹 / 彗星 / 跳跃闪烁 / 繁星 / 雨滴 / 触发 / 激光 / 涟漪），图标网格 + 右侧预览、灯光开关与动画速度，高级区跳转 Aura Sync。
- **系统设置（设备 → 点笔记本）**：系统配置 / 内存 / GPU 性能 / 灯光 / 音频 5 个标签；可设低电量模式、增强模式保持唤醒、内建键盘灯、登录启动、菜单栏 CPU、刷新间隔、启动页面和设备名称。CPU P-Core / E-Core 为只读。

> 「自定义名称」只影响显示；首页大字和「设备」页标题都会变。留空会回退到默认名称。

## 设备支持（v0.1.4 的真实状态）

仅枚举 ASUS 设备（VID `0x0B05`）；其他品牌不会出现在列表里。

| 设备 | PID | 识别 | 灯光 | 电量 |
| --- | --- | --- | --- | --- |
| ROG FALCHION | `0x193C` | ✅ | ✅ 静态色 + 9 种光效（共 10 种） | ✅ `0x12 0x01` |
| ROG FALCHION ACE HFX | `0x1B7E` | ✅ | ✅ 静态 + 9 种光效（共 10 种；波浪 3 包） | 无电池 |
| 内建 N-KEY 键盘 | `0x19B6` | ✅ | ✅ asusd `0x5D` · 固件回报 per-key，12 种灯效 | 无电池 |
| ROG HARPE ACE AIM LAB（OMNI 无线） | `0x1A94` | ✅ | ✅ 滚轮灯效 | ✅（OMNI 路径已实现） |
| ROG HARPE ACE AIM LAB（USB 线） | `0x1A92` | ✅ | ❌ 未适配 | ✅ |
| ROG OMNI RECEIVER | `0x1ACE` | ✅ | —（接收器本身没灯） | — |
| ROG DELTA S | `0x1943` | ✅ | ❌ **当前未生效（已知问题）** | 无电池 |
| ROG STRIX FLARE II ANIMATE | `0x19FC` | ✅ | ✅ 标准 Aura `0x51 0x2C`，10 种灯效；AniMe Matrix 312 LED 画板 / 官方 9 段（含 2 段 ROG Logo）/ 波浪 / 亮度 | 无电池 |
| ROG PELTA (2.4GHz) | `0x1B84` | ✅ | ✅ `0xCC` 协议：恒亮 / 呼吸 / 闪烁 / 彩色循环 + 亮度 | —（详情页有音量） |
| 其他 ROG 外设 | — | 可能识别出设备信息 | 未适配 | 未适配 |

- **群友反馈，仅灯光已验证：ROG 枪神6 Plus（G733Z 系列）** 的内建键盘灯光可以调节；其他功能未验证。**请不要在枪神6 Plus 上安装 G614JV 的 ACPI 风扇助手**，该助手的寄存器地址是按枪神7（G614JV）适配的。

- **ROG DELTA S 尚未搞定**：app 里能发 G-Helper 的 I2C-bridge 报文并收到 ACK，`--effecttest` 返回 OK，但读回的灯光配置仍是 0，实际灯效不变。需要该固件版本的官方 AC USBPcap 抓包继续定位，详见 [`CHANGELOG.md`](CHANGELOG.md)。未适配前请别把它当作可用功能。
- **内建 N-KEY 键盘**需要 macOS「输入监控」权限：系统设置 → 隐私与安全性 → 输入监控 → 打开 Armoury Crate，然后重开应用。应用启动时会自动请求；ROG 外设页也有「申请权限」按钮。**其他设备写灯光同样需要这项权限**（IOHIDDeviceOpen 受保护）。
- 只做了内建键盘背光；A 面 logo、AniMe 矩阵、灯条等额外灯区没有适配；枪神 8 没有 AniMe，不用管这一项。
- 不是通用版：SMC 温度键、ACPI 风扇寄存器与灯控协议按枪神 7（G614JV）测试；换机型需重新适配。

## 本机限制

- **原生 SMC 仍报 FNum=0**：风扇通过 `armouryfan` 助手直接访问 G614JV 的 ACPI EC / WMNB 信箱（CPU 0x00110013、GPU 0x00110014、南桥 0x00110031），不依赖 F0Ac / F0Tg。固定 0% 会让三把风扇停转，高负载下温度会快速上升，请谨慎使用。
- GPU 频率 / 电压 / 显存频率等字段本机取不到，界面显示 `—`（CPU 频率来自 `hw.cpufrequency`）。
- 还有不少真数据取自 SMC：CPU 封装 / 核心温度、电池健康度、循环次数等。
- 更多细节和验证状态见 [CHANGELOG.md](CHANGELOG.md)。

## 安装（发布包）

1. 下载 [`ArmouryCrate-macOS-0.1.4-universal.dmg`](https://github.com/ikunshuzhi666613/armoury-crate-for-mac/releases/download/v0.1.4/ArmouryCrate-macOS-0.1.4-universal.dmg)，打开后把 `Armoury Crate.app` 拖进「应用程序」；也可以下载 [zip 版本](https://github.com/ikunshuzhi666613/armoury-crate-for-mac/releases/download/v0.1.4/ArmouryCrate-macOS-0.1.4-universal.zip)；
2. 如果被 Gatekeeper 拦住：右键 → 打开（本版本是 ad-hoc 签名，**没有公证**）；
3. 首次启动按提示授权「输入监控」；没有弹窗就到 系统设置 → 隐私与安全性 → 输入监控 里打开 Armoury Crate，再重启应用。
4. 首次启动会自动安装 `com.armourycrate.mac.hotkeyagent` 无界面后台 Agent 并常驻，让 M5 在 app 未运行时也能启动它。
5. 可选：设置 → 登录时自动启动，会额外写 `com.armourycrate.mac.login`，让主界面随登录启动。

签名是 ad-hoc 的 designated requirement（`identifier "com.armourycrate.mac"`），不用于分发验证；重新编译后首次使用的 TCC 权限按 macOS 的策略处理。不联网、不需要账号登录。

## 从源码构建

要求：macOS 14+、Xcode Command Line Tools（Swift 5.9+），没有第三方依赖。

```bash
swift build
./scripts/build_app.sh                 # 本机架构
UNIVERSAL=1 ./scripts/build_app.sh     # Universal（x86_64 + arm64）
./scripts/build_dmg.sh                 # 生成可拖拽安装的 DMG
```

构建产物：`dist/Armoury Crate.app`、`dist/ArmouryCrate-macOS-0.1.4-universal.zip` 和 `dist/ArmouryCrate-macOS-0.1.4-universal.dmg`。
`scripts/build_app.sh` 会读取 `Resources/Info.plist` 的版本号并打好 zip；`dist/` 和 `.build/` 已加入 `.gitignore`。
构建脚本会把 universal `armouryfan` 放入 app 的 `Contents/Resources`；缺少该文件时构建和 DMG 打包都会直接失败。

### 风扇 ACPI 助手（G614JV）

![随包风扇助手安装](docs/screenshots/fanhelper-install.png)

ACPI 风扇控制需要 setuid root 的助手；它已随 app 内置在 `Contents/Resources/armouryfan`。首次在 Fan Xpert 点击「安装随包风扇助手」并输入一次管理员密码即可，不需要从源码仓库安装；如果已安装的助手与随包版本不一致，页面会显示「更新随包风扇助手」。命令行方式仍保留：

```bash
./scripts/install_fan_helper.sh   # 需要一次管理员密码；不装 kext，不需要重启
```

安装 `setuid root` 的小助手 `/usr/local/libexec/armouryfan`，并首次运行时在 `/usr/local/libexec/armouryfan-baseline` 记录这台机器的原厂三风扇曲线与模式字节。App 只通过该助手执行 `status` / `set 0-100` / `auto` 三个动作，不开放任意内存写。没有安装时 Fan Xpert 会退回原 SMC 只读/诊断页。重新编译助手后重新执行安装脚本即可。

### 自测

```bash
"dist/Armoury Crate.app/Contents/MacOS/ArmouryCrate" --selftest --rog --effecttest
"dist/Armoury Crate.app/Contents/MacOS/ArmouryCrate" --selftest --rog --battest
"dist/Armoury Crate.app/Contents/MacOS/ArmouryCrate" --selftest --rog --synctest
```

- `--effecttest`：遍历当前设备支持的光效并恢复静态（灯光写入的 ACK 自测）。
- `--battest`：打印 FALCHION / HARPE 的电量。
- `--synctest`：同一批光照设置分别用旧顺序循环和新并行写入跑一次，打印耗时（会重写当前灯光，但保持当前设置）。
- `--feedbackreport`：打印反馈页会附带的设备信息文本（在 `--selftest --rog --feedbackreport` 下）。
- `--deltastate`：读写 Delta S 的灯光配置，用于调试当前已知问题。
- 截图：`--page dashboard|monitor|performance|fans|rog|library|processes|settings --screenshot /tmp/x.png --screenshot-delay 5 --quit-after-shot`。

## 仓库结构

```
Sources/ArmouryCrate/       SwiftUI 应用（8 个页面 + 自测）
Sources/CSMC/               AppleSMC C 封装
Resources/                  Info.plist、图标、英雄本图、外设图
scripts/build_app.sh        组装 .app / 签名 / zip
docs/screenshots/           页面截图
docs/reference/             官方 UI 参考图（仅供研究，版权见 docs/reference/README.md）
NOTICE.md / LICENSE         GPL-3.0-or-later 与第三方归属
CHANGELOG.md                0.1.4 变更与已知问题
```

## 技术要点

- 原生 SwiftUI / AppKit / Charts / Combine；CPU 用 `host_processor_info`，内存用 `host_statistics64`，磁盘/网络用标准 POSIX API。
- GPU 用 IORegistry `IOAccelerator` 的 `PerformanceStatistics`，名称读自 IOPCIDevice；电池走 `IOPSCopyPowerSourcesInfo` / AppleSmartBattery。
- SMC 走 C 目标的 `AppleSMC` 读取/写入；没有可写风扇键时不发写指令。
- 外设枚举：`IOHIDManager`（vendor `0x0B05`）＋设备匹配/移除回调；设备 1.5 秒轮询兜底。
- 灯控：Aura USB 键盘（FALCHION / HFX）、asusd N-KEY（`0x5D`）、OMNI 鼠标（report ID 3）、Delta S I2C bridge（目前未生效）。
- 菜单栏：`MenuBarExtra(isInserted:)` 的 Binding 过滤等值回写，避免 SwiftUI 更新死循环。
- 窗口：`Window` 单窗口 + `.windowStyle(.hiddenTitleBar)`。

## 权限与隐私

- 不联网，不收集、不上传数据。
- 修改电源策略需要 macOS 管理员授权（系统弹窗）。
- 枚举/灯控不需要 root，但 macOS 26 的 vendor HID `IOHIDDeviceOpen` 需要「输入监控」授权；应用不读取你的按键内容。

## 致谢 / 许可

协议布局参考了 [OpenRGB](https://openrgb.org/)、[G-Helper](https://github.com/seerge/g-helper)、[RogControl-macos](https://github.com/pengubow/RogControl-macos) 和 asusctl 等公开实现；Swift 代码为独立编写。
本项目以 **GPL-3.0-or-later** 发布，详见 [LICENSE](LICENSE) 与 [NOTICE.md](NOTICE.md)。

Armoury Crate、ROG 及相关商标和产品图归 ASUS 所有；本项目与 ASUS 无关联。
