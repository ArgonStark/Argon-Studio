import Foundation

@main struct SoundCheck {
  static func main() async throws {
    setbuf(__stdoutp, nil)
    let root = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("work")
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let r = Runner()
    var p = Project.demo()
    let voice = SoundCue.lines(p.visibleCaptions, in: p)
    precondition(voice.count == p.clips.count)
    var settings = VoiceOptions()
    var remote = settings
    remote.service = .router
    precondition((try? remote.review(voice, in: p, connected: ["OpenRouter"])) == nil)
    p.allowed = ["OpenRouter"]
    remote.price = 0.03
    let cost = try remote.review(voice, in: p, connected: ["OpenRouter"])
    precondition(abs(cost - 0.03 * Double(voice.count)) < 0.0001)
    precondition(LocalNarrator.suggested("رضایت داری؟") == .piper)
    precondition(LocalNarrator.suggested("I'd like a coffee.") == .mac)
    precondition(LocalNarrator.suggested("مثال English") == nil)
    precondition(LocalNarrator.suggested("۱۲۳") == nil && LocalNarrator.suggested("餃子") == nil)
    var local = voice[0]
    local.speaker = .mac
    let retained = try JSONDecoder().decode(SoundCue.self, from: JSONEncoder().encode(local))
    precondition(retained == local && remote.target(local) == nil && remote.cost(local) == 0)
    let localCost = try remote.review([local], in: p, connected: [])
    let splitCost = try remote.review([local, voice[1]], in: p, connected: ["OpenRouter"])
    precondition(localCost == 0 && splitCost == 0.03 && remote.resolved(local).service == .native)
    local.speaker = .piper
    precondition(remote.target(local) == nil && remote.resolved(local).service == .piper)
    precondition((try? remote.review([local], in: p, connected: ["OpenRouter"])) == nil)
    local.kind = .effect
    precondition(!local.valid)
    remote.price = 60
    precondition((try? remote.review(voice, in: p, connected: ["OpenRouter"])) == nil)
    let example =
      #"{"cues":[{"kind":"Effect","shot":1,"delay":0.05,"duration":0.4,"effect":"Wind","text":"storm"},{"kind":"Voice","shot":2,"delay":0.2,"duration":2.7,"text":"Look up."}]}"#
    precondition(
      (try? SoundCue.parse(example, p: p, voice: false, effects: true, music: false)) == nil)
    let plan = try SoundCue.parse(example, p: p, voice: true, effects: true, music: false)
    precondition(plan[1].start(p) == 3.2)
    precondition(
      (try? SoundCue.parse(
        example.replacingOccurrences(of: "Wind", with: "unlisted"), p: p, voice: true,
        effects: true, music: false)) == nil)
    precondition(
      SoundCue.local(p, notes: "بدون صدا", voice: true, effects: true, includeMusic: true).isEmpty)
    let layer = try r.prepareSound(plan[0], options: settings, folder: dir)
    try p.applySound(plan[0], produced: layer)
    try p.applySound(plan[0], produced: layer)
    precondition(p.sounds.count == 1 && !p.sounds[0].peaks.isEmpty)
    p.soundDraft = plan
    p.clips.swapAt(0, 1)
    precondition(!p.soundWarnings.isEmpty)
    p.realignSound()
    precondition(p.soundWarnings.isEmpty && abs(p.sounds[0].offset - 3.05) < 0.001)
    var track = layer
    track.id = UUID()
    track.role = "Music"
    track.generatedCue = nil
    p.sounds.append(track)
    let trackCue = SoundCue(
      kind: .music, shot: p.clips[0].id, delay: 0.23, duration: 0.25, gain: 0.18, music: track.id)
    try p.applySound(trackCue, produced: nil)
    precondition(
      p.sounds.count == 2 && p.sounds.last?.length == 0.25 && p.sounds.last?.gain == 0.18)
    for tag in Foley.names {
      let audio = try Runner.effect(tag, seconds: 0.5)
      precondition(audio.data.count == 48044)
    }
    var stream = SpeechStream()
    let more = try stream.receive(
      Data(#"{"type":"response.output_audio.delta","delta":"AQIDBA=="}"#.utf8))
    let done = try stream.receive(
      Data(#"{"type":"response.done","response":{"status":"completed"}}"#.utf8))
    precondition(more == nil && done?.data.count == 48)
    precondition((try? stream.receive(Data(#"{"type":"error"}"#.utf8))) == nil)
    print(
      "Voice planning, access and cost limits, music placement, 12 local effects, offsets and Realtime chunks OK"
    )
    let original = Asset(
      path: dir.appendingPathComponent("recording.mp4").path, kind: "video", length: 36, audio: true
    )
    p.media.append(original)
    for kind in ContentKind.allCases where kind != .translate {
      let brief = ContentBrief(
        kind: kind, subject: "Demo", facts: "Open the editor\nSelect the shot\nPress play",
        closing: "Try it")
      let board = try brief.board(p)
      precondition(board.valid && board.shots[1].inPoint == board.shots[0].seconds)
      if kind.screen { precondition(board.shots.allSatisfy { $0.camera == "Still" }) }
      p.episode = brief
      let next = p.nextEpisode("Next")
      precondition(
        next.allowed.isEmpty && next.spend == 0 && next.clips.isEmpty && next.episode?.facts == ""
          && next.episode?.kind == kind)
    }
    print("Project briefs, sequential use of source clips and clean episode copies OK")
    let noteFile = dir.appendingPathComponent("Demo.md")
    let notes = """
      ---
      hidden: 1
      ---
      # Version 2
      - Added **weekly view**
      ~~~swift
      ignored
      ~~~
      <!-- editorial comment -->
      - api_key = example
      - Sign in with example@invalid.test
      1. گزارش‌ها را باز کنید.
      """
    try notes.write(to: noteFile, atomically: true, encoding: .utf8)
    let doc = try BriefDocument(url: noteFile)
    precondition(doc.rows.map(\.id) == [4, 5, 12] && doc.rows[0].heading)
    let excerpt = doc.excerpt([12, 5])
    precondition(excerpt == "Added weekly view\nگزارش‌ها را باز کنید.")
    var scoped = Project()
    scoped.media = [original, Asset(path: "/demo/other.mov", kind: "video", length: 9)]
    scoped.episode = ContentBrief(
      kind: .release, subject: "Update", facts: excerpt, sources: [original.id])
    let request = Storyboard.prompt("summary", scoped, requestFootage: false)
    precondition(!request.contains("recording.mp4") && !request.contains("other.mov"))
    scoped.episode?.includeFilenames = true
    let named = Storyboard.prompt("summary", scoped, requestFootage: false)
    precondition(named.contains("recording.mp4") && !named.contains("other.mov"))
    let restricted = Storyboard.local(excerpt, project: scoped)
    precondition(
      restricted.shots.count == 2 && restricted.shots.allSatisfy { $0.assetID == original.id })
    print("Source notes, selection order, private filenames and director scoping OK")
    let args = CommandLine.arguments
    if args.contains("--mac-voice") {
      let m = try r.prepareSound(voice[0], options: settings, folder: dir)
      precondition(m.asset.length > 0.15 && !m.peaks.isEmpty)
      print("Mac voice generation and analysis OK", m.asset.length)
    }
    if args.contains("--directory") {
      let found = try await VoiceCatalogItem.fetch()
      guard let chosen = found.first(where: { $0.id == "elevenlabs/eleven-v3" }),
        chosen.voices.contains("george")
      else { throw Failure("Review the current voice catalog.") }
      print(
        "Live public OpenRouter catalog", found.count, "models", chosen.voices.count,
        "voices in the example")
    }
    if args.contains("--voice-demo") {
      var film = try Project.loadFile(
        root.appendingPathComponent("live-film/Daylight/Project.argon")
      ).0
      let output = root.appendingPathComponent("sound-check")
      let dataDir = output.appendingPathComponent("Generated")
      settings.service = .piper
      settings.piper =
        ProcessInfo.processInfo.environment["ARGON_PIPER"]
        ?? root.appendingPathComponent("piper-qa/bin/piper").path
      settings.modelPath =
        ProcessInfo.processInfo.environment["ARGON_VOICE"]
        ?? root.appendingPathComponent("piper-voices/fa_IR-amir-medium.onnx").path
      let instruction =
        "Read each shot caption exactly in Persian once, starting 0.18 seconds into its own shot, at gain 1.0, using a 3.7 s slot. Use one very subtle stylized Wind effect per shot lasting four seconds at gain 0.09. No songs."
      var cues = SoundCue.local(
        film, notes: instruction, voice: true, effects: true, includeMusic: false)
      for i in cues.indices {
        if cues[i].kind == .speech {
          cues[i].delay = 0.18
          cues[i].duration = 3.7
        } else {
          cues[i].gain = 0.09
        }
      }
      let saved = output.appendingPathComponent("Cues.json")
      if args.contains("--codex") || args.contains("--reuse") {
        if args.contains("--codex") {
          let prompt = SoundCue.prompt(
            film, request: instruction, voice: true, effects: true, music: false)
          let response = try r.appServer(.turn, prompt: prompt)
          try response.reply.write(to: saved, atomically: true, encoding: .utf8)
        }
        cues = try SoundCue.parse(
          String(contentsOf: saved, encoding: .utf8), p: film, voice: true, effects: true,
          music: false)
        guard cues.count == 6,
          cues.filter({ $0.kind == .speech }).map(\.text).sorted()
            == film.clips.map(\.caption).sorted(),
          cues.filter({ $0.kind == .effect }).allSatisfy({ $0.effect == "Wind" && $0.gain <= 0.15 })
        else { throw Failure("Check the proposed speech and effects before rendering.") }
        print("Codex directed the exact captions and timed effects")
      }
      cues = SoundCue.continuous(cues, in: film)
      precondition(cues.count == 4 && cues.first(where: { $0.kind == .effect })?.duration == 12)
      for i in cues.indices {
        if cues[i].kind == .effect { cues[i].gain = 0.037 }
        if cues[i].kind == .speech {
          cues[i].text = cues[i].text.replacingOccurrences(of: "دورش", with: "دورِش")
        }
      }
      film.soundDraft = cues
      film.soundNotes = instruction
      _ = try settings.review(cues, in: film, connected: [])
      for cue in cues {
        let sound = try r.prepareSound(cue, options: settings, folder: dataDir)
        try film.applySound(cue, produced: sound)
        print(sound.soundSource ?? "", sound.asset.length, cue.start(film)!)
      }
      let movie = output.appendingPathComponent("Daylight-Voiced.mp4")
      guard film.soundWarnings.isEmpty else {
        throw Failure(film.soundWarnings.joined(separator: " · "))
      }
      try r.render(film.checked(), to: movie, edge: 1080)
      let info = try r.probe(movie)
      precondition(info.audio && abs(info.length - 12) < 0.05)
      let project = output.appendingPathComponent("Daylight-Voiced-" + UUID().uuidString)
      try film.package(at: project)
      try film.srt().write(
        to: project.appendingPathComponent("Captions.srt"), atomically: true, encoding: .utf8)
      try project.path.write(
        to: output.appendingPathComponent("LastFolder.txt"), atomically: true, encoding: .utf8)
      print("Narrated movie, audio tracks and portable project OK")
    }
  }
}
