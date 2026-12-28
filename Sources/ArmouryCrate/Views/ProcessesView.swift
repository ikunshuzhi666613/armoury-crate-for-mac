import SwiftUI

struct ProcessesView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var processes: ProcessStore

    @State private var query = ""
    @State private var pendingKill: ProcessItem?

    private var visible: [ProcessItem] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return processes.items }
        return processes.items.filter {
            $0.displayName.lowercased().contains(needle) || $0.command.lowercased().contains(needle)
        }
    }

    var body: some View {
        let accent = app.accentTheme
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 13) {
                header(accent: accent)
                toolRow(accent: accent)
                if let message = processes.message {
                    MessageBanner(message: message)
                }
                tableCard(accent: accent)
                footer()
            }
            .padding(.horizontal, 26)
            .padding(.top, 24)
            .padding(.bottom, 24)
        }
        .task {
            while !Task.isCancelled {
                processes.refresh()
                try? await Task.sleep(nanoseconds: 2_500_000_000)
            }
        }
        .alert(L("结束进程？"), isPresented: killAlertBinding) {
            Button(L("结束进程"), role: .destructive) {
                if let item = pendingKill { processes.terminate(item) }
                pendingKill = nil
            }
            Button(L("取消"), role: .cancel) { pendingKill = nil }
        } message: {
            if let item = pendingKill {
                Text(L("将向「\(item.displayName)」（PID \(item.pid)）发送 SIGTERM。未保存的工作可能会丢失。"))
            }
        }
    }

    private var killAlertBinding: Binding<Bool> {
        Binding(get: { pendingKill != nil }, set: { if !$0 { pendingKill = nil } })
    }

    private func header(accent: AccentTheme) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Process Manager")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(Pal.textPrimary)
                Text("PROCESS WATCH  //  SORTED BY CPU")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .tracking(1.3)
                    .foregroundStyle(Pal.textTertiary)
            }
            Spacer()
            Button {
                processes.refresh()
            } label: {
                Label(L("刷新"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
        }
    }

    private func toolRow(accent: AccentTheme) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Pal.textTertiary)
                TextField(L("筛选进程名或路径…"), text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(Pal.textPrimary)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Pal.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .frame(maxWidth: 300)
            .background(RoundedRectangle(cornerRadius: 9).fill(Pal.panel))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Pal.border, lineWidth: 1))

            infoChip(L("全部进程"), "\(processes.totalCount)", accent.primary)
            infoChip(L("显示前 24 个"), L("按 CPU 排序"), Pal.textTertiary)
            if let last = processes.lastRefresh {
                infoChip(L("最近刷新"), last.shortClock, Pal.textTertiary)
            }
            Spacer()
            if processes.isRefreshing {
                ProgressView().controlSize(.small)
            }
        }
    }

    private func infoChip(_ label: String, _ value: String, _ tint: Color) -> some View {
        HStack(spacing: 5) {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(Pal.textTertiary)
            Text(value)
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(tint == Pal.textTertiary ? Pal.textSecondary : tint)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Pal.overlay(0.035)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Pal.border, lineWidth: 1))
    }

    private func tableCard(accent: AccentTheme) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(L("进程"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("PID")
                    .frame(width: 62, alignment: .trailing)
                Text("CPU")
                    .frame(width: 92, alignment: .trailing)
                Text(L("内存"))
                    .frame(width: 128, alignment: .trailing)
                Text(L("操作"))
                    .frame(width: 30, alignment: .center)
            }
            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
            .tracking(1.0)
            .foregroundStyle(Pal.textTertiary)
            .padding(.horizontal, 15)
            .padding(.vertical, 11)

            Rectangle().fill(Pal.border).frame(height: 1)

            if visible.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "list.bullet.rectangle")
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(Pal.textTertiary)
                    Text(query.isEmpty ? L("正在读取进程列表…") : L("没有匹配的进程"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Pal.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(visible.enumerated()), id: \.element.pid) { index, item in
                        ProcessRow(item: item,
                                   rank: index + 1,
                                   accent: accent,
                                   isProtected: item.pid <= 1 || item.pid == processes.currentPID)
                            .onTapGesture { }
                            .overlay(alignment: .trailing) {
                                Button {
                                    pendingKill = item
                                } label: {
                                    Image(systemName: "xmark.circle")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(Pal.textTertiary)
                                        .frame(width: 24, height: 24)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(item.pid <= 1 || item.pid == processes.currentPID)
                                .opacity(item.pid <= 1 || item.pid == processes.currentPID ? 0.25 : 1)
                                .help(L("结束进程"))
                                .padding(.trailing, 12)
                            }

                        if index < visible.count - 1 {
                            Rectangle().fill(Pal.border.opacity(0.55)).frame(height: 1).padding(.leading, 15)
                        }
                    }
                }
            }
        }
        .panel(radius: 15)
    }

    private func footer() -> some View {
        HStack(spacing: 7) {
            Image(systemName: "terminal")
                .font(.system(size: 10))
                .foregroundStyle(Pal.textTertiary)
            Text(L("数据来自 ps -axo pid,pcpu,pmem,rss,comm。每 2.5 秒自动刷新（仅本页）。结束进程发送 SIGTERM，系统关键进程与本应用自身已受保护。"))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.top, 2)
    }
}

struct ProcessRow: View {
    let item: ProcessItem
    let rank: Int
    let accent: AccentTheme
    let isProtected: Bool

    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Text("\(rank)")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(Pal.textTertiary)
                .frame(width: 18, alignment: .trailing)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(item.detailPath)
                    .font(.system(size: 8.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(Pal.textTertiary.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("\(item.pid)")
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(Pal.textSecondary)
                .frame(width: 62, alignment: .trailing)

            VStack(alignment: .trailing, spacing: 3) {
                Text(String(format: "%.1f%%", item.cpu))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(item.cpu > 50 ? Pal.warning : Pal.textPrimary)
                MeterBar(value: min(1, item.cpu / 100), tint: item.cpu > 50 ? Pal.warning : accent.primary, height: 2)
                    .frame(width: 64)
            }
            .frame(width: 92, alignment: .trailing)

            Text("\(String(format: "%.1f%%", item.memoryPercent)) · \(Fmt.bytes(UInt64(max(0, item.rssKB)) * 1024))")
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundStyle(Pal.textSecondary)
                .frame(width: 128, alignment: .trailing)
                .lineLimit(1)

            Color.clear.frame(width: 30, height: 1)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 8)
        .background(hovering ? Pal.overlay(0.035) : Color.clear)
        .onHover { hovering = $0 }
    }
}
