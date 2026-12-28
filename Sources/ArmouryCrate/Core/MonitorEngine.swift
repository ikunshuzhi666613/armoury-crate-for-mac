import Foundation
import Combine

struct HistoryPoint: Identifiable, Equatable {
    let id: Int
    let date: Date
    let cpu: Double
    let memory: Double
    let gpu: Double
    let rx: Double
    let tx: Double
}

struct SystemSnapshot {
    var timestamp: Date = .distantPast
    var cpu: CPUSample = CPUSample()
    var memory: MemorySample = MemorySample()
    var disk: DiskSample = DiskSample()
    var network: NetworkSample = NetworkSample()
    var battery: BatteryInfo? = nil
    var sensors: SensorSnapshot = SensorSnapshot()
    var gpu: GPUInfo? = nil
    var loadAverage: [Double] = [0, 0, 0]
    var uptime: TimeInterval = 0

    var memoryFraction: Double {
        memory.total > 0 ? Double(memory.used) / Double(memory.total) : 0
    }
    var diskFraction: Double {
        disk.total > 0 ? Double(disk.used) / Double(disk.total) : 0
    }
}

@MainActor
final class MonitorEngine: ObservableObject {
    @Published private(set) var snapshot = SystemSnapshot()
    @Published private(set) var history: [HistoryPoint] = []
    @Published private(set) var isSampling = true
    @Published private(set) var gpuName = "GPU"
    @Published private(set) var sampleCount = 0

    let info: StaticSystemInfo
    let smc: SMCReader

    private let cpuSampler = CPUSampler()
    private let memorySampler = MemorySampler.self
    private let diskSampler = DiskSampler.self
    private let networkSampler = NetworkSampler()
    private let batterySampler = BatterySampler.self
    private let gpuSampler = GPUSampler()

    private var timer: Timer?
    private var pointId = 0
    private let maxHistory = 180
    private var gpuNameLoaded = false
    private var lastACPIFanSample = Date.distantPast
    private var cachedACPIFanReading: ACPIFanReading?

    var interval: TimeInterval = 1.0
    @Published var isPaused: Bool = false {
        didSet { isSampling = !isPaused }
    }

    init() {
        info = StaticSystemInfo.load()
        smc = SMCReader()
        if let registryName = GPUSampler.registryName(), !registryName.isEmpty {
            gpuName = registryName
        } else if let cached = UserDefaults.standard.string(forKey: "lastGPUName"), !cached.isEmpty {
            gpuName = cached
        }
        // Warm up the CPU sampler so the first real tick has meaningful data.
        _ = cpuSampler.sample()
        _ = networkSampler.sample()
        tick()
        schedule()
        loadGPUName()
    }

    deinit {
        timer?.invalidate()
    }

    func setPaused(_ paused: Bool) {
        isPaused = paused
    }

    func setInterval(_ newValue: TimeInterval) {
        guard newValue != interval else { return }
        interval = newValue
        schedule()
    }

    func refreshNow() {
        tick()
    }

    private func schedule() {
        timer?.invalidate()
        let t = Timer(timeInterval: max(0.25, interval), repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        guard !isPaused else { return }
        let now = Date()
        let cpuSample = cpuSampler.sample()
        let memorySample = memorySampler.sample()
        let diskSample = diskSampler.sample()
        let networkSample = networkSampler.sample()
        var sensorSample = smc.read()
        if FanHardware.isInstalled {
            if now.timeIntervalSince(lastACPIFanSample) >= 2 {
                lastACPIFanSample = now
                if let reading = FanHardware.readStatus() {
                    cachedACPIFanReading = reading
                }
            }
            if let reading = cachedACPIFanReading {
                sensorSample.fanSpeeds = reading.speeds
                sensorSample.fanCount = 3
            }
        }

        var load = [Double](repeating: 0, count: 3)
        if getloadavg(&load, 3) < 0 { load = [0, 0, 0] }

        var next = SystemSnapshot()
        next.timestamp = now
        next.cpu = cpuSample
        next.memory = memorySample
        next.disk = diskSample
        next.network = networkSample
        next.battery = batterySampler.sample()
        next.sensors = sensorSample
        next.gpu = gpuSampler.sample(name: gpuName)
        next.loadAverage = load
        next.uptime = ProcessInfo.processInfo.systemUptime
        snapshot = next
        sampleCount += 1

        pointId += 1
        history.append(HistoryPoint(
            id: pointId,
            date: now,
            cpu: cpuSample.total,
            memory: next.memoryFraction,
            gpu: next.gpu?.utilization ?? 0,
            rx: networkSample.rxRate,
            tx: networkSample.txRate
        ))
        if history.count > maxHistory {
            history.removeFirst(history.count - maxHistory)
        }
    }

    private func loadGPUName() {
        guard !gpuNameLoaded else { return }
        gpuNameLoaded = true
        Task {
            let name = await Task.detached(priority: .utility) { Self.fetchGPUName() }.value
            if let name, !name.isEmpty {
                self.gpuName = name
                UserDefaults.standard.set(name, forKey: "lastGPUName")
                self.refreshNow()
            }
        }
    }

    nonisolated private static func fetchGPUName() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPDisplaysDataType", "-json"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = json["SPDisplaysDataType"] as? [[String: Any]],
                  let first = items.first else { return nil }
            return (first["_name"] as? String) ?? (first["sppci_model"] as? String)
        } catch {
            return nil
        }
    }
}
