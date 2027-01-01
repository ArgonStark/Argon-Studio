import ArgonCore
import Foundation

struct SystemVoice: Identifiable, Equatable {
  let name, locale: String
  var id: String { name }
  var label: String { name + " · " + locale }
  static func installed() -> [Self] {
    guard let list = try? Runner().exec("/usr/bin/say", ["-v", "?"], limit: 15) else { return [] }
    var seen = Set<String>()
    return String(decoding: list, as: UTF8.self).components(separatedBy: .newlines).compactMap {
      entry in
      let parts = entry.prefix(while: { $0 != "#" }).split(whereSeparator: \.isWhitespace)
      guard let language = parts.last, parts.count > 1, language.contains("_") else { return nil }
      let name = parts.dropLast().joined(separator: " ")
      guard !name.isEmpty, seen.insert(name).inserted else { return nil }
      return Self(name: name, locale: String(language))
    }
  }
}
extension Runner {
  static func effect(_ name: String, seconds: Double, seed: UInt32 = 7892) throws -> AudioFile {
    guard let index = Foley.names.firstIndex(of: name), (0.12...30).contains(seconds) else {
      throw Failure("Choose an effect between 0.12 and 30 seconds.")
    }
    let n = Int((seconds * 48000).rounded())
    var samples = [Int16](repeating: 0, count: n)
    guard argon_foley(UInt32(index), seed, &samples, n) == 0 else {
      throw Failure("Could not render effect.")
    }
    return try AudioFile.wave(samples.withUnsafeBytes { Data($0) }, rate: 48000)
  }
  func localVoice(_ script: String, to url: URL, options v: VoiceOptions) throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let text = dir.appendingPathComponent("Line.txt")
    let line = script.components(separatedBy: .newlines).joined(separator: " ")
      .replacingOccurrences(of: "[[", with: "").replacingOccurrences(of: "]]", with: "")
    guard !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, line.count <= 4200 else {
      throw Failure("Add a short, non-empty voice line.")
    }
    try line.write(to: text, atomically: true, encoding: .utf8)
    if v.service == .native {
      guard !v.macVoice.hasPrefix("-"), (80...320).contains(v.rate) else {
        throw Failure("Check voice and speed.")
      }
      try exec(
        "/usr/bin/say", ["-v", v.macVoice, "-r", String(v.rate), "-f", text.path, "-o", url.path],
        dir: dir, limit: 90)
    } else if v.service == .piper && v.piperReady {
      try exec(v.piper, ["-m", v.modelPath, "-i", text.path, "-f", url.path], dir: dir, limit: 180)
    } else {
      throw Failure("Choose a local voice and a trusted speech engine.")
    }
  }
  func prepareSound(_ cue: SoundCue, options: VoiceOptions, file: AudioFile? = nil, folder: URL)
    throws -> Sound
  {
    let v = options.resolved(cue)
    guard cue.valid, cue.kind != .music, file == nil || cue.speaker == nil else {
      throw Failure("Review the cue.")
    }
    try makeDir(folder)
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let target = folder.appendingPathComponent(
      (cue.kind == .speech ? "Narration" : "Effect") + "-" + UUID().uuidString + ".wav")
    let raw: URL
    let source: String
    if let remote = file {
      guard ["wav", "mp3"].contains(remote.ext), remote.data.count > 32,
        remote.data.count <= 80_000_000
      else { throw Failure("The provider returned an unusable audio file.") }
      raw = dir.appendingPathComponent("Provider." + remote.ext)
      try remote.data.write(to: raw, options: .atomic)
      source =
        cue.kind == .speech ? v.service.id + " · " + v.voiceLabel : "ElevenLabs · " + cue.effect
    } else if cue.kind == .speech {
      raw = dir.appendingPathComponent(v.service == .native ? "Speech.aiff" : "Speech.wav")
      try localVoice(cue.text, to: raw, options: v)
      source = v.service.id + " · " + v.voiceLabel
    } else {
      raw = dir.appendingPathComponent("Effect.wav")
      let bytes = try Self.effect(
        cue.effect, seconds: cue.duration, seed: UInt32(cue.id.uuid.0) << 8 | UInt32(cue.id.uuid.1))
      try bytes.data.write(to: raw)
      source = "Argon Studio · " + cue.effect
    }
    let stream: Asset
    do { stream = try probe(raw) } catch is CancellationError { throw CancellationError() } catch {
      if cue.kind == .speech && file == nil && v.service == .native {
        throw Failure(
          "Mac speech did not produce playable audio. Check the installed voice and access to the macOS speech service, or use Piper."
        )
      }
      throw error
    }
    guard stream.audio, stream.kind == "audio", stream.length <= 1800 else {
      throw Failure("Expected an audio clip of at most 30 minutes.")
    }
    let maxSpan = cue.kind == .effect ? min(stream.length, cue.duration) : stream.length
    var filters = ["aresample=48000"]
    if cue.kind == .speech {
      let speed = stream.length / cue.duration
      if v.fit && speed > 1.005 && speed <= 1.25 { filters.append("atempo=" + exact(speed)) }
      if stream.length >= 0.5 {
        filters += ["highpass=f=65", "loudnorm=I=-17:TP=-2:LRA=9", "aresample=48000"]
      }
    }
    try exec(
      ff,
      [
        "-v", "error", "-nostdin", "-protocol_whitelist", "file,pipe", "-i", raw.path, "-vn", "-t",
        exact(maxSpan), "-af", filters.joined(separator: ","), "-ar", "48000", "-ac", "1", "-c:a",
        "pcm_s16le", target.path,
      ])
    let asset = try probe(target)
    let (wave, beats, bpm) = try analyze(asset)
    guard (wave.max() ?? 0) > 0.001 else { throw Failure("Generated clip is silent.") }
    let ease = min(asset.length / 4, cue.kind == .speech ? 0.008 : cue.duration < 1 ? 0.012 : 0.12)
    return Sound(
      asset: asset, role: cue.kind.rawValue, gain: cue.gain,
      license: cue.kind == .effect && file == nil
        ? "Original non-musical effect · Argon Studio"
        : "Synthetic audio · " + source + " · check voice and distribution terms",
      voiceLine: cue.voiceLine, generatedCue: cue.id, soundSource: source, fadeIn: ease,
      fadeOut: ease,
      transcript: cue.text, peaks: wave, beats: beats, bpm: bpm)
  }
}
extension Project {
  mutating func applySound(_ line: SoundCue, produced: Sound?) throws {
    guard line.canUse(in: self), let offset = line.start(self) else {
      throw Failure("The timeline changed. Check the cue.")
    }
    if line.kind == .music {
      guard let i = sounds.firstIndex(where: { $0.id == line.music && $0.role == "Music" }) else {
        throw Failure("Import music first.")
      }
      sounds[i].offset = offset
      sounds[i].gain = line.gain
      sounds[i].playFor = line.duration
      sounds[i].fadeIn = min(0.12, line.duration / 2)
      sounds[i].fadeOut = min(0.55, line.duration / 2)
      return
    }
    guard var layer = produced, layer.asset.audio, layer.asset.kind == "audio",
      layer.generatedCue == line.id
    else { throw Failure("Check generated media before placing.") }
    layer.offset = offset
    sounds.removeAll { $0.generatedCue == line.id }
    if !media.contains(where: { $0.id == layer.asset.id }) { media.append(layer.asset) }
    sounds.append(layer)
  }
  var soundWarnings: [String] {
    var alerts = [String]()
    let voices = sounds.filter { $0.role == "Voice" && $0.gain > 0 }.sorted {
      $0.offset < $1.offset
    }
    var end = 0.0
    for v in voices {
      if v.offset < end - 0.045 { alerts.append("Voices overlap at " + clock(v.offset, true)) }
      if v.offset + v.length > duration + 0.05 {
        alerts.append("Voice runs past picture at " + clock(v.offset, true))
      }
      if let c = soundDraft?.first(where: { $0.id == v.generatedCue }), v.length > c.duration + 0.08
      {
        alerts.append("Speech exceeds its slot at " + clock(v.offset, true))
      }
      end = max(end, v.offset + v.length)
    }
    let starts = MediaCore.offsets(clips.map(\.seconds))
    if clips.enumerated().contains(where: { idx, c in
      c.asset.audio && c.gain > 0
        && voices.contains(where: { v in
          v.offset < starts[idx + 1] && v.offset + v.length > starts[idx]
        })
    }) {
      alerts.append("Source audio and narration play together. Check dialogue in the mixer.")
    }
    if let draft = soundDraft {
      let index = Dictionary(uniqueKeysWithValues: draft.map { ($0.id, $0) })
      if sounds.contains(where: { s in
        guard let key = s.generatedCue, let cue = index[key] else { return false }
        return abs((cue.start(self) ?? -30) - s.offset) > 0.04
      }) {
        alerts.append("The cut moved. Realign the generated clips to their shot markers.")
      }
    }
    return alerts
  }
  mutating func realignSound() { alignGeneratedSound() }
}
