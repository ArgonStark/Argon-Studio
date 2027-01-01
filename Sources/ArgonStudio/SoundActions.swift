import AVFoundation
import SwiftUI

extension Studio {
  var cueList: [SoundCue] {
    get { p.soundDraft ?? [] }
    set { p.soundDraft = newValue }
  }
  var musicBeds: [Sound] { p.sounds.filter { $0.role == "Music" } }
  func openSound(captions: [Cue]? = nil) {
    showing = false
    if let captions {
      let spoken = SoundCue.lines(captions, in: p)
      replaceCues(spoken + cueList.filter { $0.kind != .speech })
    }
    if p.allowed.contains("Codex") && keys.contains("Codex") && !test && page != 10 {
      soundModel = "Codex"
    }
    if !test && UserDefaults.standard.string(forKey: "voice.service") == nil
      && voiceOptions.service == .native && voiceOptions.piperReady
      && voiceOptions.modelPath.contains("fa_IR")
      && p.visibleCaptions.contains(where: {
        $0.text.range(of: #"[\u0600-\u06FF]"#, options: .regularExpression) != nil
      })
    {
      voiceOptions.service = .piper
    }
    page = 10
  }
  func replaceCues(_ result: [SoundCue]) {
    var old = cueList
    cueList = result.map { item in
      var n = item
      if let index = old.firstIndex(where: {
        $0.kind == n.kind && $0.shot == n.shot && $0.music == n.music
      }) {
        n.id = old[index].id
        if n.speaker == nil && n.kind == .speech { n.speaker = old[index].speaker }
        old.remove(at: index)
      }
      return n
    }
  }
  func assignLocalNarrators(reset: Bool) {
    var changes = cueList
    var pending = 0
    for i in changes.indices where changes[i].kind == .speech {
      if reset {
        changes[i].speaker = nil
        continue
      }
      if changes[i].speaker != nil { continue }
      guard let choice = LocalNarrator.suggested(changes[i].text) else {
        pending += 1
        changes[i].enabled = false
        continue
      }
      changes[i].speaker = choice
    }
    cueList = changes
    status =
      reset
      ? "All voice lines use the current provider."
      : "Local voices assigned by script · \(pending) ambiguous cues deselected. Review each line before generating."
  }
  func addCue(_ kind: SoundCue.Kind, shot: Int? = nil, text: String = "", provider: Provider? = nil)
  {
    let i = shot ?? selection
    guard p.clips.indices.contains(i) else {
      error = "Add a shot first."
      return
    }
    let c = p.clips[i]
    let title = text.isEmpty ? (kind == .speech ? c.caption : "") : text
    let tag = text.isEmpty ? "Soft tap" : Foley.pick(text)
    var line = SoundCue(kind: kind, shot: c.id, duration: c.seconds, text: title)
    switch kind {
    case .speech:
      if let provider, let service = VoiceService(provider) { voiceOptions.service = service }
    case .effect:
      line.duration = max(0.12, min(c.seconds, Foley.length(tag)))
      line.effect = tag
      line.gain = 0.3
      if provider == .eleven { voiceOptions.externalEffects = true }
    case .music:
      guard let track = musicBeds.first else {
        error = "Import an authorized music file first."
        return
      }
      line.music = track.id
      line.text = track.asset.name
      line.gain = 0.18
      line.duration = p.duration - p.clips.prefix(i).reduce(0) { $0 + $1.seconds }
    }
    cueList.append(line)
    status = "Queued for review · " + line.kind.id
  }
  func listenToFile(_ path: URL) {
    monitorAudio?.pause()
    let item = AVPlayer(url: path)
    monitorAudio = item
    item.play()
  }
  func listenToEffect(_ name: String) {
    startJob("Preparing local effect") { r in
      let folder = try tempDir()
      defer { try? fm.removeItem(at: folder) }
      let file = folder.appendingPathComponent("Example.wav")
      let span = Foley.length(name)
      let raw = try await Task.detached { try Runner.effect(name, seconds: span) }.value
      try raw.data.write(to: file)
      self.monitorAudio?.pause()
      let player = AVPlayer(url: file)
      self.monitorAudio = player
      player.volume = 0.48
      player.play()
      try await Task.sleep(nanoseconds: UInt64((span + 0.45) * 1e9))
      player.pause()
      self.status = "Local effect · " + name
    }
  }
  func fetchVoices() {
    startJob("Loading public speech models") { _ in
      self.voiceDirectory = try await VoiceCatalogItem.fetch()
      self.status = "\(self.voiceDirectory.count) speech models · OpenRouter"
    }
  }
  func planAudio() {
    guard !p.clips.isEmpty else {
      error = "Build a timeline first."
      return
    }
    let prompt = p.soundNotes ?? ""
    let copy = p
    let vc = planVoice
    let fx = planEffects
    let music = planMusic
    guard let a = directorModels.first(where: { $0.id == soundModel }) else {
      var plan = SoundCue.local(copy, notes: prompt, voice: vc, effects: fx, includeMusic: music)
      if !voiceOptions.externalEffects { plan = SoundCue.continuous(plan, in: copy) }
      guard !plan.isEmpty else {
        status = "No sound cues. Add captions, enable effects or choose a track."
        return
      }
      replaceCues(plan)
      status = "Review \(plan.count) cues · No external requests"
      return
    }
    guard keys.contains(a.id), p.allowed.contains(a.id) else {
      providerChoice = a
      page = 2
      status = "Connect and enable your director first."
      return
    }
    let fee = a == .codexCLI ? 0 : estimate
    guard fee.isFinite, fee > 0 || a == .codexCLI, fee + p.spend <= p.budget else {
      error = "Enter a planning estimate within your project budget."
      return
    }
    let text = SoundCue.prompt(copy, request: prompt, voice: vc, effects: fx, music: music)
    let options = config(a)
    let alert = NSAlert()
    alert.messageText = "Request a sound plan from " + a.id + "?"
    alert.informativeText =
      "Send direction, captions, shot timing, transitions and audio presence"
      + (music ? " plus the names of your imported tracks" : "")
      + ". This step creates a reviewable draft. It sends no media. "
      + (a == .codexCLI ? "Account limits apply." : "Estimated charge $" + number(fee))
      + (a == .custom ? "\n" + options.endpoint : "")
    alert.addButton(withTitle: "Request plan")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    startJob("Planning voice and effects") { r in
      let answer: String
      if a == .codexCLI {
        answer = try await Task.detached {
          try r.appServer(.turn, prompt: text, model: options.model).reply
        }.value
      } else {
        let api = Client(provider: a, config: options, key: try Vault.get(self.keyID(a)))
        answer = try await self.metered(api, "Plan sound", estimate: fee, characters: text.count) {
          client in
          try await client.chat(text)
        }
      }
      try Task.checkCancellation()
      self.history.add(copy.name + " · Sound", text, answer)
      var plan = try SoundCue.parse(answer, p: copy, voice: vc, effects: fx, music: music)
      guard !plan.isEmpty else {
        throw Failure("The director requested silence. Your earlier plan was retained.")
      }
      if !self.voiceOptions.externalEffects { plan = SoundCue.continuous(plan, in: copy) }
      self.replaceCues(plan)
      self.status = "Review the \(plan.count) planned cues. No sound providers have been called."
    }
  }
  func placedSound(_ cue: SoundCue) -> Sound? {
    p.sounds.first { cue.kind == .music ? $0.id == cue.music : $0.generatedCue == cue.id }
  }
  func applyMixChanges() {
    var q = p
    do {
      for line in cueList where line.enabled {
        if line.kind == .music {
          try q.applySound(line, produced: nil)
          continue
        }
        guard let offset = line.start(p),
          let i = q.sounds.firstIndex(where: { $0.generatedCue == line.id })
        else { continue }
        q.sounds[i].offset = offset
        q.sounds[i].gain = line.gain
        if line.kind == .effect { q.sounds[i].playFor = line.duration }
      }
      p = try q.checked()
      status = "Updated mix and positions without generating new audio"
    } catch { self.error = error.localizedDescription }
  }
  func renderSounds(_ list: [SoundCue]) {
    let v = voiceOptions
    do {
      let fee = try v.review(list, in: p, connected: keys)
      let services = Set(list.compactMap { v.target($0) })
      let usesVoice = list.contains { $0.kind == .speech }
      let usesFX = list.contains { $0.kind == .effect }
      if services.contains(.router),
        let model = voiceDirectory.first(where: { $0.id == v.routerModel }),
        let limit = model.limit,
        list.contains(where: { v.target($0) == .router && $0.text.count > limit })
      {
        throw Failure("Shorten voice lines to the model limit of \(limit) characters.")
      }
      var note = [String]()
      var groups = [VoiceService: [Int]]()
      for (i, line) in list.enumerated() where line.kind == .speech {
        groups[v.resolved(line).service, default: []].append(i + 1)
      }
      for source in VoiceService.allCases {
        guard let indices = groups[source] else { continue }
        var chosen = v
        chosen.service = source
        var name = source.id + " · " + chosen.voiceLabel
        if let service = source.provider, [Provider.eleven, .fish].contains(service) {
          let cfg = config(service)
          name =
            service.id + " · " + cfg.model + " · " + (cfg.voice.isEmpty ? "Default" : cfg.voice)
        }
        let lines =
          indices.prefix(18).map(String.init).joined(separator: ", ")
          + (indices.count > 18 ? "…" : "")
        note.append(
          "\(indices.count) voice cues · " + name
            + (groups.count > 1 ? "\nSelected positions · " + lines : ""))
      }
      if usesFX {
        note.append(v.externalEffects ? "Effects · ElevenLabs" : "Effects · Rust on this Mac")
      }
      if !services.isEmpty {
        note.append(
          "Send the reviewed voice lines or effect descriptions to the services above. Estimated total $"
            + number(fee)
            + ". Actual prices can vary. Each submitted request is recorded even if it fails.")
      } else {
        note.append("On this Mac · no provider keys or service charges.")
      }
      if usesVoice {
        note.append(
          "Use authorized voices. Review words, pronunciation and usage terms. Disclose synthetic narration to viewers."
        )
      }
      let old = list.filter { $0.kind != .music && placedSound($0) != nil }.count
      if old > 0 {
        note.append(
          "Replace \(old) generated clips. The original media will remain in the project.")
      }
      let ask = NSAlert()
      ask.messageText = "Place \(list.count) sound cues?"
      ask.informativeText = note.joined(separator: "\n\n")
      ask.addButton(withTitle: services.isEmpty ? "Place on timeline" : "Generate and place")
      ask.addButton(withTitle: "Cancel")
      guard ask.runModal() == .alertFirstButtonReturn else { return }
      var requests = [Provider: Client]()
      for provider in services {
        requests[provider] = Client(
          provider: provider, config: config(provider), key: try Vault.get(keyID(provider)))
      }
      if !test { v.save() }
      submitSounds(list, options: v, requests: requests)
    } catch { self.error = error.localizedDescription }
  }
  func submitSounds(_ list: [SoundCue], options v: VoiceOptions, requests: [Provider: Client]) {
    let folder = generated
    startJob("Preparing audio") { runner in
      for (idx, cue) in list.enumerated() {
        try Task.checkCancellation()
        self.status = "Sound \(idx+1) of \(list.count) · " + cue.kind.id
        self.log(self.status)
        var produced: Sound?
        if cue.kind != .music {
          let file: AudioFile?
          if let service = v.target(cue) {
            guard let api = requests[service], self.p.allowed.contains(service.id),
              self.keys.contains(service.id), v.cost(cue) > 0,
              self.p.spend + v.cost(cue) <= self.p.budget + 0.000001
            else {
              throw Failure("Check project access and remaining budget.")
            }
            file = try await self.metered(
              api, cue.kind.id, estimate: v.cost(cue), characters: cue.text.count
            ) { client in
              try await client.produceSound(cue, options: v)
            }
          } else {
            file = nil
          }
          try Task.checkCancellation()
          produced = try await Task.detached {
            try runner.prepareSound(cue, options: v, file: file, folder: folder)
          }.value
        }
        try Task.checkCancellation()
        var q = self.p
        try q.applySound(cue, produced: produced)
        self.p = try q.checked()
        try self.flush()
      }
      self.status =
        "Placed \(list.count) sound cues · \(self.p.soundWarnings.count) mix notes · Undo available"
    }
  }
}
