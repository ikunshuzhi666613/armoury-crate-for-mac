import Foundation

struct ProcessItem: Identifiable, Hashable {
    let pid: Int32
    let cpu: Double
    let memoryPercent: Double
    let rssKB: Int
    let command: String

    var id: Int32 { pid }

    var displayName: String {
        let trimmed = command.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return "pid \(pid)" }
        let last = (trimmed as NSString).lastPathComponent
        return last.isEmpty ? trimmed : last
    }

    var detailPath: String {
        command
    }
}

@MainActor
final class ProcessStore: ObservableObject {
    @Published private(set) var items: [ProcessItem] = []
    @Published private(set) var totalCount: Int = 0
    @Published private(set) var lastRefresh: Date?
    @Published private(set) var isRefreshing = false
    @Published var message: StatusMessage?

    let currentPID: Int32 = getpid()
    private var isInFlight = false

    func refresh() {
        guard !isInFlight else { return }
        isInFlight = true
        isRefreshing = true
        Task {
            let result = await Task.detached(priority: .utility) { Self.scan() }.value
            self.items = result.items
            self.totalCount = result.total
            self.lastRefresh = Date()
            self.isRefreshing = false
            self.isInFlight = false
        }
    }

    /// Send SIGTERM. Returns nil on success, otherwise an error message.
    @discardableResult
    func terminate(_ item: ProcessItem) -> String? {
        guard item.pid > 1, item.pid != currentPID else {
            return L("无法结束系统关键进程或本应用自身。")
        }
        let result = kill(item.pid, SIGTERM)
        if result == 0 {
            message = StatusMessage(text: L("已向 \(item.displayName)（PID \(item.pid)）发送结束信号。"), isError: false)
            refresh()
            return nil
        }
        let text = String(cString: strerror(errno))
        let errorText = L("无法结束 \(item.displayName)：\(text)")
        message = StatusMessage(text: errorText, isError: true)
        return errorText
    }

    nonisolated static func scan() -> (items: [ProcessItem], total: Int) {
        var result = PerformanceController.runProcess(
            "/bin/ps",
            ["-axo", "pid=,pcpu=,pmem=,rss=,comm=", "-r"]
        )
        if result.status != 0 || result.stdout.isEmpty {
            // Some minimal environments behave differently without -r; retry and sort ourselves.
            result = PerformanceController.runProcess(
                "/bin/ps",
                ["-axo", "pid=,pcpu=,pmem=,rss=,comm="]
            )
        }
        var items: [ProcessItem] = []
        for rawLine in result.stdout.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let parts = line.split(maxSplits: 4, omittingEmptySubsequences: true, whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count >= 5,
                  let pid = Int32(parts[0]),
                  let cpu = Double(parts[1]),
                  let mem = Double(parts[2]),
                  let rss = Int(parts[3]) else { continue }
            let command = String(parts[4]).trimmingCharacters(in: .whitespaces)
            items.append(ProcessItem(pid: pid, cpu: cpu, memoryPercent: mem, rssKB: rss, command: command))
        }
        let total = items.count
        items.sort { $0.cpu > $1.cpu }
        return (Array(items.prefix(24)), total)
    }
}
