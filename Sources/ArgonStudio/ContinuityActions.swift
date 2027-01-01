import SwiftUI
import UniformTypeIdentifiers

@MainActor final class CastSession: ObservableObject {
  @Published var personaID: UUID?
  @Published var poseID: UUID?
  @Published var shots = Set<UUID>() { didSet { if oldValue != shots { resetProof() } } }
  @Published var position = ArtworkPosition.left
  @Published var scale = 0.26
  @Published var fraction = 0.45 { didSet { if oldValue != fraction { resetProof() } } }
  @Published var proof: ContinuityProof?
  @Published var send = Set<UUID>()
  @Published var question = ""
  @Published var notes = ""
  @Published var focus: UUID?
  func resetProof() {
    proof = nil
    send = []
    notes = ""
  }
}

extension Studio {
  func openCast(_ character: Persona? = nil) {
    guard let person = character ?? p.cast.first else {
      manage("Characters")
      return
    }
    let state = CastSession()
    state.personaID = person.id
    state.poseID = person.reference
    let linked = p.layers.compactMap { l -> UUID? in
      guard let item = l.artwork, item.character == person.id else { return nil }
      return item.shot
    }
    state.shots =
      linked.isEmpty
      ? Set([current?.id].compactMap { $0 }) : Set(linked).intersection(p.clips.map(\.id))
    state.focus = current?.id
    castEdit = state
    page = 15
    status = "Choose shots for the same character or product artwork"
  }
  func generateGuide(name: String, palette: Int) {
    let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !label.isEmpty, label.count < 100, GuideArtwork.ramps.indices.contains(palette) else {
      error = "Choose a short name and a palette."
      return
    }
    let folder = generated
    let project = activeID
    startJob("Drawing three poses on this Mac") { _ in
      let assets = try await Task.detached {
        try GuideArtwork.Pose.allCases.map { pose in
          try Task.checkCancellation()
          return try GuideArtwork(palette: palette, pose: pose).save(in: folder)
        }
      }.value
      try Task.checkCancellation()
      guard project == self.activeID, let first = assets.first else { return }
      var card = GuideArtwork(palette: palette).persona(name: label, reference: first.id)
      card.poses = zip(GuideArtwork.Pose.allCases.dropFirst(), assets.dropFirst()).map {
        CastPose(title: $0.rawValue, id: $1.id)
      }
      var projectCopy = self.p
      projectCopy.media += assets
      projectCopy.cast.append(card)
      self.p = try projectCopy.checked()
      self.openCast(card)
      self.status = "Three transparent poses ready · use Save kit to reuse them in a new episode"
    }
  }
  func linkArtwork(_ person: Persona) {
    let state = castEdit
    guard let pose = state.poseID else { return }
    do {
      p = try p.settingArtwork(
        person, asset: pose, shots: state.shots, position: state.position, size: state.scale)
      state.resetProof()
      status = "Linked artwork to \(state.shots.count) shots · undo available"
    } catch { self.error = error.localizedDescription }
  }
  func proveCast(_ person: Persona) {
    let project = p
    let state = castEdit
    let id = activeID
    let targets = state.shots
    let fraction = state.fraction
    state.resetProof()
    startJob("Rendering local reference frames") { r in
      let sheet = try await Task.detached {
        try r.continuity(project, person: person, shots: targets, fraction: fraction) { n, count in
          Task { @MainActor in self.status = "Compositing still \(n) of \(count)" }
        }
      }.value
      try Task.checkCancellation()
      guard self.activeID == id, state === self.castEdit, state.personaID == person.id,
        state.shots == targets
      else { return }
      state.proof = sheet
      if !targets.contains(state.focus ?? UUID()) { state.focus = sheet.takes.first?.id }
      self.status =
        "Local reference sheet ready · select individual pictures for optional AI review"
    }
  }
  func saveCastSheet(_ proof: ContinuityProof) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.jpeg]
    panel.nameFieldStringValue = "Continuity.jpg"
    panel.message = "Export the reference and all the rendered frames in this review."
    guard panel.runModal() == .OK, let file = panel.url else { return }
    do {
      try proof.export().write(to: file, options: .atomic)
      status = "Saved " + file.lastPathComponent
    } catch { self.error = error.localizedDescription }
  }
  func uncast(_ id: UUID) {
    var q = p
    for index in q.layers.indices where q.layers[index].artwork?.character == id {
      q.detachArtwork(at: index)
    }
    q.cast.removeAll { $0.id == id }
    p = q
    status = "Removed character · existing artwork kept as independent layers"
  }
}

extension Studio {
  func prepareArtwork(_ person: Persona, source: Asset) {
    guard let pose = person.artworkOptions.first(where: { $0.id == source.id }) else { return }
    let portrait = p.ratio == "9:16"
    let title = person.name + " · " + pose.title
    let project = activeID
    startJob("Preparing the full artwork on this Mac") { _ in
      let image = try await Task.detached {
        try ArtworkInput.make(source, title: title, portrait: portrait)
      }.value
      try Task.checkCancellation()
      guard project == self.activeID, self.p.media.contains(source) else { return }
      self.route(
        .runway, "Image to video",
        "Animate a small, natural gesture in the chosen pose. Keep the original artwork, framing and background stable. "
          + String(person.direction.prefix(640)))
      self.estimate = 0
      self.hideInspector = false
      self.artworkInput = image
      self.status = "Review the full pose and prompt · no provider called"
    }
  }
}
