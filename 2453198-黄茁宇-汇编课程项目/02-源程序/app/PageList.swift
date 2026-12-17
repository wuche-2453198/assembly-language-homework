import SwiftUI

struct PageList: View {
    @ObservedObject var model: Workspace
    @State private var clearing = false
    @State private var copying = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("页面").font(.headline)
                Text("\(model.items.count)").monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                Button(action: model.choose) { Image(systemName: "plus") }
                    .help("添加页面").accessibilityLabel("添加页面")
            }.buttonStyle(.borderless).padding(15)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(model.items.enumerated()), id: \.element.id) { i, item in
                            Button { model.select(i) } label: { row(item, i) }
                                .buttonStyle(.plain).id(item.id)
                        }
                    }.padding(8)
                }
                .onChange(of: model.index, initial: true) { _, i in
                    if let i, model.items.indices.contains(i) { proxy.scrollTo(model.items[i].id) }
                }
            }
            Divider()
            HStack(spacing: 14) {
                Button { model.move(-1) } label: { Image(systemName: "arrow.up") }
                    .disabled(model.index == 0).help("上移一页").accessibilityLabel("上移一页")
                Button { model.move(1) } label: { Image(systemName: "arrow.down") }
                    .disabled(model.index == model.items.count - 1).help("下移一页").accessibilityLabel("下移一页")
                Spacer()
                Button(action: model.removeCurrent) { Image(systemName: "minus.circle") }
                    .help("从列表移除当前页，保留原文件").accessibilityLabel("移除当前页")
                Menu {
                    Button("将当前模式和参数应用到所有页…") { copying = true }
                        .disabled(model.page == nil || model.items.count < 2)
                    Button("清空列表…", role: .destructive) { clearing = true }
                } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden)
                    .fixedSize().accessibilityLabel("更多页面操作")
            }.buttonStyle(.borderless).font(.body).padding(15)
        }
        .frame(width: 186).background(.regularMaterial).disabled(model.busy)
        .confirmationDialog("清空页面列表？", isPresented: $clearing) {
            Button("清空列表", role: .destructive, action: model.clear)
        } message: { Text("将丢弃本次扫描的选框和参数。原文件会保留。") }
        .confirmationDialog("将当前设置应用到所有页？", isPresented: $copying) {
            Button("应用到所有页", action: model.copySettingsToAll)
        } message: { Text("各页的扫描模式、窗口和 k 将被覆盖，保留各自的四角选框。") }
    }

    private func row(_ item: ScanItem, _ i: Int) -> some View {
        let selected = model.index == i
        return HStack(spacing: 9) {
            Text("\(i + 1)").font(.callout.monospacedDigit().bold())
                .foregroundStyle(selected ? Color.white : Color.secondary)
                .frame(minWidth: 26, minHeight: 33)
                .background(selected ? jade : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 5))
            VStack(alignment: .leading, spacing: 4) {
                Text(item.source.lastPathComponent).lineLimit(1).truncationMode(.middle)
                HStack(spacing: 4) {
                    if item.failure != nil {
                        Label("待重试", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    } else {
                        if item.corners != nil { Image(systemName: "crop") }
                        Text(item.mode.rawValue)
                    }
                }.font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? jade.opacity(0.17) : .clear, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle()).help(item.source.path)
    }
}

struct FailedPage: View {
    @ObservedObject var model: Workspace
    let index: Int
    let item: ScanItem

    var body: some View {
        VStack(spacing: 15) {
            Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.orange)
            Text("第 \(index + 1) 页需要检查").font(.title2.bold())
            Text(item.source.lastPathComponent).lineLimit(1).truncationMode(.middle)
            Text(item.failure ?? "").foregroundStyle(.secondary)
            Text("请修复原文件后重试，或移除该页。检查完成后可重新导出整份文档。")
                .foregroundStyle(.secondary)
            HStack {
                Button("移除该页", action: model.removeCurrent)
                if item.corners != nil { Button("按整图重试", action: model.resetCropAndRetry) }
                Button("重试") { model.select(index) }.buttonStyle(.borderedProminent)
            }
        }.multilineTextAlignment(.center).padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
