# Changelog

## Unreleased

- 按 Windows 版 Armoury Crate 实机截图重做首页/设备页的骨架：CPU 在左 GPU 在右、官方 4 列数据行、单行设备墙、官方设备名称与“安静/性能/增强/手动”文案；20 周年背景水印现在只在选中 20 周年主题时显示。
- 修复截图/退出后 macOS 恢复“无窗口”状态、下次打开看不到主窗口的问题。
- 左上角三条杠可收起侧边栏为图标导航栏；收起后首页左侧加宽并多显示一个设备，图标也更大；状态会记住。
- 设置页按 Windows 版重做：一般设置 / 更新中心 / 关于 三个标签、启动页面下拉、深色主题卡片（ROG / TUF GAMING / ASUS PRIME / ProArt / 20 周年）、设备图片风格和更多设置；浅色主题暂未适配并标灰。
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
