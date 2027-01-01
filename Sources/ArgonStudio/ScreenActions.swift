import SwiftUI

@MainActor final class ScreenSession: ObservableObject {
  let owner: UUID
  let single: Bool
  @Published var cut: ScreenCut
  @Published var index = 0
  @Published var result: ScreenRead?
  @Published var query = ""
  var step: ScreenStep { cut.steps[index] }
  var matches: [ControlLabel] {
    ControlLabel.matches(result?.labels ?? [], for: query, whole: false)
  }
  init(_ draft: ScreenCut, owner: UUID, single: Bool) {
    self.owner = owner
    self.single = single
    cut = draft
    query = draft.steps[0].label
  }
  func select(_ i: Int) {
    guard cut.steps.indices.contains(i) else { return }
    result = nil
    index = i
    query = step.label
  }
  func selectLabel(_ label: ControlLabel) {
    guard let result else { return }
    let ratio = cut.ratio
    cut.steps[index].use(label, in: result, ratio: ratio)
    // The recognized wording stays in the temporary review window.
  }
}

extension Studio {
  func openScreenCut(single style: ScreenDetail? = nil) {
    do {
      var draft = p
      if let style, let shot = current {
        draft.storyboard = Storyboard(
          brief: "", title: "Find a control", ratio: p.ratio,
          shots: [
            ShotIdea(
              title: style.heading, caption: shot.caption, keywords: "",
              seconds: min(600, max(0.25, shot.seconds)), assetID: shot.asset.id, screen: style)
          ])
        if !draft.media.contains(where: { $0.id == shot.asset.id }) {
          draft.media.append(shot.asset)
        }
      }
      var cut = try ScreenCut(project: draft)
      if let style, let shot = current {
        cut.steps[0].clip = shot
        cut.steps[0].style = style
        cut.steps[0].sample = max(0, min(0.99, ((playhead ?? start) - start) / shot.seconds))
      }
      let session = ScreenSession(cut, owner: activeID, single: style != nil)
      screenSession = session
      page = 16
      status = "Select a control by name or click the picture. Text recognition runs locally."
      if session.single { scanScreens(session, all: false) }
    } catch { self.error = error.localizedDescription }
  }

  func scanScreens(_ state: ScreenSession, all: Bool) {
    guard activeID == state.owner, screenSession === state else { return }
    let candidate = state.cut
    let current = state.index
    let list = all ? candidate.pending : [current]
    guard !list.isEmpty else {
      status = "Add a label or choose the point directly."
      return
    }
    let term = state.query
    startJob("Looking for controls on this Mac") { runner in
      var draft = candidate
      var chosen: ScreenRead?
      var hits = 0
      var last: (UUID, Double, ScreenRead)?
      for (j, n) in list.enumerated() {
        try Task.checkCancellation()
        self.status = "Reading screen \(j+1) of \(list.count) · On this Mac"
        let item = draft.steps[n]
        let image: ScreenRead
        if let cached = last, cached.0 == item.clip.asset.id && cached.1 == item.time {
          image = cached.2
        } else {
          image = try await Task.detached {
            try runner.screenRead(item.clip, at: item.time)
          }.value
          last = (item.clip.asset.id, item.time, image)
        }
        if !all { draft.steps[n].label = String(term.prefix(100)) }
        if draft.steps[n].findUnique(in: image, ratio: candidate.ratio) { hits += 1 }
        if n == current { chosen = image }
      }
      try Task.checkCancellation()
      guard self.activeID == state.owner, self.screenSession === state else { return }
      state.cut = draft
      if let chosen { state.result = chosen }
      self.status =
        all
        ? "\(hits) labels found · \(draft.unresolved) still need a point. Check each result."
        : "\(chosen?.labels.count ?? 0) labels · \(hits == 1 ? "One exact match selected. Check the point." : "Choose a match or click the picture.")"
    }
  }

  func applyScreenCut(_ state: ScreenSession) {
    guard self.activeID == state.owner, screenSession === state else { return }
    let draft = state.cut
    if state.single {
      let selected = state.step
      guard current == selected.clip, selected.confirmed, selected.style.valid else {
        error = "This screen changed. Reopen it in Inspector."
        return
      }
      edit { $0.detail = selected.style }
      status = "Magnified area updated · Check in Live"
      page = 0
      screenSession = nil
      return
    }
    let original = p
    let voice = voiceOptions
    let folder = generated.appendingPathComponent("Walkthrough-" + UUID().uuidString)
    startJob("Assembling a new walkthrough") { runner in
      let work = Task.detached {
        try draft.build(original, runner: runner, folder: folder, voice: voice) { n, total in
          Task { @MainActor in
            if self.screenSession === state && self.busy {
              self.status = "Assembling shot \(n) of \(total)"
            }
          }
        }
      }
      let result = try await withTaskCancellationHandler(
        operation: { try await work.value }, onCancel: { work.cancel() })
      try Task.checkCancellation()
      guard self.activeID == state.owner, self.screenSession === state, self.p == original else {
        throw Failure(
          "The project changed while building. Review the source storyboard before retrying.")
      }
      self.new(result)
      guard self.p == result else { return }
      self.inspector = 1
      self.hideInspector = false
      self.liveScope = .shot
      self.live = true
      self.liveAudio = false
      if draft.speech.generates {
        self.voiceOptions.service = draft.speech == .piper ? .piper : .native
      }
      if let warning = result.soundWarnings.first {
        self.status = warning
      } else if draft.speech == .plan {
        self.status = "New edit ready · Open Sound to choose voices for the prepared lines"
      } else {
        self.status =
          "New walkthrough · Review timing, labels and sound. The original project is unchanged."
      }
    }
  }
}
