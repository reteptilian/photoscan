import SwiftUI

struct GrayChartView: View {
    let chart: ChartReference
    @ObservedObject var model: DeskModel
    @State private var target: DKCGrayTarget = .gray18
    @State private var selection: CGRect?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("DKC-Pro Gray Balance").font(.headline)
                Spacer()
                Picker("Gray target", selection: $target) {
                    ForEach(DKCGrayTarget.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .frame(width: 230)
            }
            .padding()
            Text("Choose the gray target above, then drag a rectangle entirely inside that neutral gray patch. Avoid labels, edges, glare, and shadows.")
                .font(.callout).frame(maxWidth: .infinity, alignment: .leading).padding([.horizontal, .bottom])
            Divider()
            GeometryReader { geometry in
                let image = chart.preview
                let scale = min(geometry.size.width / CGFloat(image.width), geometry.size.height / CGFloat(image.height))
                let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
                Image(decorative: image, scale: 1)
                    .resizable().frame(width: size.width, height: size.height)
                    .overlay(alignment: .topLeading) {
                        if let selection {
                            Rectangle().stroke(.yellow, lineWidth: 2)
                                .background(.yellow.opacity(0.15))
                                .frame(width: selection.width * size.width, height: selection.height * size.height)
                                .offset(x: selection.minX * size.width, y: selection.minY * size.height)
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 1).onChanged { value in
                        guard !model.busy else { return }
                        let x0 = min(1, max(0, value.startLocation.x / size.width))
                        let y0 = min(1, max(0, value.startLocation.y / size.height))
                        let x1 = min(1, max(0, value.location.x / size.width))
                        let y1 = min(1, max(0, value.location.y / size.height))
                        selection = CGRect(x: min(x0, x1), y: min(y0, y1), width: abs(x1 - x0), height: abs(y1 - y0))
                    })
                    .help("Select the interior of a neutral gray patch")
                    .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
            }
            .padding(16)
            .background(Color(nsColor: .textBackgroundColor))
            Divider()
            Text(selection == nil ? "Drag on the image to select a gray patch before saving." : "Selection ready. Drag again to replace it, or save the gray sample.")
                .font(.callout).foregroundStyle(.secondary).padding(.top, 8)
            if let error = model.error { Text(error).foregroundStyle(.red).padding() }
            HStack {
                Button("Cancel") { model.chartReference = nil }.disabled(model.busy)
                Spacer()
                if model.busy { ProgressView().controlSize(.small) }
                Button("Use Gray Sample", systemImage: "checkmark") {
                    if let selection { model.calibrateGray(target: target, selection: selection) }
                }
                .disabled(selection == nil || selection?.isEmpty == true || model.busy || !model.connected)
                .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(width: 760, height: 620)
        .interactiveDismissDisabled(model.busy)
    }
}
