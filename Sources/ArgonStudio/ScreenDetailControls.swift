import SwiftUI
import UniformTypeIdentifiers

extension Studio {
  func applyDetailToSequence(_ style: ScreenDetail) {
    var q = p
    for i in q.clips.indices {
      var next = style
      let current = q.clips[i]
      if i != selection {
        next.heading =
          current.detail?.heading
          ?? (q.storyboard?.shots.indices.contains(i) == true ? q.storyboard!.shots[i].title : "")
        if next.heading.isEmpty { next.heading = "Step \(i+1)" }
        if let own = current.detail {
          next.x = own.x
          next.y = own.y
        }
      }
      q.clips[i].detail = next
    }
    q.position = q.ratio == "9:16" ? 0.721 : 0.885
    if q.ratio == "9:16" {
      q.textCenter = 0.435
      q.textWidth = 0.745
      q.subtitleSize = 0.84
    }
    p = q
    status = "Screen detail applied · Select each shot to set the point of interest"
  }
  func replaceShotMedia(_ item: Asset) {
    guard let c = current, item.kind != "audio" else { return }
    var q = p
    if !q.media.contains(where: { $0.id == item.id }) { q.media.append(item) }
    q.clips[selection].asset = item
    q.clips[selection].start = 0
    let duration = min(c.seconds, q.clips[selection].maxDuration)
    q.clips[selection].seconds = duration
    q.realignSound()
    do {
      p = try q.checked()
      status =
        duration < c.seconds
        ? "Shorter source · Check timing and sound" : "Replaced picture · Check the guide point"
    } catch { self.error = error.localizedDescription }
  }
  func chooseReplacement() {
    let picker = NSOpenPanel()
    picker.allowedContentTypes = [.image, .movie]
    guard picker.runModal() == .OK, let url = picker.url else { return }
    startJob("Reading replacement") { r in
      let source = try await Task.detached { try r.probe(url) }.value
      try Task.checkCancellation()
      guard source.kind != "audio" else { throw Failure("Select a movie or image.") }
      self.replaceShotMedia(source)
    }
  }
}

struct ScreenDetailControls: View {
  @EnvironmentObject var s: Studio
  var style: ScreenDetail {
    var base = ScreenDetail(
      heading: "Step \(s.selection+1)", brand: String((s.p.brandName ?? s.p.name).prefix(90)))
    if let shots = s.p.storyboard?.shots, shots.indices.contains(s.selection) {
      base.heading = String(shots[s.selection].title.prefix(160))
    }
    if let tone = s.p.palette.split(whereSeparator: { $0.isWhitespace || $0 == "#" || $0 == "," })
      .first(where: { DrawingRecipe.colorValid(String($0)) })
    {
      base.accent = String(tone)
    }
    return s.current?.detail ?? base
  }
  func input<V>(_ k: WritableKeyPath<ScreenDetail, V>) -> Binding<V> {
    Binding(
      get: { style[keyPath: k] },
      set: { value in
        var updated = style
        updated[keyPath: k] = value
        if updated.valid { s.edit { $0.detail = updated } }
      })
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 11) {
      Toggle(
        "Screen detail",
        isOn: Binding(
          get: { s.current?.detail != nil },
          set: { value in
            let next = value ? style : nil
            s.edit { $0.detail = next }
          }))
      if s.current?.detail != nil {
        Button {
          s.openScreenCut(single: style)
        } label: {
          Label("Find a control by name…", systemImage: "text.magnifyingglass")
        }
        TextField("Heading", text: input(\.heading), axis: .vertical).lineLimit(1...3)
        TextField("Brand", text: input(\.brand))
        if let current = s.current {
          Color.clear.aspectRatio(current.pictureAspect, contentMode: .fit).frame(maxHeight: 300)
            .overlay {
              GeometryReader { g in
                let box = g.size
                let location = CGPoint(x: style.x * box.width, y: style.y * box.height)
                ZStack {
                  Art(
                    current.asset, time: s.sourceFrameTime, fitToGrid: true,
                    turns: current.tone.quarterTurns, flip: current.tone.mirrored)
                  Circle().stroke(Color.black, lineWidth: 5).frame(width: 17, height: 17).position(
                    location)
                  Circle().stroke(Color(hex: style.accent), lineWidth: 2.5).frame(
                    width: 17, height: 17
                  ).position(location)
                }.clipped().contentShape(Rectangle())
                  .gesture(
                    DragGesture(minimumDistance: 0).onChanged { event in
                      var next = style
                      next.x = min(1, max(0, event.location.x / box.width))
                      next.y = min(1, max(0, event.location.y / box.height))
                      s.edit { $0.detail = next }
                    })
              }
            }.clipShape(RoundedRectangle(cornerRadius: 7)).help("Click the control to magnify")
        }
        Text(
          "Select a detail in the picture. Live shows the final layout. This replaces Fit, Crop and Camera while enabled."
        ).font(.caption).foregroundStyle(Color.muted)
        HStack {
          Text("Zoom")
          Slider(value: input(\.magnification), in: 1...8, step: 0.1)
          Text(String(format: "%.1f×", style.magnification)).monospacedDigit()
        }
        HStack {
          Toggle("Outline", isOn: input(\.outline))
          Spacer()
          ForEach(["83F0C6", "77BCFF", "FFCF68", "FC8B82", "BAA7FF", "FAFAFA"], id: \.self) { hex in
            Button {
              input(\.accent).wrappedValue = hex
            } label: {
              Circle().fill(Color(hex: hex)).frame(width: 15, height: 15).overlay(
                Circle().strokeBorder(style.accent == hex ? .white : .clear, lineWidth: 2))
            }.buttonStyle(.plain).help("#" + hex)
          }
        }
        HStack {
          Menu("Pointer") {
            Button("Click pulse") { s.addPointer(.click) }
            Button("Arrow") { s.addPointer(.guide) }
            if let id = s.current?.id, s.p.layers.contains(where: { $0.marker?.shot == id }) {
              Divider()
              Button("Remove pointer") { s.p.layers.removeAll { $0.marker?.shot == id } }
            }
          }.fixedSize().disabled(s.busy)
          Button("Apply layout to all") { s.applyDetailToSequence(style) }
        }
        Text("Pointers follow the focus and shot. Editing the drawing by hand detaches it.")
          .font(.caption).foregroundStyle(Color.muted)
      }
    }
  }
}

struct TutorialMenu: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    Menu("Open tutorial") {
      Button("English · Editable script") { s.openTutorial(false) }
      Button("Persian · Editable script") { s.openTutorial(true) }
      Divider()
      Button("English · Mac narration") { s.openTutorial(false, voice: true) }
      Button("Persian · Piper narration") { s.openTutorial(true, voice: true) }.disabled(
        !s.voiceOptions.piperReady)
    }.disabled(s.busy).help(
      "Open a new 24-second project with editable screens, pointers and sound")
  }
}
extension Studio {
  func openTutorial(_ persian: Bool, voice: Bool = false) {
    let folder = generated.appendingPathComponent("Tutorial-" + UUID().uuidString)
    let images = resources.appendingPathComponent("Tutorial")
    let initial = activeID
    var options = voiceOptions
    options.externalEffects = false
    options.service = persian ? .piper : .native
    if !persian { options.macVoice = "Samantha" }
    let selected = options
    startJob("Building an editable tutorial") { runner in
      let job = Task.detached {
        try StarterFilm.make(
          runner, images: images, folder: folder, persian: persian,
          narrate: voice, options: selected
        ) { n, total in
          Task { @MainActor in
            if self.busy { self.status = "Tutorial · Shot \(n) of \(total)" }
          }
        }
      }
      let project = try await withTaskCancellationHandler(
        operation: { try await job.value }, onCancel: { job.cancel() })
      try Task.checkCancellation()
      guard initial == self.activeID else { throw Failure("The active project changed.") }
      self.new(project)
      guard self.p == project else { return }
      self.inspector = 1
      self.hideInspector = false
      self.liveAudio = false
      self.liveScope = .shot
      self.live = true
      self.voiceOptions.service = selected.service
      self.status = "Tutorial · Choose a shot, replace the picture and select a control to magnify"
    }
  }
  func addPointer(_ preset: InkPreset) {
    guard let clip = current, let detail = clip.detail else { return }
    let (w, h) = dimensions(p.ratio, 1080)
    let point = ProductStage(w, h).point(for: clip)
    let recipe = DrawingRecipe.example(
      preset, ratio: p.ratio, fps: p.fps, point: point, color: detail.accent, width: 0.008)
    let destination = generated
    let initial = activeID
    let delay = min(0.50, clip.seconds * 0.25)
    startJob("Drawing pointer") { runner in
      let asset = try await Task.detached {
        try runner.renderDrawing(recipe, edge: 720, folder: destination)
      }.value
      try Task.checkCancellation()
      guard self.activeID == initial,
        self.p.clips.contains(where: { $0.id == clip.id && $0.detail != nil })
      else {
        throw Failure("The selected screen changed.")
      }
      var q = self.p
      q.media.append(asset)
      q.layers.removeAll { $0.marker?.shot == clip.id }
      q.layers.append(
        Layer(
          asset: asset, duration: asset.length, size: 1, fade: false,
          marker: DetailMarker(shot: clip.id, point: point, delay: delay)))
      q.alignGeneratedSound()
      self.p = try q.checked()
      self.status = "Pointer follows screen detail · Use Undo to restore the previous layer"
    }
  }
}
