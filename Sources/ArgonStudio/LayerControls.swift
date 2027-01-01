import SwiftUI

struct TransformDials: View {
  @Binding var style: LayerTransform
  func dial(
    _ label: String, _ binding: Binding<Double>, _ range: ClosedRange<Double>, _ value: String
  ) -> some View {
    HStack(spacing: 7) {
      Text(label).font(.callout).frame(width: 48, alignment: .leading)
      Slider(value: binding, in: range, step: label == "Turn" ? 1 : 0.01)
        .accessibilityLabel(label)
      Text(value).font(.caption.monospacedDigit()).frame(width: 43, alignment: .trailing)
    }
  }
  var body: some View {
    VStack(spacing: 6) {
      dial("Scale", $style.zoom, 0.05...2, "\(Int((style.zoom*100).rounded()))%")
      dial("Turn", $style.angle, -720...720, "\(Int(style.angle.rounded()))°")
      dial("Alpha", $style.alpha, 0...1, "\(Int((style.alpha*100).rounded()))%")
      HStack {
        Button("−90°") { style.angle = max(-720, style.angle - 90) }
        Button("+90°") { style.angle = min(720, style.angle + 90) }
        Spacer()
        Button("Reset") { style = LayerTransform() }
      }.controlSize(.small)
    }.padding(.vertical, 3)
  }
}

struct KeyPathMap: View {
  @Binding var layer: Layer
  private let coordinate = "layerPositions"
  @State private var active: Int?
  var body: some View {
    GeometryReader { geometry in
      let plot = CGRect(origin: .zero, size: geometry.size).insetBy(dx: 10, dy: 10)
      let keys = layer.allKeys
      let xy = keys.map {
        CGPoint(x: plot.origin.x + plot.width * $0.x, y: plot.origin.y + plot.height * $0.y)
      }
      ZStack {
        RoundedRectangle(cornerRadius: 9).fill(Color.ink)
        Path { p in
          for i in 1...2 {
            let t = Double(i) / 3
            p.move(to: CGPoint(x: plot.minX + plot.width * t, y: plot.minY))
            p.addLine(to: CGPoint(x: plot.minX + plot.width * t, y: plot.maxY))
            p.move(to: CGPoint(x: plot.minX, y: plot.minY + plot.height * t))
            p.addLine(to: CGPoint(x: plot.maxX, y: plot.minY + plot.height * t))
          }
        }.stroke(.white.opacity(0.15), lineWidth: 1)
        Path { p in p.addLines(xy) }.stroke(
          Color.minty.opacity(0.74), style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
        ForEach(xy.indices, id: \.self) { i in
          let start = i == 0
          let end = i == xy.count - 1
          Text(start ? "A" : end ? "B" : String(i))
            .font(.caption2.bold()).foregroundStyle(Color.ink)
            .frame(width: 19, height: 19)
            .background(
              active == i ? Color.orange : start || end ? Color.minty : Color.white, in: Circle()
            )
            .position(xy[i])
            .gesture(
              DragGesture(minimumDistance: 0, coordinateSpace: .named(coordinate)).onChanged {
                event in
                active = i
                let x = min(1, max(0, (event.location.x - plot.minX) / max(1, plot.width)))
                let y = min(1, max(0, (event.location.y - plot.minY) / max(1, plot.height)))
                if start {
                  layer.x = x
                  layer.y = y
                } else if end {
                  layer.endX = x
                  layer.endY = y
                } else if let index = layer.points.firstIndex(where: { $0.id == keys[i].id }) {
                  var key = layer.points[index]
                  key.x = x
                  key.y = y
                  layer.points[index] = key
                }
              }.onEnded { _ in active = nil })
        }
      }.coordinateSpace(name: coordinate)
    }.frame(height: 125)
  }
}

struct MotionKeys: View {
  @Binding var layer: Layer
  var body: some View {
    DisclosureGroup("Keyframes · \(layer.points.count + 2)") {
      VStack(alignment: .leading, spacing: 10) {
        Picker("Curve", selection: $layer.timing) {
          ForEach(TimingCurve.allCases) { Text($0.id).tag($0) }
        }
        Menu("Apply motion preset") {
          Button("Callout pop") { preset("pop") }
          Button("Swing into place") { preset("tilt") }
          Button("Slide up") { preset("slide") }
          Button("Clear keyframes") { preset("none") }
        }
        KeyPathMap(layer: $layer)
        Text("Drag the points. Scale and alpha multiply the layer settings.").font(.caption)
          .foregroundStyle(Color.muted)
        DisclosureGroup("A · Start") { TransformDials(style: $layer.opening) }
        ForEach($layer.points) { $key in
          VStack(spacing: 6) {
            HStack {
              Text("+\(number(key.fraction*layer.duration)) s").monospacedDigit()
              Spacer()
              Button {
                let id = key.id
                layer.points.removeAll { $0.id == id }
              } label: {
                Image(systemName: "minus.circle")
              }.accessibilityLabel("Remove keyframe")
            }
            Slider(value: $key.fraction, in: 0.001...0.999) { Text("Time") }
            Slider(value: $key.x, in: 0...1) { Text("X") }
            Slider(value: $key.y, in: 0...1) { Text("Y") }
            TransformDials(style: $key.style)
          }.padding(6).background(Color.ink, in: RoundedRectangle(cornerRadius: 8))
        }
        DisclosureGroup("B · End") { TransformDials(style: $layer.closing) }
        Button("Insert key in longest gap") {
          let times = [0] + layer.points.map(\.fraction).sorted() + [1]
          let gap = zip(times, times.dropFirst()).max { $0.1 - $0.0 < $1.1 - $1.0 }
          guard let gap, gap.1 - gap.0 >= 0.002 else { return }
          let t = (gap.1 + gap.0) * 0.5
          let sample = layer.key(at: t)
          layer.points = (layer.points + [sample]).sorted { $0.fraction < $1.fraction }
        }.disabled(layer.points.count >= 128)
      }.padding(.top, 6)
    }
  }
  func preset(_ kind: String) {
    var next = layer
    next.points = []
    next.endX = next.x
    next.endY = next.y
    next.opening = LayerTransform()
    next.closing = LayerTransform()
    next.fade = false
    next.timing = .smooth
    let settle = min(0.55, max(0.01, 0.42 / max(0.01, next.duration)))
    let rest = LayerKey(fraction: settle, x: next.x, y: next.y)
    switch kind {
    case "pop":
      next.opening = LayerTransform(zoom: 0.6, alpha: 0)
      next.points = [
        LayerKey(
          fraction: 0.58 * settle, x: next.x, y: next.y, transform: LayerTransform(zoom: 1.1)),
        rest,
      ]
    case "tilt":
      next.opening = LayerTransform(zoom: 0.88, angle: -21, alpha: 0)
      next.points = [
        LayerKey(
          fraction: 0.67 * settle, x: next.x, y: next.y, transform: LayerTransform(angle: 3)), rest,
      ]
    case "slide":
      next.y = min(1, next.y + 0.17)
      next.opening = LayerTransform(alpha: 0)
      next.timing = .easeOut
      next.points = [rest]
    default: break
    }
    layer = next
  }
}
