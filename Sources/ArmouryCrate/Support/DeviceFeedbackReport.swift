import Foundation
import IOKit.hid

/// Everything the app can currently see about ROG hardware, formatted for a
/// user-submitted GitHub issue. Serial numbers are intentionally omitted.
enum DeviceFeedbackReport {
    @MainActor
    static func make(peripherals: ROGPeripheralManager, info: StaticSystemInfo, gpuName: String) -> String {
        var lines: [String] = []
        lines.append("### 环境")
        lines.append("- App: Armoury Crate for Mac v\(AppMeta.version) (\(AppMeta.build))")
        lines.append("- macOS: \(info.osVersion)")
        lines.append("- 机型: \(info.model)")
        lines.append("- CPU: \(info.cpuName) · \(info.physicalCores) 核 / \(info.logicalCores) 线程")
        lines.append("- GPU: \(gpuName)")
        lines.append("- 内存: \(Fmt.bytes(info.memoryBytes))")
        lines.append("- Kernel: \(info.kernelVersion)")
        lines.append("- 输入监控权限: \(IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted ? "已允许" : "未允许或未知")")
        lines.append("- ASUS HID 管理器: \(peripherals.hidAvailable ? "已打开" : "打开失败") (0x\(String(UInt32(bitPattern: peripherals.hidOpenResult), radix: 16)))")
        lines.append("")
        lines.append("### ASUS HID 设备（\(peripherals.devices.count) 台）")

        if peripherals.devices.isEmpty {
            lines.append("（未发现 ASUS HID 设备）")
        }
        for (index, device) in peripherals.devices.enumerated() {
            lines.append("#### \(index + 1). \(device.name)")
            lines.append("- VID:PID: \(device.vendorProductID)")
            lines.append("- 类型: \(device.kind.rawValue) · 内建: \(device.isBuiltIn ? "是" : "否") · 传输: \(device.transport)")
            lines.append("- 灯光支持: \(device.lightingSupport.label) · 内部: \(String(describing: device.lightingSupport))")
            if !device.lightingSupport.effects.isEmpty {
                lines.append("- 已映射灯效: " + device.lightingSupport.effects.map(\.rawValue).joined(separator: ", "))
            }
            lines.append("- 亮度可调: \(device.lightingSupport.supportsBrightnessControl ? "是" : "否") · 速度可调: \(device.lightingSupport.supportsAnimationSpeed ? "是" : "否")")
            lines.append("- AniMe Matrix 接口: \(device.animeMatrixInterface != nil ? "有" : "无")")
            if let note = device.notes, !note.isEmpty { lines.append("- 说明: \(note)") }
            lines.append("- HID 接口:")
            let interfaces = device.interfaces.sorted {
                ($0.usagePage, $0.usage) < ($1.usagePage, $1.usage)
            }
            for item in interfaces {
                lines.append(String(format: "  - usagePage=0x%04X usage=%d · in=%d · out=%d · feature=%d",
                                    item.usagePage, item.usage, item.maxInputReportSize,
                                    item.maxOutputReportSize, item.maxFeatureReportSize))
            }
            lines.append("")
        }
        lines.append("> 设备序列号未包含；以上内容由本机直接读取，不会自动上传。")
        return lines.joined(separator: "\n")
    }
}
