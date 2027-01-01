import SwiftUI

extension Studio {
  func openMotion(_ index: Int = 0, text: String = "", recipe: MotionRecipe? = nil) {
    animation = recipe ?? MotionRecipe(style: index)
    animationLabel = text
    page = 7
  }
  func makeMotion(_ motion: MotionRecipe, label: String, size: Int, replace: Bool) {
    guard motion.valid else {
      error = "Check the duration and data points."
      return
    }
    let folder = generated
    let ratio = p.ratio
    let fps = p.fps
    let begin = start
    startJob("Drawing " + motion.name) { runner in
      let asset = try await Task.detached {
        try runner.animate(motion, ratio: ratio, edge: size, fps: fps, folder: folder) { fraction in
          Task { @MainActor in
            if self.busy { self.status = "Rendering \(motion.name) · \(Int(100*fraction))%" }
          }
        }
      }.value
      try Task.checkCancellation()
      var q = self.p
      q.media.append(asset)
      if motion.overlay {
        guard !q.clips.isEmpty else { throw Failure("Add a base shot for this graphic.") }
        let span = min(asset.length, max(0.05, q.duration - begin))
        q.layers.append(
          Layer(asset: asset, start: begin, duration: span, size: 1, fade: motion.style != 6))
        if !label.isEmpty {
          let y = motion.chart ? 0.25 : motion.style == 7 ? 0.73 : motion.style == 6 ? 0.9 : 0.5
          q.layers.append(
            Layer(
              text: label, start: begin, duration: span, x: motion.style == 7 ? 0.36 : 0.5, y: y,
              endX: motion.style == 7 ? 0.36 : 0.5, endY: y, size: 0.22))
        }
        self.inspector = 3
      } else {
        let clip = Clip(asset: asset, seconds: asset.length, caption: label)
        if replace && self.current != nil {
          q.clips[self.selection] = clip
        } else {
          q.clips.append(clip)
        }
        self.inspector = 1
      }
      self.p = try q.checked()
      if !motion.overlay && !replace { self.choose(q.clips.count - 1) }
      self.hideInspector = false
      self.page = 0
      self.status = motion.name + " · Editable recipe saved with the media"
    }
  }
}

struct MotionStudio: View {
  @EnvironmentObject var s: Studio
  @State private var play = true
  @State private var time = 0.0
  @State private var seed = Date()
  @State private var size = 720
  @State private var samples = ""
  @State private var replace = false
  var recipe: MotionRecipe { s.animation }
  var data: [Double]? {
    let values = samples.components(separatedBy: CharacterSet(charactersIn: ", ;|\n")).filter {
      !$0.isEmpty
    }
    let parsed = values.compactMap { Double($0) }
    guard values.count == parsed.count, !parsed.isEmpty, parsed.count <= 1024,
      parsed.allSatisfy({ (0...1e9).contains($0) })
    else { return nil }
    return parsed
  }
  var body: some View {
    HStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 11) {
          Text("Motion studio").font(.title2.bold())
          Button {
            s.openDrawing()
          } label: {
            Label("Drawing", systemImage: "pencil.and.outline")
          }.buttonStyle(ActionStyle())
          ForEach(MotionRecipe.names.indices, id: \.self) { i in
            if i == 0 || i == 4 {
              Text(i == 0 ? "Scenes" : "Transparent layers").kicker().padding(.top, 9)
            }
            Button {
              s.animation.style = i
              seed = Date()
            } label: {
              HStack(spacing: 11) {
                if let image = MotionRecipe(style: i, palette: recipe.palette).image(132, 74, 0.45)
                {
                  Image(decorative: image, scale: 2).resizable().frame(width: 66, height: 37)
                    .background(Color.ink).clipShape(RoundedRectangle(cornerRadius: 5))
                }
                Text(MotionRecipe.names[i]).font(.headline)
                Spacer()
              }.padding(.vertical, 3)
            }.buttonStyle(ActionStyle(active: i == recipe.style))
          }
        }.padding(19)
      }.frame(width: 259).background(Color.panel)
      Divider()
      VStack(alignment: .leading, spacing: 17) {
        HStack {
          Text(recipe.name).font(.title.bold())
          Spacer()
          Text("LIVE  ·  RUST").kicker()
        }
        GeometryReader { geo in
          let (w, h) = dimensions(s.p.ratio, 360)
          SwiftUI.TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !play)) { tick in
            let phase =
              play
              ? tick.date.timeIntervalSince(seed).truncatingRemainder(dividingBy: recipe.seconds)
                / recipe.seconds : time
            ZStack {
              if recipe.overlay, let clip = s.current { Art(clip.asset) }
              if let image = recipe.image(w, h, max(0, phase)) {
                Image(decorative: image, scale: 1).resizable()
              }
            }.aspectRatio(CGFloat(w) / CGFloat(h), contentMode: .fit).clipShape(
              RoundedRectangle(cornerRadius: 12)
            )
            .frame(width: geo.size.width, height: geo.size.height)
          }
        }
        HStack {
          Button {
            if play {
              time =
                Date().timeIntervalSince(seed).truncatingRemainder(dividingBy: recipe.seconds)
                / recipe.seconds
            } else {
              seed = Date().addingTimeInterval(-time * recipe.seconds)
            }
            play.toggle()
          } label: {
            Image(systemName: play ? "pause.fill" : "play.fill")
          }
          Slider(
            value: Binding(
              get: { time },
              set: {
                play = false
                time = $0
              }), in: 0...1
          ).disabled(play)
          Text("\(number(recipe.seconds)) s · \(s.p.fps) fps").monospacedDigit()
        }
        Text(
          recipe.overlay
            ? "Previewed over the selected source. Titles are editable layers in the final cut."
            : "Silent, loopable scene. The optional caption uses your project’s text style."
        ).foregroundStyle(Color.muted)
      }.padding(25)
      Divider()
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          Text("Composition").font(.title3.bold())
          Picker("Frame", selection: $s.p.ratio) { ForEach(ratios, id: \.self) { Text($0) } }
          Picker("Short edge", selection: $size) {
            ForEach([360, 720, 1080, 2160], id: \.self) { Text("\($0) px") }
          }
          HStack {
            Text("Length")
            TextField(
              "Seconds",
              value: Binding(
                get: { recipe.seconds }, set: { s.animation.seconds = min(600, max(0.25, $0)) }),
              format: .number)
            Text("sec")
          }
          Text("Color theme").kicker()
          ForEach(MotionRecipe.stops.indices, id: \.self) { i in
            Button {
              s.animation.palette = i
            } label: {
              HStack {
                HStack(spacing: 0) {
                  ForEach(MotionRecipe.stops[i], id: \.self) { hex in
                    Color(hex: hex).frame(width: 19, height: 21)
                  }
                }.clipShape(RoundedRectangle(cornerRadius: 4))
                Text(MotionRecipe.palettes[i]).lineLimit(1)
                Spacer()
              }
            }.buttonStyle(ActionStyle(active: i == recipe.palette))
          }
          if recipe.chart {
            Text("Data points").kicker()
            TextField("12, 36, 25, 54", text: $samples, axis: .vertical).lineLimit(2...5)
              .onChange(of: samples) { _, _ in if let data { s.animation.values = data } }
            if data == nil {
              Text("Separate non-negative numbers with commas.").foregroundStyle(.orange)
            }
            if !s.p.metrics.isEmpty {
              Button("Use logged views") {
                samples = s.p.metrics.map { String($0.views) }.joined(separator: ", ")
              }
            }
          }
          TextField("Optional title", text: $s.animationLabel, axis: .vertical).lineLimit(1...4)
          if recipe.overlay && s.current == nil {
            Text("Add a shot before creating an overlay.").foregroundStyle(.orange)
          }
          if !recipe.overlay && s.current != nil { Toggle("Replace selected shot", isOn: $replace) }
          Button {
            s.makeMotion(recipe, label: s.animationLabel, size: size, replace: replace)
          } label: {
            Label(recipe.overlay ? "Add to layers" : "Render scene", systemImage: "plus")
          }.buttonStyle(ActionStyle(primary: true)).disabled(
            recipe.overlay && s.current == nil || recipe.chart && data == nil)
        }.padding(21)
      }.frame(width: 280).background(Color.panel)
    }.onAppear { samples = recipe.values.map { String($0) }.joined(separator: ", ") }
  }
}
