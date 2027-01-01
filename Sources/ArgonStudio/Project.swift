import AppKit
import Foundation

let fm = FileManager.default
let resources = Bundle.main.resourceURL!
let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
  .appendingPathComponent("Argon Studio")
enum LocalTool: String, CaseIterable, Identifiable {
  case ffmpeg = "FFmpeg"
  case probe = "FFprobe"
  case codex = "Codex"
  case blender = "Blender"
  case node = "Node.js"
  case chrome = "Chrome"
  var id: String { rawValue }
  var key: String { "tools.path." + rawValue }
  var defaultPaths: [String] {
    let bins = ["/opt/homebrew/bin/", "/usr/local/bin/", "/usr/bin/"]
    switch self {
    case .ffmpeg: return bins.map { $0 + "ffmpeg" }
    case .probe:
      return [
        URL(fileURLWithPath: ff).deletingLastPathComponent().appendingPathComponent("ffprobe").path
      ] + bins.map { $0 + "ffprobe" }
    case .codex: return codexPaths
    case .blender:
      return ["/Applications/Blender.app/Contents/MacOS/Blender"] + bins.map { $0 + "blender" }
    case .node:
      let base = fm.homeDirectoryForCurrentUser.appendingPathComponent(".nvm/versions/node")
      let known = (try? fm.contentsOfDirectory(atPath: base.path)) ?? []
      return bins.map { $0 + "node" }
        + known.sorted { $0.localizedStandardCompare($1) == .orderedDescending }.map {
          base.appendingPathComponent($0 + "/bin/node").path
        }
    case .chrome:
      return [
        "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
        "/Applications/Chromium.app/Contents/MacOS/Chromium",
      ]
    }
  }
  var custom: String? { UserDefaults.standard.string(forKey: key) }
  var path: String { custom ?? defaultPaths.first(where: Self.usable) ?? defaultPaths[0] }
  static func usable(_ path: String) -> Bool {
    var dir: ObjCBool = false
    return path.hasPrefix("/") && fm.fileExists(atPath: path, isDirectory: &dir) && !dir.boolValue
      && fm.isExecutableFile(atPath: path)
  }
  var detected: String? {
    let p = path
    return Self.usable(p) ? p : nil
  }
}
var ff: String { LocalTool.ffmpeg.path }
var ffprobe: String { LocalTool.probe.path }
var blender: String { LocalTool.blender.path }
let codexPaths = [
  "/Applications/Codex.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
  "/opt/homebrew/bin/codex", "/usr/local/bin/codex",
]
var codex: String? { LocalTool.codex.detected }
struct Failure: LocalizedError {
  var errorDescription: String?
  init(_ text: String) { errorDescription = text }
}
func makeDir(_ url: URL) throws {
  try fm.createDirectory(at: url, withIntermediateDirectories: true)
}
func tempDir() throws -> URL {
  let u = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try makeDir(u)
  return u
}
func write<T: Encodable>(_ item: T, to url: URL) throws {
  let enc = JSONEncoder()
  enc.outputFormatting = [.prettyPrinted, .sortedKeys]
  try enc.encode(item).write(to: url, options: .atomic)
}
let grades =
  [
    "Original", "Solar dusk", "Glacial blue", "Lunar silver", "Archive 70", "Borealis",
    "Stellar bloom", "Amber glass",
  ] + paletteGrades.map(\.title)
let paletteGrades: [Resource] = {
  let url = resources.appendingPathComponent("Library.json")
  guard let bytes = try? Data(contentsOf: url),
    let cards = try? JSONDecoder().decode([Resource].self, from: bytes)
  else { return [] }
  return cards.filter { $0.category == "Color grades" && $0.colors.count == 5 }
}()
let motions = [
  "Still", "Push in", "Pull out", "Pan left", "Pan right", "Rise", "Tilt down", "Quick punch",
  "Drift", "Arc pan", "Handheld", "Ease in", "Ease out", "Slow push", "Follow left",
]
let cutFilters = [
  "Wipe": "wipeleft", "Slide": "slideleft", "Dissolve": "fade", "Iris reveal": "circleopen",
  "Whip": "smoothleft", "Page": "coverleft", "Mirror": "hlslice", "Diagonal": "diagtl",
  "Blur": "hblur", "Pixel": "pixelize", "Slide up": "slideup", "Dip to black": "fadeblack",
  "Center reveal": "vertopen", "Push right": "smoothright", "Zoom": "zoomin",
]
let cuts =
  ["Cut", "Fade", "White flash", "Wipe", "Slide", "Dissolve"]
  + cutFilters.keys.filter { !["Wipe", "Slide", "Dissolve"].contains($0) }.sorted()
let ratios = ["16:9", "9:16", "1:1", "4:5"]
let categories = [
  "Editing styles", "Art styles", "Motion", "Color grades", "Typography", "Hooks", "Sound design",
  "Music", "Video formats", "Platform rules", "Trends", "Animation", "Motion graphics",
  "Characters", "Environments", "Cinematography", "Camera movement", "Lighting", "Caption styles",
  "Transitions", "Visual effects", "Storytelling", "Composition", "Visual references",
  "Pattern interrupts",
]
let imageTypes = ["png", "jpg", "jpeg", "heic", "webp", "tif", "tiff", "bmp", "avif"]
let demoNames = ["Visor", "Lunar peaks", "Ice canyon", "Liftoff", "Aurora", "Nebula", "Eclipse"]
struct MediaCredit: Codable, Equatable {
  var title, author, platform, source, license, licenseURL, modifications: String
  var line: String {
    [title, author, platform, source, license, licenseURL, modifications].filter { !$0.isEmpty }
      .joined(separator: "\n")
  }
}
struct Asset: Identifiable, Codable, Equatable {
  var id = UUID()
  var path: String
  var kind: String
  var length: Double
  var audio = false
  var credit: MediaCredit?
  var animation: MotionRecipe?
  var drawing: DrawingRecipe?
  var displayAspect: Double?
  var bundled: Bool {
    path.range(
      of: #"^(sample:[0-6]|plate:[a-z0-9-]{1,90}|preview:[a-zA-Z0-9_-]{1,128})$"#,
      options: .regularExpression) != nil
  }
  var url: URL {
    if bundled {
      if path.hasPrefix("sample:") {
        return resources.appendingPathComponent(String(path.dropFirst(7)) + ".png")
      }
      if path.hasPrefix("plate:") {
        return resources.appendingPathComponent("Stills/" + String(path.dropFirst(6)) + ".jpg")
      }
      if path.hasPrefix("preview:") {
        return resources.appendingPathComponent("Previews/" + String(path.dropFirst(8)) + ".mp4")
      }
    }
    return URL(fileURLWithPath: path)
  }
  var name: String {
    if let credit { return credit.title }
    if let drawing { return drawing.name }
    if let animation { return animation.name }
    if path.hasPrefix("sample:"), let n = Int(path.dropFirst(7)), demoNames.indices.contains(n) {
      return demoNames[n]
    }
    return url.lastPathComponent
  }
}
let rates = [24, 25, 30, 50, 60]
let effects = [
  "Clean", "Bloom", "Film dust", "Haze", "Focus blur", "Vignette", "Chromatic offset", "Negative",
  "Pixelate", "Posterize", "Freeze cadence",
]
struct Adjustment: Codable, Equatable {
  var secondary = "Original", blend = 0.0
  var brightness = 0.0, contrast = 1.0, saturation = 1.0
  var focusX = 0.5, focusY = 0.5, zoom = 1.0
  var mirrored = false, quarterTurns = 0
  var effect = "Clean"
  var valid: Bool {
    [focusX, focusY, blend].allSatisfy { (0...1).contains($0) } && (1...4).contains(zoom)
      && (-0.5...0.5).contains(brightness) && (0...2).contains(contrast)
      && (0...3).contains(saturation) && (0...3).contains(quarterTurns) && effects.contains(effect)
  }
}
struct ScreenDetail: Equatable, Codable {
  var heading = ""
  var brand = ""
  var accent = "83F0C6"
  var x = 0.5, y = 0.5
  var magnification = 2.8
  var outline = true
  var valid: Bool {
    heading.count <= 160 && brand.count <= 90 && DrawingRecipe.colorValid(accent)
      && (0...1).contains(x) && (0...1).contains(y) && (1...8).contains(magnification)
  }
}
struct Clip: Identifiable, Codable, Equatable {
  var id = UUID()
  var asset: Asset
  var start = 0.0
  var seconds = 5.0
  var caption = ""
  var grade = "Original"
  var motion = "Still"
  var transition = "Cut"
  var speed = 1.0
  var gain = 1.0
  var adjustment: Adjustment?
  var detail: ScreenDetail?
  var pictureAspect: Double {
    let value = asset.displayAspect ?? 16.0 / 9
    return tone.quarterTurns % 2 == 0 ? value : 1 / value
  }
  var endSpeed: Double?
  var tone: Adjustment {
    get { adjustment ?? Adjustment() }
    set { adjustment = newValue == Adjustment() ? nil : newValue }
  }
  var ramping: Bool { abs((endSpeed ?? speed) - speed) > 0.000001 }
  var meanSpeed: Double { (speed + (endSpeed ?? speed)) / 2 }
  func elapsedSource(_ t: Double) -> Double {
    let rate = (endSpeed ?? speed) - speed
    return t * (speed + 0.5 * rate * t / max(0.00001, seconds))
  }
  func playbackTime(_ sourceTime: Double) -> Double {
    let t = max(0, sourceTime - start)
    let acceleration = ((endSpeed ?? speed) - speed) / max(0.00001, seconds)
    return min(seconds, 2 * t / (speed + sqrt(max(0, speed * speed + 2 * acceleration * t))))
  }
  var maxDuration: Double {
    asset.kind == "image" ? 86399 : max(0.05, (asset.length - start) / meanSpeed)
  }
}
struct Sound: Identifiable, Codable, Equatable {
  var id = UUID()
  var asset: Asset
  var role = "Voice"
  var offset = 0.0
  var gain = 1.0
  var trim = 0.0
  var denoise = false
  var license = ""
  var recording: TrackRecord?
  var musicTerms: TrackTerms?
  var voiceLine: UUID?
  var generatedCue: UUID?
  var soundSource: String?
  var fadeIn: Double?
  var fadeOut: Double?
  var playFor: Double?
  var transcript: String?
  var peaks = [Double]()
  var beats = [Double]()
  var bpm = 0.0
  var length: Double { min(playFor ?? 86400, max(0, asset.length - trim)) }
}
struct CreativeExample: Codable, Equatable {
  var title: String
  var beats: [String]
  var fa: String
}
struct Resource: Codable, Identifiable, Equatable {
  var id, category, title, detail, prompt, url: String
  var colors: [String]
  var example: CreativeExample?
  var previewID: String?
  var demo: CreativeExample {
    example
      ?? CreativeExample(
        title: title, beats: [detail, prompt, "Check the result against your brief."], fa: "")
  }
  func artwork(_ folder: String, _ ext: String) -> URL? {
    let key = previewID ?? id
    guard key.range(of: #"^[A-Za-z0-9_-]{1,128}$"#, options: .regularExpression) != nil else {
      return nil
    }
    let url = resources.appendingPathComponent(folder).appendingPathComponent(key + "." + ext)
    return fm.fileExists(atPath: url.path) ? url : nil
  }
  var poster: URL? { artwork("Posters", "jpg") }
  var movie: URL? { artwork("Previews", "mp4") }
}
struct Metric: Identifiable, Codable, Equatable {
  var id = UUID()
  var label = "", views = 0, shares = 0, seconds = 0.0
}
struct Cue: Identifiable, Codable, Equatable {
  var id = UUID()
  var start: Double, end: Double, text: String
  static func parse(_ text: String) throws -> [Cue] {
    func time(_ field: Substring) throws -> Double {
      let parts = field.replacingOccurrences(of: ",", with: ".").split(separator: ":").compactMap {
        Double($0)
      }
      guard parts.count == 3 else { throw Failure("Invalid SRT timecode.") }
      return parts[0] * 3600 + parts[1] * 60 + parts[2]
    }
    var cues = [Cue]()
    for block in text.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n\n") {
      let lines = block.split(separator: "\n")
      guard let i = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
      let times = lines[i].split(separator: " ")
      guard times.count >= 3 else { throw Failure("Incomplete subtitle timing.") }
      let a = try time(times[0])
      let b = try time(times[2])
      guard a >= 0, a < b, b < 86400 else { throw Failure("Invalid SRT range.") }
      cues.append(Cue(start: a, end: b, text: lines.dropFirst(i + 1).joined(separator: "\n")))
    }
    guard !cues.isEmpty else { throw Failure("No timed subtitles found.") }
    return cues
  }
}
enum TimingCurve: String, Codable, CaseIterable, Identifiable {
  case linear = "Linear"
  case smooth = "Smooth"
  case easeIn = "Ease in"
  case easeOut = "Ease out"
  case hold = "Hold"
  var id: String { rawValue }
  func ease(_ t: Double) -> Double {
    switch self {
    case .linear: return t
    case .smooth: return 0.5 - 0.5 * cos(Double.pi * t)
    case .easeIn: return t * t
    case .easeOut: return t * (2 - t)
    case .hold: return t >= 1 ? 1 : 0
    }
  }
}

struct LayerTransform: Equatable, Codable {
  var zoom = 1.0, angle = 0.0, alpha = 1.0
  var valid: Bool {
    (0.05...2).contains(zoom) && (-720...720).contains(angle) && (0...1).contains(alpha)
  }
}

struct LayerKey: Identifiable, Codable, Equatable {
  var id = UUID()
  var fraction = 0.5, x = 0.5, y = 0.5
  var transform: LayerTransform?
  var style: LayerTransform {
    get { transform ?? LayerTransform() }
    set { transform = newValue == LayerTransform() ? nil : newValue }
  }
}
struct DetailMarker: Equatable, Codable {
  var shot: UUID
  var point: InkPoint
  var delay: Double
  var valid: Bool { point.valid && (0...86400).contains(delay) }
}
struct ArtworkLink: Codable, Equatable, Hashable {
  var character: UUID
  var shot: UUID
}
struct Layer: Identifiable, Codable, Equatable {
  var id = UUID()
  var asset: Asset?
  var text = ""
  var start = 0.0, duration = 2.0, x = 0.5, y = 0.5, endX = 0.5, endY = 0.5, size = 0.35,
    opacity = 1.0
  var visible = true, fade = true
  var marker: DetailMarker?
  var artwork: ArtworkLink?
  var keys: [LayerKey]?
  var smooth: Bool?
  var chroma: Bool?
  var design: String?
  var timeOrigin: Double?
  var originalDuration: Double?
  var startStyle: LayerTransform?
  var endStyle: LayerTransform?
  var curve: TimingCurve?
  var timing: TimingCurve {
    get { curve ?? (smooth == true ? .smooth : .linear) }
    set {
      curve = newValue
      smooth = newValue == .smooth
    }
  }
  var opening: LayerTransform {
    get { startStyle ?? LayerTransform() }
    set { startStyle = newValue == LayerTransform() ? nil : newValue }
  }
  var closing: LayerTransform {
    get { endStyle ?? LayerTransform() }
    set { endStyle = newValue == LayerTransform() ? nil : newValue }
  }
  var allKeys: [LayerKey] {
    [LayerKey(fraction: 0, x: x, y: y, transform: startStyle)]
      + points.sorted { $0.fraction < $1.fraction }
      + [LayerKey(fraction: 1, x: endX, y: endY, transform: endStyle)]
  }
  func key(at value: Double) -> LayerKey {
    let ks = allKeys
    let value = min(1, max(0, value))
    for (a, b) in zip(ks, ks.dropFirst()) where b.fraction >= value {
      let t = timing.ease((value - a.fraction) / max(0.000001, b.fraction - a.fraction))
      func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * t }
      let first = a.style
      let last = b.style
      let style = LayerTransform(
        zoom: mix(first.zoom, last.zoom), angle: mix(first.angle, last.angle),
        alpha: mix(first.alpha, last.alpha))
      return LayerKey(fraction: value, x: mix(a.x, b.x), y: mix(a.y, b.y), transform: style)
    }
    return ks.last!
  }
  var points: [LayerKey] {
    get { keys ?? [] }
    set { keys = newValue.isEmpty ? nil : newValue }
  }
  var validKeys: Bool {
    let nodes = points
    return opening.valid && closing.valid && nodes.count <= 128
      && Set(nodes.map(\.id)).count == nodes.count
      && nodes.allSatisfy { node in
        node.style.valid && (0.001...0.999).contains(node.fraction)
          && [node.x, node.y].allSatisfy { (0...1).contains($0) }
      }
  }
}
struct Preset: Identifiable, Codable, Equatable {
  var id = UUID()
  var title: String, grade: String, motion: String, cut: String, font: String, ratio: String
}
struct Commitment: Codable, Equatable, Identifiable {
  var id = UUID()
  var title = ""
  var due = Date()
  var destination = ""
  var done = false
}
struct CastPose: Codable, Equatable, Identifiable {
  var title: String
  var id: UUID
}
struct Persona: Codable, Equatable, Identifiable {
  var id = UUID()
  var name = "", silhouette = "", wardrobe = "", voice = "", avoid = ""
  var reference: UUID?
  var poses: [CastPose]?
  var references: Set<UUID> {
    Set((poses ?? []).map(\.id) + [reference].compactMap { $0 })
  }
  var direction: String {
    [name, silhouette, wardrobe, voice, avoid.isEmpty ? "" : "Avoid " + avoid].filter {
      !$0.isEmpty
    }.joined(separator: " · ")
  }
}
let phases = ["Idea", "Planning", "Production", "Editing", "Review", "Ready", "Published"]
struct CutVariant: Codable, Equatable, Identifiable {
  var id = UUID()
  var name = "", hook = "", closing = "", cover = ""
  var grade = "Original", camera = "Still"
  var source: UUID?
  var changeLook = false
}

struct Project: Codable, Equatable {
  var episode: ContentBrief?
  var publicationRegion: String?
  var sponsored: Bool?
  var soundDraft: [SoundCue]?
  var soundNotes: String?
  var testCuts: [CutVariant]?
  var variants: [CutVariant] {
    get { testCuts ?? [] }
    set { testCuts = newValue }
  }
  var annotations: [String: String]?
  var phase: String?
  var localizations: [LanguageTrack]?
  var logo: UUID?
  var voiceName: String?
  var brandName: String?
  var schedule: [Commitment]?
  var characters: [Persona]?
  var tasks: [Commitment] {
    get { schedule ?? [] }
    set { schedule = newValue }
  }
  var cast: [Persona] {
    get { characters ?? [] }
    set { characters = newValue }
  }
  var logoAsset: Asset? { media.first { $0.id == logo && $0.kind == "image" } }
  var name = "Untitled"
  var clips = [Clip](), media = [Asset](), sounds = [Sound]()
  var cues = [Cue]()
  var layers = [Layer](), duck = true, hardware = false
  var calendar = "", palette = "", people = "", mood = "", audience = "", destination = "",
    instructions = ""
  var ratio = "16:9", font = "System", subtitleSize = 1.0, position = 0.86
  var burn = true, backdrop = false, fit = false
  var brand = "", brief = "", post = "", favorites = [String](), metrics = [Metric]()
  var captionDesign: String?
  var subtitleX: Double?
  var subtitleWidth: Double?
  var textWidth: Double {
    get { subtitleWidth ?? 0.86 }
    set { subtitleWidth = newValue }
  }
  var textCenter: Double {
    get { max(textWidth / 2, min(1 - textWidth / 2, subtitleX ?? 0.5)) }
    set { subtitleX = newValue }
  }
  var rate: Int?
  var fps: Int {
    get { rate ?? 24 }
    set { rate = newValue }
  }
  var storyboard: Storyboard?
  var shortlist: [TrackRecord]?
  var allowed = [String](), budget = 25.0, charges = [String: Double]()
  var spend: Double { charges.values.reduce(0, +) }
  var duration: Double { clips.reduce(0) { $0 + $1.seconds } }
  var credits: String {
    var items = [String]()
    var used = Set<String>()
    let visuals = clips.map(\.asset) + layers.filter(\.visible).compactMap(\.asset)
    for a in visuals {
      if let c = a.credit, used.insert(c.source + c.title).inserted { items.append(c.line) }
    }
    for sound in sounds {
      if let credit = sound.musicTerms?.attribution, !credit.isEmpty { items.append(credit) }
      if let song = sound.recording {
        items.append(
          [
            song.label, "User-supplied recording", song.platform, song.source,
            "Usage notes · " + (sound.license.isEmpty ? "Review before publishing" : sound.license),
          ].joined(separator: "\n"))
      } else if !sound.license.isEmpty {
        items.append(sound.asset.name + "\n" + sound.license)
      }
    }
    return items.joined(separator: "\n\n")
  }
  var script: String { clips.map { $0.caption }.joined(separator: "\n") }
  static func demo(persian: Bool = false) -> Project {
    var p = Project()
    p.name = "Beyond Earth"
    p.brand = "Cinematic space documentary with reflective narration."
    p.media = [6, 0, 2, 3, 1, 4, 5].map { Asset(path: "sample:\($0)", kind: "image", length: 5) }
    let titles =
      persian
      ? [
        "چشماتو ببند و تصور کن…", "توی آخرین پرواز از زمین،", "اون طرفِ تاریکی، چی منتظرمونه؟",
        "یه دنیای یخ‌زده؟", "یا یه آسمون آشنا؟", "سفر تازه شروع شده.",
      ]
      : [
        "Close your eyes.", "On the last flight from Earth,", "what waits beyond the dark?",
        "A world carved out of ice?", "Or a sky we recognize?", "Our journey has just begun.",
      ]
    for (j, n) in [3, 0, 6, 2, 1, 4].enumerated() {
      p.clips.append(
        Clip(
          asset: p.media.first { $0.path == "sample:\(n)" }!, seconds: [3, 3, 7, 6, 5, 6][j],
          caption: titles[j], motion: j % 2 == 0 ? "Push in" : "Pull out",
          transition: j == 0 ? "Cut" : "Fade"))
    }
    return p
  }
  func checked() throws -> Project {
    guard episode?.valid != false, (publicationRegion?.count ?? 0) < 512,
      soundNotes?.count ?? 0 <= 32000,
      soundDraft?.allSatisfy({ $0.valid }) != false, (soundDraft?.count ?? 0) <= 10000,
      Set((soundDraft ?? []).map(\.id)).count == (soundDraft?.count ?? 0),
      Set(variants.map(\.id)).count == variants.count,
      Set(metrics.map(\.id)).count == metrics.count,
      metrics.allSatisfy({
        $0.views >= 0 && $0.shares >= 0 && $0.seconds >= 0 && $0.seconds.isFinite
      }),
      Set(languages.map(\.id)).count == languages.count, languages.allSatisfy(\.valid),
      Set(tasks.map(\.id)).count == tasks.count, Set(cast.map(\.id)).count == cast.count,
      cast.allSatisfy({ person in
        let variants = person.poses ?? []
        return variants.count <= 1000 && Set(variants.map(\.id)).count == variants.count
          && variants.allSatisfy { !$0.title.isEmpty && $0.title.count <= 200 }
      }),
      tasks.allSatisfy({ abs($0.due.timeIntervalSince1970) < 1e12 }),
      storyboard?.valid != false, ratios.contains(ratio), rates.contains(fps), duration < 86400,
      (0.5...2).contains(subtitleSize),
      (0...1).contains(position), (0.25...0.96).contains(textWidth),
      (0...1).contains(subtitleX ?? 0.5), budget >= 0, charges.values.allSatisfy({ $0 >= 0 }),
      sounds.allSatisfy({
        $0.musicTerms?.valid != false && (0...120).contains($0.fadeIn ?? 0)
          && (0...120).contains($0.fadeOut ?? 0)
          && (0.01...86400).contains($0.playFor ?? 1) && (0...1000).contains($0.bpm)
          && $0.peaks.allSatisfy { (0...1).contains($0) }
      }),
      cues.count <= 10000,
      cues.allSatisfy({ $0.start >= 0 && $0.end > $0.start && $0.end < 86400 }),
      Set(cues.map(\.id)).count == cues.count,
      Set(layers.map(\.id)).count == layers.count,
      layers.allSatisfy({
        ($0.artwork == nil || ($0.asset?.kind == "image" && $0.marker == nil))
          && $0.marker?.valid != false && $0.validKeys && (0...86400).contains($0.timeOrigin ?? 0)
          && (0.001...86400).contains($0.originalDuration ?? $0.duration) && $0.duration > 0
          && $0.duration < 86400 && $0.start >= 0
          && $0.start < 86400
          && (0.01...1).contains($0.size)
          && [$0.x, $0.y, $0.endX, $0.endY, $0.opacity].allSatisfy { (0...1).contains($0) }
      }),
      Set(clips.map(\.id)).count == clips.count, Set(sounds.map(\.id)).count == sounds.count,
      Set(media.map(\.id)).count == media.count,
      clips.allSatisfy({
        $0.seconds > 0 && $0.start >= 0 && (0.5...3).contains($0.speed) && (0...3).contains($0.gain)
          && (0.5...3).contains($0.endSpeed ?? $0.speed) && $0.tone.valid
          && $0.detail?.valid != false
          && $0.seconds <= $0.maxDuration + 0.05
      }),
      sounds.allSatisfy({
        $0.offset >= 0 && $0.offset < 86400 && (0...3).contains($0.gain) && $0.trim >= 0
      }),
      (media + clips.map(\.asset) + sounds.map(\.asset) + layers.compactMap(\.asset)).allSatisfy({
        $0.length > 0 && (0.001...1000).contains($0.displayAspect ?? 1)
          && $0.animation?.valid != false && $0.drawing?.valid != false
          && ($0.path.hasPrefix("/") || $0.bundled)
      })
    else { throw Failure("This project contains invalid media, timing or settings.") }
    return self
  }
  var direction: String {
    [
      brandName ?? "", brand, palette, people, cast.map(\.direction).joined(separator: "\n"),
      voiceName ?? "", mood, audience, destination, instructions,
    ].filter { !$0.isEmpty }
      .joined(separator: "\n")
  }
  var visibleCaptions: [Cue] {
    if !cues.isEmpty { return cues.sorted { $0.start < $1.start } }
    let starts = MediaCore.offsets(clips.map(\.seconds))
    return clips.enumerated().compactMap { i, c in
      c.caption.isEmpty ? nil : Cue(id: c.id, start: starts[i], end: starts[i + 1], text: c.caption)
    }
  }
  func srt() -> String {
    if !cues.isEmpty {
      return cues.sorted { $0.start < $1.start }.enumerated().map {
        "\($0.offset+1)\n\(clock($0.element.start,true)) --> \(clock($0.element.end,true))\n\($0.element.text)\n\n"
      }.joined()
    }
    var t = 0.0
    var n = 0
    var result = ""
    for c in clips {
      if !c.caption.isEmpty {
        n += 1
        result += "\(n)\n\(clock(t,true)) --> \(clock(t+c.seconds,true))\n\(c.caption)\n\n"
      }
      t += c.seconds
    }
    return result
  }
}
func dimensions(_ ratio: String, _ edge: Int) -> (Int, Int) {
  switch ratio {
  case "1:1": return (edge, edge)
  case "4:5": return (edge, edge * 5 / 8 * 2)
  case "9:16": return (edge, edge * 8 / 9 * 2)
  default: return (edge * 8 / 9 * 2, edge)
  }
}

func clock(_ t: Double, _ full: Bool = false) -> String {
  let ms = Int((max(0, t) * 1000).rounded())
  let s = ms / 1000
  return full
    ? String(format: "%02d:%02d:%02d,%03d", s / 3600, s / 60 % 60, s % 60, ms % 1000)
    : String(format: "%02d:%02d", s / 60, s % 60)
}
func number(_ x: Double) -> String { String(format: "%.3f", x) }
func exact(_ x: Double) -> String { String(format: "%.7f", x) }
func split(_ clip: Clip, at t: Double) -> [Clip] {
  guard t >= 0.1 && t <= clip.seconds - 0.1 else { return [clip] }
  var a = clip
  var b = clip
  a.seconds = t
  b.seconds -= t
  b.id = UUID()
  b.transition = "Cut"
  if b.asset.kind == "video" {
    b.start += clip.elapsedSource(t)
    if let final = clip.endSpeed {
      let rate = clip.speed + t / clip.seconds * (final - clip.speed)
      a.endSpeed = rate
      b.speed = rate
    }
  }
  return [a, b]
}
func loadLibrary() throws -> [Resource] {
  var cards = try JSONDecoder().decode(
    [Resource].self, from: Data(contentsOf: resources.appendingPathComponent("Library.json")))
  let scripts = try JSONDecoder().decode(
    [String: CreativeExample].self,
    from: Data(contentsOf: resources.appendingPathComponent("Examples.json")))
  for i in cards.indices {
    guard let script = scripts[cards[i].id], script.beats.count == 3 else {
      throw Failure("Missing library example for " + cards[i].title)
    }
    cards[i].example = script
  }
  return cards
}
