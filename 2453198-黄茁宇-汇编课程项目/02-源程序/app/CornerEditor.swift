import SwiftUI

struct CornerEditor: View {
    let page: ScanPage
    let apply: ([CGPoint]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var points: [CGPoint] = []
    @State private var message = ""
    @State private var detecting = false
    @State private var active: Int?

    private let names = ["左上角", "右上角", "右下角", "左下角"]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("校正四角").font(.title3.bold())
                Spacer()
                Button { Task { await detect() } } label: {
                    Label("自动定位", systemImage: "viewfinder")
                }
                Button("恢复整图") {
                    points = page.fullPage
                    message = "将使用完整原图。也可以重新拖动四角。"
                }
            }
            .disabled(detecting)
            .padding(18)
            Divider()
            GeometryReader { proxy in
                let scale = min((proxy.size.width - 56) / CGFloat(page.original.width),
                                (proxy.size.height - 56) / CGFloat(page.original.height))
                let size = CGSize(width: CGFloat(page.original.width) * scale,
                                  height: CGFloat(page.original.height) * scale)
                let display = points.map { CGPoint(x: $0.x / page.extent.width * size.width,
                                                   y: $0.y / page.extent.height * size.height) }
                ZStack(alignment: .topLeading) {
                    Image(decorative: page.original, scale: 1).resizable().frame(width: size.width, height: size.height)
                    if display.count == 4 {
                        let polygon = Path { path in
                            path.addLines(display)
                            path.closeSubpath()
                        }
                        Path { path in
                            path.addRect(CGRect(origin: .zero, size: size))
                            path.addPath(polygon)
                        }.fill(.black.opacity(0.52), style: FillStyle(eoFill: true))
                        let color = page.valid(points) ? Color.mint : Color.red
                        polygon.stroke(.black.opacity(0.6), lineWidth: 4)
                        polygon.stroke(color, lineWidth: 2)
                        ForEach(0..<4, id: \.self) { i in
                            Circle().fill(color).strokeBorder(.white, lineWidth: 2)
                                .shadow(radius: 3)
                                .frame(width: 17, height: 17)
                                .frame(width: 36, height: 36)
                                .contentShape(Rectangle())
                                .position(display[i])
                                .accessibilityLabel(names[i])
                                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("page"))
                                    .onChanged { drag in
                                        active = i
                                        let x = min(1, max(0, drag.location.x / size.width))
                                        let y = min(1, max(0, drag.location.y / size.height))
                                        points[i] = CGPoint(x: x * page.extent.width, y: y * page.extent.height)
                                        message = "拖动圆点对齐纸张四角。"
                                    }
                                    .onEnded { _ in active = nil })
                        }
                        if let active {
                            let p = display[active]
                            // Keep the close-up on the opposite side of the canvas.
                            ZStack {
                                Color(white: 0.16)
                                Image(decorative: page.original, scale: 1).resizable()
                                    .frame(width: size.width * 3, height: size.height * 3)
                                    .offset(x: (size.width / 2 - p.x) * 3, y: (size.height / 2 - p.y) * 3)
                                Image(systemName: "plus").foregroundStyle(.mint).shadow(radius: 1)
                            }
                            .frame(width: 108, height: 108).clipShape(Circle())
                            .overlay(Circle().stroke(.white, lineWidth: 2))
                            .shadow(radius: 4)
                            .position(x: p.x < size.width / 2 ? size.width - 55 : 55, y: 55)
                            .allowsHitTesting(false)
                        }
                    }
                }
                .frame(width: size.width, height: size.height)
                .coordinateSpace(name: "page")
                .allowsHitTesting(!detecting)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
            .background(Color(white: 0.13))
            Divider()
            HStack {
                if detecting {
                    ProgressView().controlSize(.small)
                    Text("正在定位纸张…")
                } else if !page.valid(points) {
                    Text("请检查四角顺序，避免交叉、重合或内凹。").foregroundStyle(.red)
                } else {
                    Text(message).foregroundStyle(.secondary)
                }
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("应用校正") { apply(points) }
                    .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(jade)
                    .disabled(detecting || !page.valid(points))
            }.padding(18)
        }
        .frame(minWidth: 640, idealWidth: 820, minHeight: 440, idealHeight: 606)
        .task {
            if let previous = page.corners {
                points = previous
                message = "已载入上次的四角，可在原图上重新调整。"
            } else {
                await detect()
            }
        }
    }

    private func detect() async {
        guard !detecting else { return }
        detecting = true
        let input = page
        let found = await Task.detached(priority: .userInitiated) { input.detect() }.value
        detecting = false
        if let found {
            points = found
            message = "已找到纸张，请检查四角并拖动圆点微调。"
        } else {
            if points.isEmpty { points = page.fullPage }
            message = "未找到完整纸边，请手动拖动四角或取消。"
        }
    }
}
