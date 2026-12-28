# Changelog

## 0.1.4 — 2026-12-28

- 用 **Mac 模式**替换首页的 Windows 占位卡：使用 macOS 默认电源管理，并把风扇交还固件自动控制；新增「自定义」模式卡片。静音模式把 CPU、GPU、南桥三把风扇固定为 **0%**，增强模式固定为 **40%**，性能模式使用固件自动风扇；自定义模式沿用 Fan Xpert 页的自定义转速。
- 接入 G614JV ACPI 三风扇：DSDT/WMNB 识别 CFAN（CPU）、GFAN（GPU）、SFAN（南桥），通过 setuid root 的 `armouryfan` 助手读取 0xFE700600 的实时 RPM、写 WMNB 风扇曲线；Fan Xpert 显示三路转速与 0–100% 目标占空比。安装脚本：`scripts/install_fan_helper.sh`（仍可命令行使用）。原生 AppleSMC 仍然 `FNum=0`，旧的 SMC 风控仅作其他机型回退。
- **随包风扇助手**：`armouryfan` 以 universal 形式内置在 app 的 `Contents/Resources/armouryfan`。Fan Xpert 缺少助手时显示「安装随包风扇助手」，输入一次管理员密码即可；已安装的助手与随包文件不一致时会提示「更新随包风扇助手」，保证本机助手与发布包一致；不再需要从源码仓库安装。`build_app.sh` / `build_dmg.sh` 缺少该助手时会直接失败。
- 笔记本「系统设置」新增「自定义快捷键」页：左侧点击 M1～M5、右侧单独设置动作（系统默认 / 无操作 / 音量减 / 音量加 / 切换系统静音 / 循环性能模式 / 打开各页面）。通过 N-KEY HID 识别 M1/M2 的 Consumer 音量码以及 M3～M5 的 ASUS 厂商 usage 0x7C / 0xAE / 0x38（M5 默认绑定为打开 Armoury Crate）；M1/M2 改绑时用 CGEventTap 拦截原音量事件，需要授予「辅助功能」权限。
- 修复 M3～M5 误触发关机：N-KEY 在部分按键会伴随 Consumer Power（0x0C:0x0030）HID 报告，应用启动时通过 hidutil `UserKeyMapping` 将该 usage 映射到 0xFF000001，并在可用的 CGEventTap 中再次过滤 NX_POWER_KEY；保留 M1/M2 原音量功能。
- M5 现在在 Armoury Crate 未运行时也能启动它：新增 `--hotkey-agent` 无界面后台模式与 `com.armourycrate.mac.hotkeyagent` 用户 LaunchAgent；主 app 每次启动会刷新登录代理，代理仅监听 M5 并按绑定打开主 app，同时保持 Consumer Power 过滤。

## 0.1.3 — 2026-12-28

- 新增五语言界面：设置 → 一般设置 → 界面语言，可即时切换简体中文、English、한국어、日本語、Русский，并记住选择。所有内嵌 UI 文案（含带变量的动态字符串）走运行时本地化，切换无需重启。
- 新增设置「反馈」标签页：用户可以填写反馈内容和可选联系方式，点击「发送反馈」打开已填好收件人 `lanyuan.qaq@gmail.com` 的邮件草稿，正文附带本机 ASUS HID 设备的 VID:PID、usage page / report size、灯效能力、权限以及 macOS / CPU / GPU 环境信息。发送前可预览/修改、不会自动发送；报告不含序列号。`--selftest --rog --feedbackreport` 可输出同一份内容。
- 自定义主题新增「自定义背景」主题卡片：选中后可选择背景图片，并用 ColorPicker 自由选择任意主题色（不限于内置主题）；背景图片会复制到 Application Support，所有页面主内容区生效（叠加自适应暗化层），可移除，恢复默认设置也会清除。
- Aura Sync 新增「统一速度」滑杆（慢 / 标准 / 快）：支持动画速度的键盘共用一个滑杆；对 0x5D 笔记本和 0x51 外接键盘的固件速度刻度做了换算校准。
- Aura Sync 多设备灯效改为并行下发；本机 5 台可控设备实测整批写入 687 ms → 419 ms。同时修复切换速度时 DELTA S 的 IOHID ACK run loop 被放到后台线程导致的偶发崩溃：DELTA S 留在主线程，其他设备继续并行写入。`--synctest` 可复测。

## 0.1.2 — 2026-12-28

- 发布包新增 DMG 拖拽安装镜像（内含 Applications 快捷方式）；zip 继续保留。
- ROG PELTA (2.4GHz)：接入开源 pelta-control 文档的 `0xCC` 灯光协议，支持恒亮 / 呼吸 / 闪烁 / 彩色循环与亮度；读回验证 0x12 0x03 / 0x12 0x13 可返回真实灯光状态。按用户确认，PELTA 与龙鳞 Ace 一样可用彩色循环兼容彩虹。
- 修正 AniMe Matrix 灯珠几何：实际是 37 列 × 12 行的逐行错开点阵（第 r 行从 2r 列开始，312 个有效灯珠行优先），之前误用了 24 行 ×19 列双行交错表。画板/预览、9 段官方动画和 ROG Logo 全部按新映射重新生成。
- 官方 AniMe 动画播放器移到 ROGPeripheralManager：离开 AniMe Vision / 设备详情页后仍继续播放，切回页面时保留正在播放的动画和亮度；画板/波浪仍为页面内编辑效果。
- 两段 ROG Logo 动画改为键盘的横向朝向（90° 旋转后按 37×12 物理点阵重采样），不再是笔记本素材的竖向朝向。
- 新增第二个官方 ROG Logo 动画样式「ROG Logo · Glitch」：来自 Armoury Crate 自带的故障闪烁版 ROG 之眼素材；官方画廊现有 9 段。
- 加入 ASUS 官方 ROG Logo 动画（Armoury Crate 自带 ROG 之眼素材，裁剪适配 312 LED），并设为官方模式的默认动画。
- AniMe Vision 内置 ASUS 官方 AniMe Vision 内容库的 7 段 GIF（Halloween II、Love、Meta、Fighting Games 2022、Play with me、Sagittarius、Electronic music）：逐帧转为 312 LED 数据，保留原始播放速度（25/33 fps），加入「官方」模式、缩略图画廊、自动播放与停止。
- 左侧栏 AniMe Vision 从空占位改为真实页面：展示已连接的 AniMe Matrix 键盘和完整点阵编辑器，并提供「设备详情」入口；设备详情里的 AniMe 矩阵标签保留，两者复用同一编辑器。
- ROG STRIX FLARE II ANIMATE 的 AniMe Matrix 已适配：用 `0xFF02` 无编号 1024 字节帧（`60 81 ...`）驱动 312 颗 LED；键盘详情新增「AniMe 矩阵」标签，支持真实错位点阵画板、清空 / 全亮 / ROG 预设、波浪动画与灰度亮度。官方内容库已接入；本地 GIF 导入和板载存储未实现。
- 新设备：ROG STRIX FLARE II ANIMATE（`0x19FC`）接入标准 Aura `0x51 0x2C` 键盘协议，支持 10 种灯效（含涟漪 / 流沙）；ROG PELTA (2.4GHz)（`0x1B84`）按耳机识别，详情页有系统输出音量；Aura Sync 的同步设备列表只保留真正可控灯光的设备。
- FALCHION / FALCHION ACE HFX 补齐「涟漪」「流沙」到 10 种灯效；Wave / Ripple / Quicksand 使用 OpenRGB 兼容的多色停点报文。
- Aura灯效只列出所有已启用设备共同支持的灯效；唯一的兼容例外是彩虹 —— 龙鳞 Ace 鼠标用彩色循环写入。勾选设备变化后，保存的灯效若不再兼容会自动回退到首个共同灯效。
- 首页左列重排：设备名称 / CPU / GPU / 系统设置块下移到「设备」区上方；左列从 300 加宽到 380（侧栏收起 480），外设图标整体放大、名称字号也加大。
- 按 Windows 版 Armoury Crate 实机截图重做首页/设备页的骨架：CPU 在左 GPU 在右、官方 4 列数据行、单行设备墙、官方设备名称与“安静/性能/增强/手动”文案；20 周年背景水印现在只在选中 20 周年主题时显示。
- 修复截图/退出后 macOS 恢复“无窗口”状态、下次打开看不到主窗口的问题。
- 左上角三条杠可收起侧边栏为图标导航栏；收起后首页左侧加宽并多显示一个设备，图标也更大；状态会记住。
- 耳机详情页（设备 → 点 ROG DELTA S）：灯光 / 音量 两个标签；灯光支持 5 种真实灯效和颜色，音量读取并写入 macOS 当前默认输出设备的音量与静音。
- 鼠标详情页（设备 → 点 ROG 龙鳞 Ace AimLab 合作版）：只保留灯光 / 电量，灯光支持 4 种真实灯效、亮度、颜色和开关；DPI、轮询率、直线修正、定位角度、按键映射等 macOS 不可用项已移除。
- 新增键盘详情页（设备 → 点键盘）：标题 ROG FALCHION / FALCHION NX，只保留可用的「灯光」「电量」两个标签；灯光页为实际支持的 8 种灯效网格 + 右侧预览 + 亮度 / 速度 / 颜色控制 + 重置；电量页按 Windows 的无线省电界面重做：大电池图标 + 100% / 充电状态、电池信息与官方键盘图；低电量灯光警示、空闲休眠、省电模式因 macOS 无法写入已省略。按键、触控条、固件更新已移除。
- 系统设置的「灯光」标签按 Windows 版改成图标灯效网格 + 右侧预览卡：用 0x5D feature report 探测固件，本机 N-KEY 回报 type=0x03 per-key，已补齐到 12 种（恒亮 / 呼吸 / 闪烁 / 彩色循环 / 彩虹 / 彗星 / 跳跃闪烁 / 繁星 / 雨滴 / 触发 / 激光 / 涟漪），可开关、调速度、恢复默认值；「设置」打开灯光详细面板，高级灯效区跳到 Aura Sync。
- 新增「系统设置」页面：设备页点笔记本进入；系统配置 / 内存 / GPU 性能 / 灯光 / 音频 5 个标签（按用户要求移除了自定义快捷键），2×4 选项卡片、CPU 核心只读信息、可设低电量模式/保持唤醒/内建键盘灯/登录启动/菜单栏 CPU/刷新间隔/启动页面/设备名称。
- 设备页 ROG OMNI RECEIVER 图标换成 Windows 版截图里的官方双接收器图（抠透明背景）；设备图片映射补上 OMNI。
- 设置页按 Windows 版重做：一般设置 / 更新中心 / 关于 三个标签、启动页面下拉、深色主题卡片（ROG / TUF GAMING / ASUS PRIME / ProArt / 20 周年）、设备图片风格和更多设置；浅色模式、根据系统设置现在都能实际切换，全应用使用动态深浅配色（背景、面板、文字、边框与浮层）。
- 灯效 & Aura Sync 页按 Windows 版重做：同步设备 / Aura灯效 两个标签，全选、设备卡片、设置设备灯光弹窗、Aura 性能模式和连接 Hue 区；按用户要求移除了 AI神光同步。

## 0.1.0 — 2026-12-25

首个公开版本，非官方、个人黑苹果项目。

### 新增
- Armoury Crate 6 风格首页：枪神 7 官方产品图、CPU / GPU / 风扇 / 内存面板、操作模式、2×2 外设卡片。
- 「设备」页：只显示本机与实时识别到的 ROG 外设，不再和系统监控页混在一起。
- ROG Aura Sync：FALCHION、FALCHION ACE HFX、内建 N-KEY、HARPE ACE（OMNI）灯控；修改后自动写入，无需再点「应用灯光」。
- 设备插拔改用 IOHIDManager 热插拔回调，1.5 秒轮询兜底。
- FALCHION / HARPE 电量读取（0x12 0x01 / 0x12 0x07）。
- 设备显示名称可在「设置 → 外观」自定义；CPU / GPU / 系统型号改为读取系统信息。
- 侧栏清理：去掉未实现的 Aura 壁纸、Content Platform、Feature Library。
- 签名改用稳定的 designated requirement，避免每次重建后输入监控授权失效。

### 已知问题
- **ROG DELTA S 的灯控当前仍不生效**：app 内写入返回 OK 且收到 ACK，但读回的灯光配置为 0；需要该固件版本的 USBPcap 抓包进一步确认。
- 本机 SMC 未暴露风扇键（FNum=0），风扇控制不可用。
- GPU 频率 / 电压 / 显存频率等字段本机取不到，界面显示 `—`。
- 除已列出的型号外，其他 ROG 型号未适配；非 ASUS 设备不会被枚举。
- 不是通用 Armoury Crate 替代品，仅在 ROG 枪神 7（i9-13980HX / RTX 4060 / 16 GB / macOS 26.7.4 黑苹果）上验证。
