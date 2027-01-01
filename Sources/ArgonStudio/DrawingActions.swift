import SwiftUI
import UniformTypeIdentifiers

@MainActor final class InkSession: ObservableObject {
  @Published var book = DrawingRecipe()
  @Published var index = 0
  @Published var at = 0.0
  @Published var originLayer: UUID?
  @Published var originShot: UUID?
  @Published var guide: NSImage?
  @Published var tool = MarkTool.arrow
  @Published var color = "83F0C6"
  @Published var width = 0.012
  @Published var onion = true
  @Published var selected: UUID?
  @Published var undoList = [DrawingRecipe]()
  @Published var redoList = [DrawingRecipe]()
  @Published var pendingPreset: InkPreset?
  @Published var location = InkPoint(0.5, 0.5)

  var cell: DrawingCel { book.cels.indices.contains(index) ? book.cels[index] : DrawingCel() }
  var elapsed: Double {
    Double(book.cels.prefix(index).reduce(0) { $0 + $1.hold }) / Double(book.fps)
  }
  func start(_ drawing: DrawingRecipe, time: Double, shot: UUID?, layer: UUID?) {
    guard drawing.valid else { return }
    book = drawing
    index = 0
    selected = nil
    guide = nil
    at = time
    originLayer = layer
    originShot = shot
    pendingPreset = nil
    undoList = []
    redoList = []
    location = InkPoint(0.5, 0.5)
  }
  func change(_ operation: (inout DrawingRecipe) -> Void) {
    var q = book
    operation(&q)
    guard q != book else { return }
    undoList.append(book)
    if undoList.count > 60 { undoList.removeFirst() }
    redoList.removeAll()
    book = q
    index = min(index, book.cels.count - 1)
  }
  func updateCell(_ body: (inout DrawingCel) -> Void) {
    let i = index
    change { body(&$0.cels[i]) }
  }
  func updateStroke(_ body: (inout InkStroke) -> Void) {
    guard let n = cell.strokes.firstIndex(where: { $0.id == selected }) else { return }
    updateCell { body(&$0.strokes[n]) }
  }
  func updateColor(_ value: String) {
    guard DrawingRecipe.colorValid(value) else { return }
    color = value
    updateStroke { $0.color = value }
  }
  func use(_ value: DrawingRecipe) {
    change { $0 = value }
    index = 0
    selected = nil
    pendingPreset = nil
  }
  func undo(_ forward: Bool) {
    if forward, let next = redoList.popLast() {
      undoList.append(book)
      book = next
    }
    if !forward, let prior = undoList.popLast() {
      redoList.append(book)
      book = prior
    }
    index = min(index, book.cels.count - 1)
    selected = nil
    pendingPreset = nil
  }
  func add(copy: Bool) {
    let next = copy ? cell.copy() : DrawingCel(hold: min(6, cell.hold))
    let i = index + 1
    change { $0.cels.insert(next, at: i) }
    index = i
    selected = nil
  }
  func move(_ by: Int) {
    let source = index
    let target = index + by
    guard book.cels.indices.contains(target) else { return }
    change { $0.cels.swapAt(source, target) }
    index = target
  }
  func apply(_ preset: InkPreset, at point: InkPoint) {
    location = point
    use(
      .example(preset, ratio: book.ratio, fps: book.fps, point: point, color: color, width: width))
  }
  func readFile() throws {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.json]
    guard panel.runModal() == .OK, let file = panel.url else { return }
    let n = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
    guard n.isRegularFile == true, let size = n.fileSize, size <= 24_000_000 else {
      throw Failure("Choose a drawing JSON file up to 24 MB.")
    }
    let item = try JSONDecoder().decode(DrawingRecipe.self, from: Data(contentsOf: file))
    guard item.valid else { throw Failure("Check cel holds, colors and coordinates.") }
    use(item)
  }
  func saveFile() throws {
    guard book.valid else { throw Failure("Check the drawing and its timing first.") }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.json]
    panel.nameFieldStringValue = "Drawing.json"
    if panel.runModal() == .OK, let file = panel.url { try write(book, to: file) }
  }
}

extension Studio {
  func openDrawing(shot: Clip? = nil, layer: Layer? = nil) {
    let stored = shot?.asset.drawing ?? layer?.asset?.drawing
    let blank = DrawingRecipe(
      ratio: p.ratio, fps: p.fps, transparent: !p.clips.isEmpty, cels: [DrawingCel(hold: 2 * p.fps)]
    )
    let anchor = layer?.start ?? (shot != nil ? start : (currentTime ?? start))
    drawing.start(
      stored ?? blank, time: min(max(0, anchor), max(0, p.duration - 0.05)), shot: shot?.id,
      layer: layer?.id)
    showing = false
    page = 13
    if drawing.book.transparent && !p.clips.isEmpty { refreshDrawingGuide() }
  }
  func refreshDrawingGuide() {
    let project = p
    let time = drawing.at + drawing.elapsed
    let id = drawing.originLayer
    startJob("Preparing drawing guide") { r in
      let bytes = try await Task.detached { try r.drawingGuide(project, at: time, excluding: id) }
        .value
      try Task.checkCancellation()
      self.drawing.guide = NSImage(data: bytes)
      self.status = "Guide at \(clock(min(time,project.duration),true)) · Preview only"
    }
  }
  func commitDrawing(asCopy: Bool, edge: Int) {
    let book = drawing.book
    let begin = drawing.at
    let layerID = asCopy ? nil : drawing.originLayer
    let shotID = asCopy ? nil : drawing.originShot
    let folder = generated
    guard book.valid && book.visible && begin.isFinite else {
      error = "Add a mark, title and valid frame holds."
      return
    }
    if book.transparent && (p.clips.isEmpty || begin < 0 || begin >= p.duration) {
      error = "Use a solid canvas for a new shot, or choose a start time inside the timeline."
      return
    }
    if book.transparent && book.ratio != p.ratio {
      error = "Match the drawing to the project ratio before adding the layer."
      return
    }
    startJob("Rendering drawing") { r in
      let asset = try await Task.detached {
        try r.renderDrawing(book, edge: edge, folder: folder) { part in
          Task { @MainActor in
            if self.busy { self.status = "Rendering \(book.name) · \(Int(part*100))%" }
          }
        }
      }.value
      try Task.checkCancellation()
      var q = self.p
      q.media.append(asset)
      if book.transparent {
        let span = min(asset.length, q.duration - begin)
        if let id = layerID, let n = q.layers.firstIndex(where: { $0.id == id }) {
          q.layers[n].asset = asset
          q.layers[n].marker = nil
          q.layers[n].artwork = nil
          q.layers[n].duration = span
          q.layers[n].start = begin
          q.layers[n].timeOrigin = nil
          q.layers[n].originalDuration = nil
        } else {
          q.layers.append(Layer(asset: asset, start: begin, duration: span, size: 1, fade: false))
        }
      } else if let id = shotID, let n = q.clips.firstIndex(where: { $0.id == id }) {
        q.clips[n].asset = asset
        q.clips[n].start = 0
        q.clips[n].speed = 1
        q.clips[n].endSpeed = nil
        q.clips[n].seconds = asset.length
      } else {
        if q.clips.isEmpty {
          q.ratio = book.ratio
          q.rate = book.fps
        }
        q.clips.append(Clip(asset: asset, seconds: asset.length))
      }
      self.p = try q.checked()
      if !book.transparent && shotID == nil { self.choose(q.clips.count - 1) }
      self.inspector = book.transparent ? 3 : 1
      self.hideInspector = false
      self.page = 0
      self.status =
        book.name
        + (book.containsBox
          ? " · Check every output for overlay position and timing." : " · Editable drawing saved")
    }
  }
}
