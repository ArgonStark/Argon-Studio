import SwiftUI

struct LookControls: View {
  @EnvironmentObject var s: Studio
  func setting<T>(_ key: WritableKeyPath<Adjustment, T>) -> Binding<T> {
    Binding(
      get: { (s.current?.tone ?? Adjustment())[keyPath: key] },
      set: { val in s.edit { $0.tone[keyPath: key] = val } })
  }
  func dial(
    _ text: String, _ range: ClosedRange<Double>, _ key: WritableKeyPath<Adjustment, Double>
  ) -> some View {
    let value = setting(key)
    return VStack(spacing: 3) {
      HStack {
        Text(text)
        Spacer()
        Text(value.wrappedValue, format: .number.precision(.fractionLength(2))).monospacedDigit()
          .foregroundStyle(Color.muted)
      }
      Slider(value: value, in: range, step: 0.01)
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      DisclosureGroup("Mix and adjust") {
        VStack(alignment: .leading, spacing: 10) {
          Picker(
            "Look B",
            selection: Binding(
              get: { s.current?.tone.secondary ?? "Original" },
              set: { v in
                s.edit {
                  $0.tone.secondary = v
                  if $0.tone.blend == 0 { $0.tone.blend = 0.5 }
                }
              })
          ) {
            ForEach(grades, id: \.self) { Text($0) }
          }
          dial("Blend toward B", 0...1, \.blend)
          dial("Brightness", -0.5...0.5, \.brightness)
          dial("Contrast", 0...2, \.contrast)
          dial("Saturation", 0...3, \.saturation)
          Picker("Effect", selection: setting(\.effect)) {
            ForEach(effects, id: \.self) { Text($0) }
          }
        }.padding(.top, 8)
      }
      DisclosureGroup("Crop and transform") {
        VStack(alignment: .leading, spacing: 10) {
          dial("Scale", 1...4, \.zoom)
          dial("Center X", 0...1, \.focusX)
          dial("Center Y", 0...1, \.focusY)
          Picker("Rotation", selection: setting(\.quarterTurns)) {
            ForEach(0..<4, id: \.self) { Text("\($0*90)°").tag($0) }
          }
          Toggle("Flip horizontally", isOn: setting(\.mirrored))
          Button("Find visual center") { s.autoFrame(all: false) }.disabled(s.busy)
          Button("Reframe timeline") { s.autoFrame(all: true) }.disabled(s.busy)
          Text(
            "Uses the distribution of edges to position the crop. Check subjects near the frame boundary."
          ).font(.caption).foregroundStyle(Color.muted)
        }.padding(.top, 8)
      }
      if s.current?.adjustment != nil {
        Button("Reset adjustments") { s.edit { $0.adjustment = nil } }
      }
    }
  }
}

struct TextControls: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Picker(
        "Style",
        selection: Binding(
          get: { s.p.captionDesign ?? "" },
          set: { id in
            if let card = s.library.first(where: { $0.id == id }) {
              s.applyCard(card)
            } else {
              var q = s.p
              q.captionDesign = nil
              q.font = "System"
              q.position = 0.81
              q.subtitleSize = 1
              q.backdrop = false
              s.p = q
            }
          })
      ) {
        Text("Default").tag("")
        ForEach(s.library.filter { ["Caption styles", "Typography"].contains($0.category) }) { r in
          Text(r.title == "فارسی خوانا" ? "Persian legibility" : r.title).tag(r.id)
        }
      }
      if s.p.highlightsWords {
        Text("Preserves supplied word timings. Words within longer cues use estimated timing.")
          .font(.caption).foregroundStyle(Color.muted)
      }
    }
  }
}

struct MotionKeys: View {
  @Binding var layer: Layer
  var body: some View {
    DisclosureGroup("Position keys · \(layer.points.count)") {
      VStack(alignment: .leading, spacing: 9) {
        Toggle(
          "Ease between keys",
          isOn: Binding(get: { layer.smooth ?? false }, set: { layer.smooth = $0 }))
        ForEach($layer.points) { $key in
          VStack(spacing: 5) {
            HStack {
              Text("+\(number(key.fraction*layer.duration)) s").monospacedDigit()
              Spacer()
              Button {
                let id = key.id
                layer.points.removeAll { $0.id == id }
              } label: {
                Image(systemName: "minus.circle")
              }
            }
            Slider(value: $key.fraction, in: 0.001...0.999) { Text("Time") }
            Slider(value: $key.x, in: 0...1) { Text("X") }
            Slider(value: $key.y, in: 0...1) { Text("Y") }
          }.padding(6).background(Color.ink, in: RoundedRectangle(cornerRadius: 8))
        }
        Button("Add mid-point") {
          let times = [0] + layer.points.map(\.fraction).sorted() + [1]
          let gap = zip(times, times.dropFirst()).max { $0.1 - $0.0 < $1.1 - $1.0 }
          guard let gap, gap.1 - gap.0 >= 0.002 else { return }
          let t = (gap.1 + gap.0) * 0.5
          layer.points.append(
            LayerKey(
              fraction: t, x: layer.x * (1 - t) + layer.endX * t,
              y: layer.y * (1 - t) + layer.endY * t))
        }
      }.padding(.top, 6)
    }
  }
}
