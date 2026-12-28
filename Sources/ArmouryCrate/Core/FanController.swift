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
    @Published private(set) var mode: ControlMode = .auto
    @Published var message: StatusMessage?

    private let smc: SMCReader

    init(smc: SMCReader) {
        self.smc = smc
        if let stored = UserDefaults.standard.object(forKey: "fanTargetRPM") as? Double, stored > 0 {
            targetRPM = stored
        }
    }

    var fanCount: Int { smc.fanCount }
    var canControlFans: Bool { smc.canControlFans }
    var smcAvailable: Bool { smc.isAvailable }
    var keyCount: Int { smc.totalKeyCount }

    /// Try to lock every SMC fan to the requested RPM.
    func applyManual() {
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
