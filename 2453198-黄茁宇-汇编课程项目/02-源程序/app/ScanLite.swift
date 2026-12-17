import SwiftUI
import UniformTypeIdentifiers

let jade = Color(red: 0.015, green: 0.48, blue: 0.41)

@main
struct ScanLite: App {
    @NSApplicationDelegateAdaptor(Workspace.self) private var model

    var body: some Scene {
        Window("ScanLite", id: "scanner") {
            ScannerView(model: model)
        }
        .defaultSize(width: 1080, height: 736)
        .commands { ScanCommands(model: model) }
    }
}

private struct ScanCommands: Commands {
    @ObservedObject var model: Workspace

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("导入图片…") { model.choose() }
                .keyboardShortcut("o")
                .disabled(model.busy)
            Button("导出当前页 PNG…") { model.save() }
                .keyboardShortcut("s")
                .disabled(model.busy || model.page == nil)
            Button("合并导出 PDF…") { model.savePDF() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(model.busy || model.items.isEmpty)
            Button("逐页导出 PNG…") { model.saveImages() }
                .disabled(model.busy || model.items.isEmpty)
        }
    }
}

struct ScannerView: View {
    @ObservedObject var model: Workspace
    @State private var targeted = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                backdrop
                if !model.items.isEmpty {
                    HStack(spacing: 0) {
                        if model.showPages {
                            PageList(model: model)
                            Divider()
                        }
                        if let page = model.page {
                            Preview(page: page, mode: model.mode, compare: model.compare)
                                .id(model.index)
                            Divider()
                            Adjustments(model: model)
                        } else if let i = model.index, model.items[i].failure != nil {
                            FailedPage(model: model, index: i, item: model.items[i])
                        } else { Spacer() }
                    }
                } else {
                    welcome
                }
                if let message = model.progress {
                    Rectangle().fill(.ultraThinMaterial)
                    VStack(spacing: 14) {
                        ProgressView()
                        Text(message).font(.headline)
                        if model.exporting {
                            Button("取消导出", action: model.cancelExport).keyboardShortcut(.cancelAction)
                        }
                    }
                }
                if targeted {
                    RoundedRectangle(cornerRadius: 18)
                        .fill(jade.opacity(0.09))
                        .strokeBorder(jade, style: StrokeStyle(lineWidth: 2, dash: [9, 6]))
                        .padding(14)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .dropDestination(for: URL.self) { urls, _ in
                guard !model.busy else { return false }
                model.open(urls)
                return !urls.isEmpty && urls.allSatisfy(\.isFileURL)
            } isTargeted: { targeted = $0 }
            Divider()
            statusBar
        }
        .frame(minWidth: 900, minHeight: 550)
        .onChange(of: model.busy, initial: true) { _, busy in if !busy { model.drainIncoming() } }
        .tint(jade)
        .toolbar {
            if !model.items.isEmpty {
                ToolbarItem(placement: .navigation) {
                    Button { model.showPages.toggle() } label: {
                        Label("页面列表", systemImage: "sidebar.left")
                    }.help("显示或隐藏页面列表")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { model.choose() } label: {
                    Label("导入图片", systemImage: "folder")
                }.help("导入图片 (⌘O)").disabled(model.busy)
            }
            if model.page != nil {
                ToolbarItem(placement: .principal) {
                    Picker("扫描效果", selection: $model.mode) {
                        ForEach(ScanMode.allCases, id: \.self) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .labelsHidden().pickerStyle(.segmented).fixedSize()
                    .disabled(model.progress != nil)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { model.editing = true } label: {
                        Label("校正四角", systemImage: "crop").labelStyle(.titleAndIcon)
                    }
                    .help("自动定位纸张并调整四角")
                    .disabled(model.busy || (model.page?.original.width ?? 0) < 2 ||
                              (model.page?.original.height ?? 0) < 2)
                }
            }
            if !model.items.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("合并导出 PDF（\(model.items.count) 页）…", action: model.savePDF)
                        Button("逐页导出 PNG…", action: model.saveImages)
                        Divider()
                        Button("导出当前页 PNG…", action: model.save).disabled(model.page == nil)
                    } label: {
                        Label("导出", systemImage: "square.and.arrow.up").labelStyle(.titleAndIcon)
                    }.disabled(model.busy)
                }
            }
        }
        .sheet(isPresented: $model.editing) {
            if let page = model.page { CornerEditor(page: page, apply: model.apply) }
        }
        .sheet(isPresented: $model.analyzing) {
            if let page = model.page { PerformanceView(page: page, encodeMS: model.encodeMS) }
        }
        .alert("未能完成操作", isPresented: Binding(
            get: { model.error != nil }, set: { if !$0 { model.error = nil } }
        )) {
            Button("好", role: .cancel) { model.error = nil }
        } message: { Text(model.error ?? "") }
    }

    private var backdrop: some View {
        ZStack {
            (scheme == .dark ? Color(white: 0.105) : Color(red: 0.945, green: 0.956, blue: 0.957))
            Canvas { context, size in
                var dots = Path()
                for x in stride(from: 10.0, to: size.width, by: 20) {
                    for y in stride(from: 10.0, to: size.height, by: 20) {
                        dots.addEllipse(in: CGRect(x: x, y: y, width: 1.5, height: 1.5))
                    }
                }
                context.fill(dots, with: .color(.secondary.opacity(0.22)))
            }
        }
    }

    private var welcome: some View {
        VStack(spacing: 0) {
            PaperMark().frame(width: 142, height: 136).padding(.bottom, 24)
            Text("拖入一张或多张文档照片").font(.system(size: 26, weight: .semibold))
            Text("支持 JPEG、PNG 和 PGM，可合并为 PDF 或逐页导出")
                .font(.body).foregroundStyle(.secondary).padding(.top, 9)
            Button { model.choose() } label: {
                Label("选择图片", systemImage: "plus").frame(minWidth: 132).padding(.vertical, 3)
            }
            .controlSize(.large).buttonStyle(.borderedProminent).tint(jade)
            .padding(.top, 28)
            if let demo = Bundle.main.url(forResource: "workbook", withExtension: "jpg") {
                Button("试用示例文档") { model.open([demo]) }
                    .buttonStyle(.link).padding(.top, 16)
            }
        }
        .padding(.bottom, 12)
    }

    private var statusBar: some View {
        HStack(spacing: 12) {
            if let page = model.page {
                Label(page.source.lastPathComponent, systemImage: "doc")
                    .lineLimit(1).truncationMode(.middle)
                if page.corners != nil { Label("已校正", systemImage: "crop").fixedSize() }
                Text("\(page.enhanced.width) × \(page.enhanced.height) px")
                    .monospacedDigit().fixedSize()
            } else if model.items.isEmpty {
                Label("本地处理，图片不会上传", systemImage: "lock")
            }
            Spacer()
            if let file = model.saved {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([file])
                } label: {
                    Label("已导出，在访达中显示", systemImage: "checkmark.circle.fill")
                }.buttonStyle(.link)
            }
            Label("NEON 加速", systemImage: "cpu").fixedSize()
        }
        .font(.callout).foregroundStyle(.secondary)
        .padding(.horizontal, 18).frame(height: 36)
    }
}

private struct PaperMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9)
                .fill(Color(red: 0.56, green: 0.82, blue: 0.76))
                .frame(width: 83, height: 108)
                .rotationEffect(.degrees(-12)).offset(x: -7, y: 1)
            VStack(alignment: .leading, spacing: 7) {
                Capsule().fill(jade).frame(width: 29, height: 6)
                ForEach([54, 48, 55, 52, 38], id: \.self) { width in
                    Capsule().fill(Color.gray.opacity(0.34)).frame(width: CGFloat(width), height: 4)
                }
            }
            .frame(width: 84, height: 108)
            .background(.white, in: RoundedRectangle(cornerRadius: 9))
            .shadow(color: .black.opacity(0.13), radius: 7, y: 5)
            .rotationEffect(.degrees(5)).offset(x: 6)
            RoundedRectangle(cornerRadius: 2)
                .fill(LinearGradient(colors: [jade.opacity(0), jade.opacity(0.27)], startPoint: .top, endPoint: .bottom))
                .frame(width: 110, height: 24).offset(y: 1)
            Capsule().fill(jade).frame(width: 132, height: 3).offset(y: 13)
        }.accessibilityHidden(true)
    }
}

private struct Preview: View {
    let page: ScanPage
    let mode: ScanMode
    let compare: Bool
    @State private var magnification = 1.0

    var body: some View {
        GeometryReader { proxy in
            let image = page.image(mode)
            let fit = min((proxy.size.width - 56) / CGFloat(image.width),
                          (proxy.size.height - 96) / CGFloat(image.height))
            let scale = fit * magnification
            ScrollView([.horizontal, .vertical]) {
                ComparisonImage(page: page, mode: mode, compare: compare, scale: scale)
                    .frame(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
                    .shadow(color: .black.opacity(0.18), radius: 9, y: 4)
                    .padding(24)
                    .frame(minWidth: proxy.size.width, minHeight: proxy.size.height - 48)
                    .padding(.bottom, 48)
            }
            .overlay(alignment: .bottom) {
                HStack(spacing: 12) {
                    Button { magnification = max(1, magnification / 1.5) } label: {
                        Image(systemName: "minus.magnifyingglass")
                    }.disabled(magnification <= 1).help("缩小")
                    Button("适应窗口") { magnification = 1 }
                    Button { magnification *= 1.5 } label: {
                        Image(systemName: "plus.magnifyingglass")
                    }.disabled(magnification >= 10).help("放大")
                }
                .buttonStyle(.borderless).foregroundStyle(.primary)
                .padding(.horizontal, 15).padding(.vertical, 9)
                .background(.regularMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.1), radius: 5, y: 1)
                .padding(.bottom, 12)
            }
        }
    }
}
