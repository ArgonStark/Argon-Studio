import SwiftUI

enum ProductionChoice: Int, CaseIterable {
  case local, review, automatic
  var label: String {
    switch self {
    case .local: return "Use my media"
    case .review: return "Find footage"
    case .automatic: return "Find & import"
    }
  }
  var note: String {
    switch self {
    case .local: return "Uses project assets and built-in storyboard stills. No web search."
    case .review: return "Search Commons for silent footage. Pick files before downloading."
    case .automatic:
      return
        "Automatically download matching silent footage from Commons, up to 64 MB per clip and 240 MB per run. Review before editing."
    }
  }
}
extension Studio {
  var production: ProductionChoice { ProductionChoice(rawValue: sourceMode) ?? .local }
  var directorModels: [Provider] { [.codexCLI, .router, .open, .google, .claude, .custom] }
  var selectedDirector: Provider? { directorModels.first { $0.id == creativeModel } }
  var directorAssets: [Asset] { p.media.filter { $0.kind != "audio" } }
  var incoming: URL { (test ? resources : support).appendingPathComponent("Footage") }
  var referenceCards: [Resource] { library.filter { p.favorites.contains($0.id) } }
  func boardAsset(_ shot: ShotIdea) -> Asset? {
    guard let id = shot.assetID else { return nil }
    return directorAssets.first { $0.id == id }
  }
  func plateAsset(_ shot: ShotIdea, index: Int) -> Asset {
    let code = shot.plate ?? Storyboard.reference(shot.keywords, index: index)
    if code.hasPrefix("sample:"), let n = Int(code.dropFirst(7)), demoNames.indices.contains(n) {
      return Asset(path: code, kind: "image", length: shot.seconds)
    }
    let safe = code.range(of: #"^[a-z0-9-]{1,90}$"#, options: .regularExpression) != nil
    let folder = resources.appendingPathComponent("Stills")
    if safe && fm.fileExists(atPath: folder.appendingPathComponent(code + ".jpg").path) {
      return Asset(
        path: "plate:" + code, kind: "image", length: shot.seconds
      )
    }
    return Asset(path: "sample:\(index % demoNames.count)", kind: "image", length: shot.seconds)
  }
  var directorRequest: String {
    Storyboard.prompt(
      creativePrompt.trimmingCharacters(in: .whitespacesAndNewlines), p,
      requestFootage: production != .local, prior: reviseMode ? p.storyboard : nil,
      references: referenceCards) + requestFrames.storyboardGuide
  }
  func direct() {
    guard !busy else { return }
    let text = creativePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else {
      error = "Describe your video first."
      return
    }
    let model = selectedDirector
    let mode = production
    let project = p
    let permission = stockPolicy
    let frames = requestFrames
    let team = group && frames.items.isEmpty
    do { try Client.verifyStills(frames.pictures) } catch {
      self.error = error.localizedDescription
      return
    }
    let previous = reviseMode ? project.storyboard : nil
    if let a = model {
      guard keys.contains(a.id), p.allowed.contains(a.id) else {
        providerChoice = a
        page = 2
        status = "Connect \(a.id) and enable access for this project, then return to Create."
        return
      }
    }
    let charge = model == nil || model == .codexCLI ? 0 : estimate
    if model != nil && model != .codexCLI {
      guard charge > 0, charge.isFinite, charge + p.spend <= p.budget + 0.00001 else {
        error = "Enter the estimated request cost within the remaining project budget."
        return
      }
    }
    let input = directorRequest
    if model != nil || mode != .local {
      var notes = [String]()
      if let a = model {
        let media =
          project.episode != nil && project.episode?.includeFilenames != true
          ? "numbered media types and lengths" : "media names and lengths"
        notes.append(
          "Send prompt, brand direction, selected style notes, \(media)\(previous != nil ? " and previous draft":"") to \(a.id). "
            + (frames.items.isEmpty
              ? "No media files are sent."
              : "Send \(frames.items.count) selected JPEGs and timestamps. Check for private information inside each picture. Only use a model with image input. No video or audio files are sent.")
        )
        notes.append(
          a == .codexCLI
            ? "Codex App Server · \(team ? "delegation on":"single director") · Account limits apply."
            : "Reserve $\(number(charge)) for this request. A failed request retains its reservation. Actual charges vary."
        )
        if a == .custom { notes.append(config(a).endpoint) }
      }
      if mode != .local {
        notes.append(
          "Send visual keywords to Wikimedia Commons. \(mode.note) \(permission.rawValue).")
        if permission == .shareAlike {
          notes.append(
            "ShareAlike can require releasing your adaptation under the same license. Review source terms before publishing."
          )
        }
      }
      let ask = NSAlert()
      ask.messageText = "Create a new storyboard?"
      ask.informativeText = notes.joined(separator: "\n\n")
      ask.addButton(withTitle: "Create draft")
      ask.addButton(withTitle: "Cancel")
      guard ask.runModal() == .alertFirstButtonReturn else { return }
    }
    var key = ""
    if let a = model, a != .codexCLI {
      do { key = try Vault.get(keyID(a)) } catch {
        self.error = error.localizedDescription
        return
      }
    }
    let config = model.map { self.config($0) }
    stagedFrames = nil
    startJob("Planning the shots") { runner in
      let board: Storyboard
      if let model, let config {
        let reply: String
        if model == .codexCLI {
          reply = try await Task.detached {
            try runner.appServer(
              .turn, prompt: input, model: config.model, team: team, research: false,
              pictures: frames.pictures
            ) { msg in
              Task { @MainActor in self.log(msg) }
            }.reply
          }.value
        } else {
          let client = Client(provider: model, config: config, key: key)
          reply = try await self.metered(
            client, "Storyboard", estimate: charge, characters: input.count
          ) { api in
            try await api.chat(input, pictures: frames.pictures)
          }
        }
        try Task.checkCancellation()
        self.history.add(project.name + " · Director · " + model.id, text, reply)
        board = try Storyboard.parse(reply, brief: text, project: project)
      } else {
        if let form = project.episode,
          form.instructions.trimmingCharacters(in: .whitespacesAndNewlines) == text,
          mode == .local, form.ready, form.kind != .translate
        {
          board = try form.board(project)
        } else {
          board = Storyboard.local(text, project: project, usingMedia: mode == .local)
        }
        self.history.add(project.name + " · Local storyboard", text, board.text)
      }
      guard board.valid else { throw Failure("The storyboard contains invalid shot settings.") }
      self.setBoard(board)
      if mode != .local {
        try await self.sourceShots(
          board.shots.filter { $0.assetID == nil }, auto: mode == .automatic, policy: permission,
          runner: runner)
      } else {
        self.status = "\(board.shots.count) shots ready · Review or build your timeline"
      }
    }
  }
  func setBoard(_ board: Storyboard) {
    p.storyboard = board
    choices = [:]
    stockNotes = [:]
    focusedShot = board.shots.first?.id
    reviseMode = false
    page = 4
  }
  func find(_ shots: [ShotIdea], auto: Bool) {
    guard !shots.isEmpty else {
      status = "All shots have footage."
      return
    }
    let permission = stockPolicy
    let msg = NSAlert()
    msg.messageText = auto ? "Find and download footage?" : "Search Wikimedia Commons?"
    let terms = shots.prefix(7).map(\.keywords).joined(separator: " · ")
    msg.informativeText =
      "\(shots.count) queries · \(terms)\(shots.count > 7 ? "…":"")\n\(permission.rawValue)\n"
      + (auto ? ProductionChoice.automatic.note : ProductionChoice.review.note)
    msg.addButton(withTitle: auto ? "Find & import" : "Find matches")
    msg.addButton(withTitle: "Cancel")
    guard msg.runModal() == .alertFirstButtonReturn else { return }
    startJob("Checking footage sources") { runner in
      try await self.sourceShots(shots, auto: auto, policy: permission, runner: runner)
    }
  }
  func sourceShots(_ shots: [ShotIdea], auto: Bool, policy: StockPolicy, runner: Runner)
    async throws
  {
    var cache = [String: [StockShot]]()
    var linked = 0
    var matched = 0
    var budget = FootageSearch.batchLimit
    var used = Set(p.media.compactMap { $0.credit?.source })
    var families = Set(p.media.compactMap { $0.credit?.footageFamily })
    let portrait = (p.storyboard?.ratio ?? p.ratio) == "9:16"
    let source = FootageSearch()
    for (n, item) in shots.enumerated() {
      try Task.checkCancellation()
      self.log("Finding shot \(n+1) of \(shots.count) · \(item.keywords)")
      stockNotes[item.id] = nil
      choices[item.id] = nil
      do {
        let words = try FootageSearch.queryText(item.keywords)
        let findings: [StockShot]
        if let seen = cache[words] {
          findings = seen
        } else {
          findings = try await source.search(
            words, seconds: item.seconds, portrait: portrait, policy: policy)
          cache[words] = findings
        }
        try Task.checkCancellation()
        let ranked =
          findings.filter { !used.contains($0.credit.source) }
          + findings.filter { used.contains($0.credit.source) }
        choices[item.id] = ranked
        guard !ranked.isEmpty else {
          stockNotes[item.id] =
            "No eligible silent footage. Try simpler visual terms or choose a local file."
          continue
        }
        matched += 1
        if auto {
          var found = false
          for hit in ranked.filter({
            $0.approxBytes <= budget && !used.contains($0.credit.source)
              && !families.contains($0.credit.footageFamily)
          })
          .prefix(3) {
            do {
              self.log("Downloading \(n+1)/\(shots.count) · \(hit.credit.title)")
              let (asset, bytes) = try await runner.importStock(
                hit, to: incoming, remaining: budget)
              try Task.checkCancellation()
              budget -= bytes
              self.attach(asset, to: item.id)
              linked += 1
              used.insert(hit.credit.source)
              families.insert(hit.credit.footageFamily)
              found = true
              break
            } catch {
              try Task.checkCancellation()
              self.log("Skipped \(hit.credit.title) · \(error.localizedDescription)")
            }
          }
          if !found {
            stockNotes[item.id] = "No new file imported. Inspect the matches or use local footage."
          }
        } else {
          stockNotes[item.id] = "\(ranked.count) results · choose a clip"
        }
      } catch {
        try Task.checkCancellation()
        stockNotes[item.id] = error.localizedDescription
        log("Shot \(n+1) · \(error.localizedDescription)")
      }
    }
    if let first = shots.first { focusedShot = first.id }
    status =
      auto
      ? "\(linked) silent videos imported · \(shots.count-linked) shots still need review"
      : "\(matched) of \(shots.count) shots have candidates · No videos downloaded"
  }
  func attach(_ asset: Asset, to id: UUID) {
    guard let i = p.storyboard?.shots.firstIndex(where: { $0.id == id }) else { return }
    var q = p
    if !q.media.contains(where: { $0.id == asset.id }) { q.media.append(asset) }
    q.storyboard?.shots[i].assetID = asset.id
    q.storyboard?.shots[i].inPoint = 0
    p = q
    stockNotes[id] = nil
  }
  func getStock(_ candidate: StockShot, for id: UUID) {
    if let existing = p.media.first(where: { $0.credit?.source == candidate.credit.source }) {
      attach(existing, to: id)
      return
    }
    startJob("Downloading silent footage · " + candidate.credit.title) { runner in
      let (a, _) = try await runner.importStock(candidate, to: self.incoming)
      try Task.checkCancellation()
      self.attach(a, to: id)
      self.status = "Added \(a.name) to your storyboard"
    }
  }
  func importShot(_ id: UUID) {
    let picker = NSOpenPanel()
    picker.allowedContentTypes = [.image, .movie]
    guard picker.runModal() == .OK, let u = picker.url else { return }
    startJob("Importing local shot") { r in
      let a = try await Task.detached { try r.probe(u) }.value
      guard a.kind != "audio" else { throw Failure("Choose a video or image.") }
      self.attach(a, to: id)
      self.status = "Shot added"
    }
  }
  func boardTimeline(append: Bool) {
    guard let board = p.storyboard, board.valid else {
      error = "Review the shot lengths, ratio and settings."
      return
    }
    var q = p
    if !append {
      q.clips = []
      q.cues = []
      q.layers = []
      q.ratio = board.ratio
      if q.episode?.kind.screen == true { q.fit = true }
      q.sounds.removeAll { $0.generatedCue != nil }
      q.soundDraft = nil
    }
    let index = q.clips.count
    var placeholders = 0
    var adjusted = 0
    for (n, s) in board.shots.enumerated() {
      var a: Asset
      if let file = boardAsset(s) {
        a = file
      } else {
        a = plateAsset(s, index: n)
        if let original = q.media.first(where: { $0.path == a.path }) { a = original }
        placeholders += 1
      }
      if !q.media.contains(where: { $0.id == a.id }) { q.media.append(a) }
      let from = a.kind == "video" ? s.inPoint ?? 0 : 0
      guard from < a.length else {
        error = "Move the in point earlier in shot \(n+1)."
        return
      }
      let seconds = a.kind == "image" ? s.seconds : min(s.seconds, a.length - from)
      if seconds < s.seconds { adjusted += 1 }
      q.clips.append(
        Clip(
          asset: a, start: from, seconds: seconds, caption: s.caption, grade: s.grade,
          motion: s.camera,
          transition: q.clips.isEmpty ? "Cut" : s.transition, detail: s.screen))
    }
    let cues = SoundCue.storyboard(board, clips: Array(q.clips.dropFirst(index)))
    if !cues.isEmpty { q.soundDraft = (q.soundDraft ?? []) + cues }
    if q.name == "Untitled" { q.name = String(board.title.prefix(72)) }
    q.brief = board.brief
    do { p = try q.checked() } catch {
      self.error = error.localizedDescription
      return
    }
    page = 0
    choose(index)
    inspector = 1
    hideInspector = false
    status =
      "\(board.shots.count) editable shots · \(placeholders) draft stills · \(adjusted) lengths matched to footage · Undo available"
    if !cues.isEmpty {
      openSound()
      status = "Timeline ready · Review \(cues.count) planned sound cues before generation."
    }
  }
}
