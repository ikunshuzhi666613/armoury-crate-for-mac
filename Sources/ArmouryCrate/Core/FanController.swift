import Foundation
import Combine

@MainActor
final class FanController: ObservableObject {
    enum ControlMode: String {
        case auto
        case manual
    }

    @Published var targetRPM: Double = 2800 {
        didSet { UserDefaults.standard.set(targetRPM, forKey: "fanTargetRPM") }
    }
    /// Duty cycle for the ACPI three-fan backend (0…100%).
    @Published var targetPercent: Double = 30 {
        didSet { UserDefaults.standard.set(targetPercent, forKey: "fanTargetPercent") }
    }
    @Published private(set) var mode: ControlMode = .auto
    @Published var message: StatusMessage?

    private let smc: SMCReader

    init(smc: SMCReader) {
        self.smc = smc
        if let stored = UserDefaults.standard.object(forKey: "fanTargetRPM") as? Double, stored > 0 {
            targetRPM = stored
        }
        if let stored = UserDefaults.standard.object(forKey: "fanTargetPercent") as? Double,
           stored >= 0, stored <= 100 {
            targetPercent = stored
        }
    }

    /// The G614JV has three ACPI fans (CFAN / GFAN / SFAN) which the setuid
    /// helper can see even though AppleSMC reports FNum=0.
    var usesACPIFans: Bool { FanHardware.isInstalled }
    var fanCount: Int { usesACPIFans ? 3 : smc.fanCount }
    var canControlFans: Bool { usesACPIFans || smc.canControlFans }
    var smcAvailable: Bool { smc.isAvailable }
    var keyCount: Int { smc.totalKeyCount }

    /// Called by the performance preset cards after their power policy succeeded.
    func applyPreset(_ percent: Int) {
        guard usesACPIFans else { return }
        let pct = max(0, min(100, percent))
        targetPercent = Double(pct)
        if FanHardware.set(percent: pct) {
            mode = .manual
            message = StatusMessage(text: L("三把风扇已设为 \(pct)% 固定转速。"), isError: false)
        } else {
            message = StatusMessage(text: L("ACPI 风扇助手执行失败，无法设置风扇转速。"), isError: true)
        }
    }

    /// Try to lock all fans to the requested speed.
    func applyManual() {
        if usesACPIFans {
            let pct = Int(targetPercent.rounded())
            if FanHardware.set(percent: pct) {
                mode = .manual
                message = StatusMessage(text: L("三把风扇已设为 \(pct)% 固定转速。"), isError: false)
            } else {
                message = StatusMessage(text: L("ACPI 风扇助手执行失败，无法设置风扇转速。"), isError: true)
            }
            return
        }

        guard canControlFans else {
            message = StatusMessage(text: L("本机没有可写的 SMC 风扇控制键，无法设置转速。"), isError: true)
            return
        }
        let rpm = Int(targetRPM.rounded())
        for index in 0..<smc.fanCount {
            if let error = smc.setFanTarget(index: index, rpm: rpm) {
                message = StatusMessage(text: error, isError: true)
                return
            }
        }
        mode = .manual
        message = StatusMessage(text: L("已向 \(smc.fanCount) 个风扇写入 \(rpm) RPM 目标转速。"), isError: false)
    }

    /// Return every fan to firmware automatic control.
    func restoreAuto() {
        if usesACPIFans {
            if FanHardware.restoreAuto() {
                mode = .auto
                message = StatusMessage(text: L("已恢复风扇自动控制。"), isError: false)
            } else {
                message = StatusMessage(text: L("ACPI 风扇助手执行失败，无法恢复自动控制。"), isError: true)
            }
            return
        }

        guard canControlFans else { return }
        for index in 0..<smc.fanCount {
            if let error = smc.setFanAuto(index: index) {
                message = StatusMessage(text: error, isError: true)
                return
            }
        }
        mode = .auto
        message = StatusMessage(text: L("已恢复风扇自动控制。"), isError: false)
    }
}
