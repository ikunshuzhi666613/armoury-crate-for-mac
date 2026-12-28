import Foundation

/// A command-line self-test of the sampling layer: `ArmouryCrate --selftest`.
enum SelfTest {
    @MainActor
    static func run() {
        print("=== Armoury Crate self-test ===")
        let info = StaticSystemInfo.load()
        print("machine: model=\(info.model) cpu=\(info.cpuName) cores=\(info.physicalCores)/\(info.logicalCores) mem=\(Fmt.bytes(info.memoryBytes)) os=\(info.osVersion) kernel=\(info.kernelVersion)")

        let smc = SMCReader()
        print("smc: available=\(smc.isAvailable) keys=\(smc.totalKeyCount) fans=\(smc.fanCount) canControl=\(smc.canControlFans)")
        let sensors = smc.read()
        print("sensors: cpuTemp=\(Fmt.temperature(sensors.cpuTemperature)) hottest=\(Fmt.temperature(sensors.hottest)) cores=\(sensors.coreTemperatures.count) fans=\(sensors.fanSpeeds)")
        if let fan = FanHardware.readStatus() {
            print("acpiFans: cpu=\(Int(fan.cpu)) gpu=\(Int(fan.gpu)) mid=\(Int(fan.mid)) helper=\(FanHardware.helperPath)")
        } else {
            print("acpiFans: unavailable")
        }
        print("sensorKeys: \(sensors.temperatureKeys.map { "\($0.0)=\(String(format: "%.0f", $0.1))" }.joined(separator: " "))")

        let cpu = CPUSampler()
        _ = cpu.sample()
        usleep(400_000)
        let cpuSample = cpu.sample()
        print("cpu: total=\(Fmt.percent1(cpuSample.total)) user=\(Fmt.percent1(cpuSample.user)) sys=\(Fmt.percent1(cpuSample.system)) cores=\(cpuSample.perCore.count) perCore=\(cpuSample.perCore.map { String(format: "%.0f", $0 * 100) }.joined(separator: ","))")

        let memory = MemorySampler.sample()
        print("memory: used=\(Fmt.bytes(memory.used)) / \(Fmt.bytes(memory.total)) app=\(Fmt.bytes(memory.app)) wired=\(Fmt.bytes(memory.wired)) compressed=\(Fmt.bytes(memory.compressed)) swap=\(Fmt.bytes(memory.swapUsed))/\(Fmt.bytes(memory.swapTotal))")

        let disk = DiskSampler.sample()
        print("disk: used=\(Fmt.bytes(disk.used)) / \(Fmt.bytes(disk.total))")

        let network = NetworkSampler()
        _ = network.sample()
        usleep(300_000)
        let net = network.sample()
        print("network: rx=\(Fmt.rate(net.rxRate)) tx=\(Fmt.rate(net.txRate)) total rx=\(Fmt.bytes(net.rxTotal)) tx=\(Fmt.bytes(net.txTotal))")

        if let battery = BatterySampler.sample() {
            print("battery: \(String(format: "%.0f", battery.percent))% charging=\(battery.isCharging) ac=\(battery.isPluggedIn) health=\(battery.health.map { String(format: "%.1f%%", $0 * 100) } ?? "-") cycles=\(battery.cycleCount.map(String.init) ?? "-") temp=\(battery.temperatureC.map { String(format: "%.1f", $0) } ?? "-") full=\(battery.fullCapacityMah.map(String.init) ?? "-")mAh design=\(battery.designCapacityMah.map(String.init) ?? "-")mAh")
        } else {
            print("battery: none")
        }

        let gpu = GPUSampler().sample(name: "GPU")
        print("gpu: \(gpu?.name ?? "none") util=\(gpu?.utilization.map { Fmt.percent1($0) } ?? "-") memUtil=\(gpu?.memoryUtilization.map { Fmt.percent1($0) } ?? "-") temp=\(gpu?.temperatureC.map { String(format: "%.0f°C", $0) } ?? "-")")

        let settings = PerformanceController.readPowerSettings()
        print("pmset: acLowPower=\(String(describing: settings.acLowPower)) batteryLowPower=\(String(describing: settings.batteryLowPower)) onAC=\(settings.onAC)")

        if CommandLine.arguments.contains("--powertest") {
            let controller = PerformanceController()
            print("powertest: initial mode=\(controller.appliedMode.rawValue) lowPowerAny=\(controller.lowPowerAny) onAC=\(controller.onACPower)")
            controller.request(.balanced)
            print("powertest: request balanced -> mode=\(controller.appliedMode.rawValue) pending=\(String(describing: controller.pendingMode?.rawValue)) message=\(controller.message?.text ?? "-")")
            controller.request(.turbo)
            print("powertest: request turbo -> mode=\(controller.appliedMode.rawValue) pending=\(String(describing: controller.pendingMode?.rawValue)) caffeinate=\(controller.caffeinateActive)")
            controller.request(.balanced)
            print("powertest: back to balanced -> mode=\(controller.appliedMode.rawValue) caffeinate=\(controller.caffeinateActive)")
            controller.request(.silent)
            print("powertest: request silent -> pending=\(String(describing: controller.pendingMode?.rawValue)) (expected requires-admin confirmation)")
            controller.cancelPending()
            controller.shutdown()
        }

        let apps = AppLibrary.scanAll(customPaths: [])
        print("apps: total=\(apps.count) games=\(apps.filter(\.isGame).count)")
        for app in apps.prefix(30) { print("  - \(app.name) [\(app.categoryLabel)] \(app.bundleIdentifier ?? "-")") }

        let processes = ProcessStore.scan()
        print("processes: total=\(processes.total) top:")
        for item in processes.items.prefix(5) { print("  - \(item.pid) \(String(format: "%.1f", item.cpu))% \(item.displayName)") }

        if CommandLine.arguments.contains("--rog") {
            let manager = ROGPeripheralManager()
            print("rog devices: \(manager.devices.count) hidAvailable=\(manager.hidAvailable) hidOpenResult=0x\(String(UInt32(bitPattern: manager.hidOpenResult), radix: 16))")
            for device in manager.devices {
                print("  - \(device.name) vid:pid=\(device.vendorProductID) kind=\(device.kind.rawValue) loc=0x\(String(device.locationID, radix: 16)) transport=\(device.transport) support=\(device.lightingSupport.label) usagePages=\(device.usagePages) serial=\(device.serialDisplay)")
                print("      interfaces: " + device.interfaces.map { String(format: "page=0x%04X usage=%d in=%d out=%d feature=%d", $0.usagePage, $0.usage, $0.maxInputReportSize, $0.maxOutputReportSize, $0.maxFeatureReportSize) }.joined(separator: " | "))
                print("      note: \(device.notes ?? "-")")
            }
            if CommandLine.arguments.contains("--feedbackreport") {
                let report = DeviceFeedbackReport.make(peripherals: manager, info: info, gpuName: L("未在命令行采样"))
                print("feedback-report-begin")
                print(report)
                print("feedback-report-end length=\(report.count)")
            }
            if CommandLine.arguments.contains("--firmwareprobe") {
                print("firmwareprobe: " + manager.laptopAuraFirmwareInfo())
            }
            if CommandLine.arguments.contains("--peltastate") {
                print("peltastate: " + manager.peltaLightingStateSummary())
            }
            if CommandLine.arguments.contains("--animatetest"),
               let flare = manager.devices.first(where: { $0.productID == 0x19FC }) {
                print("animatetest interface: \(flare.animeMatrixInterface != nil ? "0xFF02 1024-byte" : "MISSING")")
                print("animatetest write: " + (manager.writeAniMeMatrixFrame(for: flare, levels: AniMeMatrix.rogPattern(), brightness: 0.7) ?? "OK"))
                usleep(900_000)
                print("animatetest clear: " + (manager.writeAniMeMatrixFrame(for: flare, levels: AniMeMatrix.blankPixels(), brightness: 1.0) ?? "OK"))
            }
            if CommandLine.arguments.contains("--peltalighttest"),
               let pelta = manager.devices.first(where: { $0.productID == 0x1B84 }) {
                let before = manager.peltaLightingStateSummary()
                print("peltalight before: " + before)
                var trial = manager.setting(for: pelta.id)
                trial.enabled = true
                trial.effect = .breathing
                trial.brightness = 0.4
                trial.red = 0.1; trial.green = 0.6; trial.blue = 1.0
                print("peltalight apply: " + (manager.applyLighting(to: pelta, setting: trial) ?? "OK"))
                usleep(350_000)
                print("peltalight after: " + manager.peltaLightingStateSummary())

                // Restore the previous raw lighting state (mode, brightness, RGB).
                if let regex = try? NSRegularExpression(pattern: "mode=(\\d+) brightness=(\\d+) rgb=(\\d+),(\\d+),(\\d+)"),
                   let m = regex.firstMatch(in: before, range: NSRange(before.startIndex..., in: before)),
                   let r1 = Range(m.range(at: 1), in: before), let r2 = Range(m.range(at: 2), in: before),
                   let r3 = Range(m.range(at: 3), in: before), let r4 = Range(m.range(at: 4), in: before),
                   let r5 = Range(m.range(at: 5), in: before),
                   let mode = Int(before[r1]), let level = Int(before[r2]),
                   let red = Int(before[r3]), let green = Int(before[r4]), let blue = Int(before[r5]) {
                    var restore = trial
                    switch mode {
                    case 1: restore.effect = .staticColor
                    case 2: restore.effect = .breathing
                    case 3: restore.effect = .strobing
                    case 4: restore.effect = .spectrumCycle
                    default: restore.effect = .staticColor
                    }
                    restore.brightness = Double(level) / 100
                    restore.red = Double(red) / 255; restore.green = Double(green) / 255; restore.blue = Double(blue) / 255
                    print("peltalight restore: " + (manager.applyLighting(to: pelta, setting: restore) ?? "OK"))
                    usleep(350_000)
                    print("peltalight restored: " + manager.peltaLightingStateSummary())
                }
            }
            if CommandLine.arguments.contains("--deltastate"), let delta = manager.devices.first(where: { $0.productID == 0x1943 }) {
                print("deltastate before: " + manager.deltaSLightingStateSummary())
                var test = manager.setting(for: delta.id)
                test.enabled = true
                test.effect = .breathing
                test.red = 1; test.green = 0; test.blue = 0
                print("deltastate apply: " + (manager.applyLighting(to: delta, setting: test) ?? "OK"))
                print("deltastate after: " + manager.deltaSLightingStateSummary())
                var back = manager.setting(for: delta.id)
                back.effect = .staticColor
                print("deltastate restore: " + (manager.applyLighting(to: delta, setting: back) ?? "OK"))
                print("deltastate restored: " + manager.deltaSLightingStateSummary())
            }
            if CommandLine.arguments.contains("--battest") {
                manager.refreshBatteryLevels()
                for device in manager.devices {
                    if let level = manager.batteryLevels[device.id] {
                        print("battest \(device.name): \(level)% charging=\(manager.batteryCharging[device.id] ?? false)")
                    } else if manager.supportsBattery(device) {
                        print("battest \(device.name): no response")
                    }
                }
            }
            if CommandLine.arguments.contains("--lighttest"), let falchion = manager.devices.first(where: { $0.productID == 0x193C }) {
                let setting = LightingSetting(red: 1.0, green: 0.16, blue: 0.3, brightness: 0.6, enabled: true)
                let error = manager.applyLighting(to: falchion, setting: setting)
                print("lighttest: \(error ?? L("OK — Aura 写包已发送"))")
            }
            if CommandLine.arguments.contains("--synctest") {
                let targets = manager.devices.filter { $0.lightingSupport.isControllable }
                let requests = targets.map { (device: $0, setting: manager.setting(for: $0.id)) }
                let sequentialStarted = Date()
                var sequentialFailures = 0
                for request in requests {
                    if manager.applyLighting(to: request.device, setting: request.setting) != nil { sequentialFailures += 1 }
                }
                let sequentialMS = Int(Date().timeIntervalSince(sequentialStarted) * 1000)
                let parallelStarted = Date()
                let failures = manager.applyLightingSimultaneously(requests)
                let parallelMS = Int(Date().timeIntervalSince(parallelStarted) * 1000)
                print("synctest: \(targets.count) devices, sequential=\(sequentialMS)ms (failures=\(sequentialFailures)), parallel=\(parallelMS)ms (failures=\(failures.count))")
                for (id, error) in failures.sorted(by: { $0.key < $1.key }) {
                    print("synctest failure \(id): \(error)")
                }
            }
            if CommandLine.arguments.contains("--effecttest") {
                for device in manager.devices where device.lightingSupport.isControllable {
                    let base = manager.setting(for: device.id)
                    for effect in device.lightingSupport.effects where effect != .staticColor {
                        var setting = base
                        setting.enabled = true
                        setting.effect = effect
                        setting.brightness = 0.75
                        setting.speed = 2
                        let error = manager.applyLighting(to: device, setting: setting)
                        print("effecttest \(device.name) [\(effect.rawValue)]: \(error ?? "OK")")
                        usleep(600_000)
                    }
                    var restored = base
                    restored.enabled = true
                    restored.effect = .staticColor
                    let error = manager.applyLighting(to: device, setting: restored)
                    print("effecttest \(device.name) restore static: \(error ?? "OK")")
                }
            }
        }
    }
}
