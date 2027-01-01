import AppKit
import SwiftUI

@MainActor final class MaskSession: ObservableObject {
  let owner: UUID
  let returnPage: Int
  @Published var files: [MaskSource]
  @Published var index = 0
  @Published var frame: ScreenRead?
  @Published var copies = [Asset]()
  @Published var inspected = Set<UUID>()
  @Published var filter = ""
  @Published var didRead = false
  @Published var hover: UUID?
  let sources: [Asset]
  init(_ entry: MaskSource, in project: UUID, page: Int, pool: [Asset]) {
    owner = project
    returnPage = page
    files = [entry]
    sources = pool.filter { !$0.bundled && ["image", "video"].contains($0.kind) }
  }
  var review: Bool { copies.count == files.count }
  var current: MaskSource { files[index] }
  var ready: Bool { files.allSatisfy(\.ready) }
  var canUse: Bool { review && inspected == Set(copies.map(\.id)) }
  var candidates: [ControlLabel] {
    ControlLabel.matches(frame?.labels ?? [], for: filter, whole: false)
  }
  var addresses: [ControlLabel] {
    (frame?.labels ?? []).filter {
      $0.text.range(of: #"[^\s@]+@[^\s@]+\.[^\s@]+"#, options: .regularExpression) != nil
    }
  }
  func resetView(_ n: Int) {
    frame = nil
    hover = nil
    didRead = false
    filter = ""
    index = n
  }
  func addLabel(_ label: ControlLabel) {
    guard !review else { return }
    files[index].append(ScreenMask(label: label))
  }
  func copyMasks() {
    guard index > 0, !review else { return }
    for item in files[index - 1].masks { files[index].append(item) }
  }
}

extension Studio {
  func openMasks(_ asset: Asset, start: Double = 0, end: Double? = nil) {
    do {
      let row = try MaskSource(asset, start: start, end: end)
      let session = MaskSession(row, in: activeID, page: page, pool: sampleSources)
      maskSession = session
      page = 17
      clearFrames()
      showMaskSource(session, 0)
    } catch { self.error = error.localizedDescription }
  }

  func addMaskSource(_ state: MaskSession, asset: Asset) {
    guard !state.review && !busy else { return }
    do {
      state.files.append(try MaskSource(asset))
      showMaskSource(state, state.files.count - 1)
    } catch { self.error = error.localizedDescription }
  }
  func showMaskSource(_ state: MaskSession, _ n: Int, recognize: Bool = false) {
    guard !busy, state.owner == activeID, maskSession === state, state.files.indices.contains(n)
    else { return }
    state.resetView(n)
    if state.review { return }
    let item = state.current
    let clip = Clip(asset: item.asset, seconds: item.asset.length)
    startJob(recognize ? "Reading visible labels on your Mac" : "Loading the source frame") { r in
      let read = try await Task.detached {
        try r.screenRead(clip, at: item.time, recognize: recognize)
      }.value
      try Task.checkCancellation()
      guard self.maskSession === state, state.current.id == item.id else { return }
      state.frame = read
      state.didRead = recognize
      self.status =
        "Local preview · Draw over private regions. No picture or detected text is sent."
    }
  }
  func renderMasks(_ state: MaskSession) {
    guard state.owner == activeID && maskSession === state && state.ready && !state.review else {
      return
    }
    let requests = state.files
    let sources = p
    let folder = generated.appendingPathComponent("Masked-" + UUID().uuidString)
    startJob("Rendering local masked copies") { r in
      var result = [Asset]()
      var accepted = false
      defer { if !accepted { try? fm.removeItem(at: folder) } }
      for (n, item) in requests.enumerated() {
        try Task.checkCancellation()
        self.status = "Masking source \(n+1) of \(requests.count) on this Mac"
        let copy = try await Task.detached { try r.maskedCopy(item, in: folder) }.value
        result.append(copy)
      }
      try Task.checkCancellation()
      guard self.activeID == state.owner, self.maskSession === state, self.p == sources else {
        throw Failure("The selection changed. Review these sources before trying again.")
      }
      state.copies = result
      state.inspected = []
      state.resetView(0)
      accepted = true
      self.status = "Review the encoded files. Check the entire picture and any retained audio."
    }
  }
  func useMasks(_ state: MaskSession) {
    guard maskSession === state, state.canUse, activeID == state.owner else { return }
    do {
      let project = try Project.maskedSession(state.copies)
      new(project)
      guard p == project else { return }
      page = 4
      status =
        "New project · Only the reviewed copies were added. Your original files are still in the previous project."
    } catch { self.error = error.localizedDescription }
  }
}
