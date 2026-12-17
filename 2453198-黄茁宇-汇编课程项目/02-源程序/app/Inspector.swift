import SwiftUI

struct ComparisonImage: View {
    let page: ScanPage
    let mode: ScanMode
    let compare: Bool
    let scale: CGFloat
    @State private var split: CGFloat = 0.5

    private func layer(_ image: CGImage) -> some View {
        Image(decorative: image, scale: 1).resizable()
            .interpolation(scale > 1.5 ? .none : .high)
    }

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack(alignment: .leading) {
                layer(page.image(mode))
                if compare {
                    layer(page.corners == nil ? page.original : page.aligned)
                        .mask(alignment: .leading) { Rectangle().frame(width: w * split) }
                    ZStack {
                        Rectangle().fill(.white).frame(width: 3)
                        Rectangle().fill(jade).frame(width: 1)
                        Image(systemName: "arrow.left.and.right")
                            .font(.headline).foregroundStyle(.white)
                            .frame(width: 30, height: 30).background(jade, in: Circle())
                            .overlay(Circle().stroke(.white, lineWidth: 2))
                    }
                    .frame(width: 36, height: h).contentShape(Rectangle())
                    .position(x: w * split, y: h / 2)
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("comparison"))
                        .onChanged { split = min(1, max(0, $0.location.x / max(1, w))) })
                    .accessibilityLabel("对比分隔线")
                    .accessibilityAdjustableAction { direction in
                        split = min(1, max(0, split + (direction == .increment ? 0.05 : -0.05)))
                    }
                }
            }
            .coordinateSpace(name: "comparison")
        }
    }
}

struct Adjustments: View {
    @ObservedObject var model: Workspace

    private func parameter(_ title: String, _ key: WritableKeyPath<ScanSettings, Int>,
                           _ range: ClosedRange<Double>, step: Double = 2) -> some View {
        let current = model.settings[keyPath: key]
        let binding = Binding<Double>(get: { Double(model.settings[keyPath: key]) }, set: { value in
            var next = model.settings
            next[keyPath: key] = Int(value.rounded())
            if next != model.settings {
                if key != \.background && model.mode != .binary { model.mode = .binary }
                model.adjust(next)
            }
        })
        return VStack(spacing: 5) {
            HStack {
                Text(title)
                Spacer()
                Text(key == \.strength ? String(format: "%.2f", Double(current)/100) : "\(current) px")
                    .monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: binding, in: range, step: step).accessibilityLabel(title)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            Toggle("原图对比", isOn: $model.compare).toggleStyle(.switch).font(.headline)
            Text(model.page?.corners == nil ? "拖动分隔线，左侧看原图，右侧看扫描效果。" :
                 "左侧为校正后的灰度原图，右侧为扫描效果。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Divider()
            HStack {
                Text("扫描参数").font(.headline)
                Spacer()
                if model.updating { ProgressView().controlSize(.small) }
                Button("重置") { model.adjust(.init()) }.buttonStyle(.link)
                    .disabled(model.settings == ScanSettings())
            }
            parameter("光照补偿窗口", \.background, 3...255)
            Divider()
            Text("黑白扫描 · Sauvola").font(.headline)
            parameter("局部阈值窗口", \.window, 3...127)
            parameter("阈值系数 k", \.strength, 5...50, step: 1)
            Text("减小 k 可保留更多浅色笔画，也可能引入背景噪点。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button { model.analyzing = true } label: {
                Label("性能分析", systemImage: "chart.bar").frame(maxWidth: .infinity)
            }.controlSize(.large).disabled(model.busy)
        }
        .padding(20).frame(width: 250)
        .background(.regularMaterial)
    }
}

struct PerformanceView: View {
    let page: ScanPage
    let encodeMS: Double?
    @Environment(\.dismiss) private var dismiss
    @State private var run = 0
    @State private var rows: [Measurement] = []
    @State private var failure: String?

    private func ms(_ t: Double) -> String { String(format: "%.2f", t) }
    private func memory(_ n: Int) -> String {
        n < 1048576 ? String(format: "%.1f KiB", Double(n)/1024)
                    : String(format: "%.1f MiB", Double(n)/1048576)
    }

    private var comparison: some View {
        let maxTime = max(0.001, rows.compactMap { $0.stats?.total_ms }.max() ?? 0)
        return Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 14) {
            GridRow {
                Text("处理路径").gridColumnAlignment(.leading)
                Text(page.corners == nil ? "灰度化" : "校正")
                Text("补偿")
                Text("二值化")
                Text("合计 (ms)")
                Text("相对耗时").gridColumnAlignment(.leading)
                Text("工作区")
                Text("差异像素")
            }.font(.callout).foregroundStyle(.secondary)
            Divider()
            ForEach(rows) { row in
                GridRow {
                    Text(row.id)
                    if let t = row.stats {
                        Text(ms(t.geometry_ms))
                        Text(ms(t.compensate_ms))
                        Text(ms(t.binary_ms))
                        Text(ms(t.total_ms)).bold()
                        Capsule().fill(jade.opacity(0.12)).frame(width: 94, height: 8)
                            .overlay(alignment: .leading) {
                                Capsule().fill(jade).frame(width: 94 * t.total_ms / maxTime)
                            }
                        Text(memory(t.workspace_bytes))
                        let diff = t.gray_diff + t.enhanced_diff + t.binary_diff
                        Text("\(t.gray_diff) / \(t.enhanced_diff) / \(t.binary_diff)")
                            .foregroundStyle(diff == 0 ? Color.primary : Color.orange)
                    } else {
                        Text("预计积分表超过 384 MiB，已跳过").foregroundStyle(.secondary).gridCellColumns(7)
                    }
                }
            }
        }.monospacedDigit()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Label("性能分析", systemImage: "chart.bar").font(.title2.bold())
                Spacer()
                if let base = rows.dropFirst().first?.stats, let last = rows.last?.stats,
                   last.total_ms > 0 {
                    Text("滚动 C++ 耗时 ÷ NEON 耗时   \(ms(base.total_ms / last.total_ms))×")
                        .monospacedDigit().bold()
                }
            }
            let s = page.settings
            Text("\(page.aligned.width) × \(page.aligned.height) px    补偿窗口 \(s.background)    阈值窗口 \(s.window)    k = \(ms(Double(s.strength)/100))")
                .foregroundStyle(.secondary)
            Group {
                if let failure { Text(failure) }
                else if rows.isEmpty { ProgressView("正在对照各条处理路径…") }
                else { comparison }
            }.frame(maxWidth: .infinity, minHeight: 212)
            Divider()
            Text("读取与解码   \(ms(page.decodeMS)) ms       PNG 编码   \(encodeMS.map { ms($0) + " ms" } ?? "当前预览尚未导出")")
                .monospacedDigit()
            VStack(alignment: .leading, spacing: 4) {
                Text("各路径固定选框，预热 1 次，取 3 次中合计耗时居中的一轮。合计不含定位、编解码和读写。")
                Text("工作区仅统计滤波缓冲。差异像素依次对比当前预览的输入灰度、增强灰度和黑白图。")
                Text(page.usesWarp ? "从滚动 C++ 开始逐项叠加汇编内核。" : "逐项叠加汇编内核。校正 JPEG 或 PNG 后可测第三个内核。")
            }.font(.callout).foregroundStyle(.secondary)
            HStack {
                Button("重新测量") { rows = []; failure = nil; run += 1 }
                    .disabled(rows.isEmpty && failure == nil)
                Spacer()
                Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(26).frame(minWidth: 760)
        .task(id: run) {
            let worker = Task.detached(priority: .userInitiated) { try page.measure() }
            do {
                let results = try await withTaskCancellationHandler {
                    try await worker.value
                } onCancel: { worker.cancel() }
                if !Task.isCancelled { rows = results }
            } catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }
}
