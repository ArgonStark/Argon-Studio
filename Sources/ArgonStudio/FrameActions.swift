import SwiftUI

extension Studio {
  var sampleSources: [Asset] {
    p.episode?.available(p) ?? p.media.filter { $0.kind != "audio" }
  }
  var reviewedFrames: FrameSelection { FrameSelection(sourceSamples, allowed: sampleSources) }
  var requestFrames: FrameSelection {
    guard let stagedFrames, selectedDirector == stagedFrames else {
      return FrameSelection([], allowed: [])
    }
    return reviewedFrames
  }
  func clearFrames() {
    sourceSamples = []
    sampleQuestion = ""
    sampleNotes = ""
    stagedFrames = nil
    sampleID = nil
    study = .demo
  }
  func openFrames() {
    stagedFrames = nil
    status = "Review the full image before attaching · No uploads"
    page = 12
  }
  func makeSamples(_ item: Asset, from start: Double, to end: Double, count: Int, recognize: Bool) {
    stagedFrames = nil
    startJob("Sampling on this Mac") { r in
      let batch = try await Task.detached {
        try r.sampleFrames(item, start: start, end: end, count: count, recognize: recognize) {
          i, n in
          Task { @MainActor in self.status = "Reading frame \(i) of \(n) locally" }
        }
      }.value
      try Task.checkCancellation()
      let remain = self.sourceSamples.filter { $0.review || $0.source != item.id }
      let extra = batch.filter { new in
        !remain.contains(where: { $0.source == new.source && abs(new.time - $0.time) < 0.001 })
      }
      let next = remain + extra
      guard next.count <= 160 else {
        throw Failure(
          "Remove some unneeded samples first. Selected frames are retained between ranges.")
      }
      self.sourceSamples = next
      self.sampleID = extra.first?.id ?? remain.first?.id
      self.status = "\(batch.count) samples read locally · No uploads"
    }
  }
  func toggleFrame(_ id: UUID) {
    guard let n = sourceSamples.firstIndex(where: { $0.id == id }) else { return }
    if !sourceSamples[n].review && reviewedFrames.items.count >= 12 {
      error = "Choose up to 12 frames for a request. Deselect one to continue."
      return
    }
    sourceSamples[n].review.toggle()
    stagedFrames = nil
  }
  func reorderFrame(_ id: UUID, by delta: Int) {
    let items = reviewedFrames.items
    guard let n = items.firstIndex(where: { $0.id == id }), items.indices.contains(n + delta),
      let a = sourceSamples.firstIndex(where: { $0.id == id }),
      let b = sourceSamples.firstIndex(where: { $0.id == items[n + delta].id })
    else { return }
    sourceSamples.swapAt(a, b)
    stagedFrames = nil
  }
  func assignSamples() {
    guard let active = p.storyboard, !reviewedFrames.items.isEmpty else { return }
    let next = reviewedFrames.assigned(to: active)
    let count = min(next.shots.count, reviewedFrames.items.count)
    let ask = NSAlert()
    ask.messageText = "Set the first \(count) storyboard shots?"
    ask.informativeText =
      "Use the selected frames in strip order to set sources and in points. Keep the text and trim any shots longer than the remaining footage. Your current timeline is unchanged."
    ask.addButton(withTitle: "Assign")
    ask.addButton(withTitle: "Cancel")
    guard ask.runModal() == .alertFirstButtonReturn else { return }
    stagedFrames = nil
    setBoard(next)
    status = "Assigned \(count) storyboard shots locally"
  }
  func attachSamples() {
    guard let target = selectedDirector, !reviewedFrames.items.isEmpty else { return }
    do { try Client.verifyStills(reviewedFrames.pictures) } catch {
      self.error = error.localizedDescription
      return
    }
    stagedFrames = target
    group = false
    page = 4
    status = "Attached to the next \(target.id) storyboard request · Nothing sent"
  }
  func studySamples() {
    let reviewed = reviewedFrames
    guard !reviewed.items.isEmpty else { return }
    let input = reviewed.prompt(study, question: sampleQuestion)
    reviewStills(input, pictures: reviewed.pictures) { self.sampleNotes = $0 }
  }
  func reviewStills(
    _ input: String, pictures: [Data], completion: @escaping @MainActor (String) -> Void
  ) {
    guard let model = selectedDirector, !pictures.isEmpty, !busy else { return }
    guard p.allowed.contains(model.id), keys.contains(model.id) else {
      providerChoice = model
      page = 2
      status = "Connect \(model.id) and enable this project, then open Review frames."
      return
    }
    let options = config(model)
    let charge = model == .codexCLI ? 0 : estimate
    guard
      model == .codexCLI
        || (charge.isFinite && charge > 0 && charge + p.spend <= p.budget + 0.00001)
    else {
      error = "Enter a positive estimate within this project's remaining budget, including images."
      return
    }
    do {
      try Client.verifyStills(pictures)
      let ask = NSAlert()
      ask.messageText = "Send \(pictures.count) selected pictures to \(model.id)?"
      let route = model == .custom ? options.endpoint : options.model
      let note =
        model == .codexCLI
        ? "Account limits apply." : "Reserve $\(number(charge)), even on failure. Charges may vary."
      ask.informativeText =
        "\(route)\nThis sends the reviewed prompt and JPEG samples, including any text visible inside the images. No audio or video files. \(note)"
      ask.addButton(withTitle: "Send for review")
      ask.addButton(withTitle: "Cancel")
      guard ask.runModal() == .alertFirstButtonReturn else { return }
      let key = model == .codexCLI ? "" : try Vault.get(keyID(model))
      stagedFrames = nil
      let project = activeID
      startJob("Reviewing frames · \(model.id)") { r in
        let result: String
        if model == .codexCLI {
          result = try await Task.detached {
            try r.appServer(.turn, prompt: input, model: options.model, pictures: pictures)
              .reply
          }.value
        } else {
          let client = Client(provider: model, config: options, key: key)
          result = try await self.metered(
            client, "Review frames", estimate: charge, characters: input.count
          ) { api in
            try await api.chat(input, pictures: pictures)
          }
        }
        try Task.checkCancellation()
        guard self.activeID == project else { return }
        completion(String(result.prefix(24000)))
        self.status = "Review the findings before using them. No edits applied."
      }
    } catch { self.error = error.localizedDescription }
  }
}
