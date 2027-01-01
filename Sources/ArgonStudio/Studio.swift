import AVKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor final class Studio: ObservableObject {
  lazy var community = CommunityHub(test: test)
  @Published var page = 0
  @Published var screenSession: ScreenSession?
  @Published var maskSession: MaskSession?
  @Published var extensionID = "feature-proof"
  @Published var extensionValues = [String: [String: String]]()
  @Published var episodeForm = ContentBrief()
  @Published var sourceSamples = [FrameSample]()
  @Published var sampleQuestion = ""
  @Published var sampleNotes = ""
  @Published var study = SampleStudy.demo
  @Published var stagedFrames: Provider?
  @Published var sampleID: UUID?
  @Published var voiceOptions = VoiceOptions()
  @Published var voiceDirectory = [VoiceCatalogItem]()
  @Published var systemVoices = [SystemVoice]()
  @Published var soundModel = "On device"
  @Published var planVoice = true
  @Published var planEffects = false
  @Published var planMusic = false
  @Published var monitorAudio: AVPlayer?
  var drawing = InkSession()
  @Published var castEdit = CastSession()
  @Published var animation = MotionRecipe()
  @Published var animationLabel = ""
  @Published var selection = 2
  @Published var inspector = 0
  @Published var mediaTab = 0
  @Published var status = "Ready"
  @Published var busy = false
  @Published var error: String?
  @Published var jobID = ""
  @Published var proposals = [ToolProposal]()
  @Published var stagedID: UUID?
  @Published var targetBoardShot: UUID?
  @Published var placeVoiceHere = false
  @Published var mcpChoice: ReadTool? {
    didSet {
      if oldValue != mcpChoice { clearMCPResult() }
    }
  }
  @Published var mcpBrief = ""
  @Published var mcpArguments = "{}"
  @Published var mcpExpanded = false
  @Published var mcpExcerpt = ""
  @Published var mcpResponse = ""
  @Published var player: AVPlayer?
  @Published var previewURL: URL?
  @Published var draft = ""
  @Published var result = ""
  @Published var plan: Plan?
  @Published var artworkInput: ArtworkInput?
  @Published var task = "Plan edit" {
    didSet { if oldValue != task { artworkInput = nil } }
  }
  @Published var provider = Provider.codexCLI
  @Published var providerChoice = Provider.eleven
  @Published var apiKey = ""
  @Published var configs = [String: Config]()
  @Published var keys = Set<String>()
  @Published var estimate = 0.0
  @Published var languageSelection: UUID?
  @Published var selectedCategory = "Editing styles"
  @Published var libraryID = "solar-dusk"
  @Published var search = ""
  @Published var savedOnly = false
  @Published var library = [Resource]()
  @Published var creativePrompt = ""
  @Published var creativeModel = "On device" {
    didSet { if oldValue != creativeModel { stagedFrames = nil } }
  }
  @Published var sourceMode = 0
  @Published var reviseMode = false
  @Published var stockPolicy = StockPolicy.attribution
  @Published var choices = [UUID: [StockShot]]()
  @Published var stockNotes = [UUID: String]()
  @Published var focusedShot: UUID?
  @Published var tracks = [TrackRecord]()
  @Published var trackID = ""
  @Published var trackTab = "Social"
  @Published var trackSearch = ""
  @Published var trackRegion = ""
  @Published var trackMood = "Any edit"
  @Published var trackReview = [TrackRecord]()
  @Published var english = true
  @Published var file: URL?
  @Published var sheet = ""
  @Published var showing = false
  @Published var edge = 1080
  @Published var batch = false
  @Published var addLoop = false
  @Published var loopSpan = 0.4
  @Published var testFrames = [UUID: NSImage]()
  @Published var recipe = DeliveryRecipe()
  @Published var recipes = [DeliveryRecipe]()
  @Published var deliverySection = "Versions"
  @Published var renderSpeed = 0.0
  @Published var activeID = UUID()
  @Published var records = [LibraryRecord]()
  @Published var section = "Projects"
  @Published var dirty = false
  lazy var store = WorkspaceStore(
    test ? ":memory:" : support.appendingPathComponent("Projects.sqlite").path)
  var backupTask: Task<Void, Never>?
  @Published var p = Project.demo() {
    didSet {
      guard oldValue != p else { return }
      if oldValue.media != p.media || oldValue.episode?.sources != p.episode?.sources {
        let before = Dictionary(
          oldValue.media.map { ($0.id, $0.path) }, uniquingKeysWith: { a, _ in a })
        let after = Dictionary(p.media.map { ($0.id, $0.path) }, uniquingKeysWith: { a, _ in a })
        sourceSamples.removeAll {
          before[$0.source] == nil || before[$0.source] != after[$0.source]
        }
        stagedFrames = nil
      }
      if !restoring
        && (oldValue.soundDraft != p.soundDraft || oldValue.cues != p.cues
          || oldValue.cast != p.cast
          || oldValue.layers != p.layers || oldValue.clips != p.clips
          || oldValue.media != p.media || oldValue.sounds != p.sounds || oldValue.ratio != p.ratio
          || oldValue.destination != p.destination || oldValue.burn != p.burn
          || oldValue.font != p.font || oldValue.fit != p.fit
          || oldValue.position != p.position || oldValue.subtitleWidth != p.subtitleWidth
          || oldValue.subtitleX != p.subtitleX || oldValue.subtitleSize != p.subtitleSize
          || oldValue.fps != p.fps || oldValue.duck != p.duck || oldValue.backdrop != p.backdrop
          || oldValue.captionDesign != p.captionDesign)
      {
        undoStack.append(oldValue)
        if undoStack.count > 80 { undoStack.removeFirst() }
        redoStack = []
      }
      if oldValue.ratio != p.ratio || oldValue.destination != p.destination {
        guide = PlatformGuide.forOutput(p)
      }
      if oldValue.clips != p.clips {
        if oldValue.clips.map(\.id) != p.clips.map(\.id)
          || oldValue.clips.map(\.seconds) != p.clips.map(\.seconds)
        {
          playhead = nil
        }
        plan = nil
        comparisons = []
        testFrames = [:]
      }
      if oldValue.cast != p.cast || oldValue.palette != p.palette || oldValue.media != p.media {
        castEdit.resetProof()
      }
      if oldValue.clips != p.clips || oldValue.sounds != p.sounds || oldValue.cues != p.cues
        || oldValue.layers != p.layers || oldValue.ratio != p.ratio || oldValue.fit != p.fit
        || oldValue.burn != p.burn || oldValue.duck != p.duck || oldValue.backdrop != p.backdrop
        || oldValue.fps != p.fps || oldValue.captionDesign != p.captionDesign
        || oldValue.font != p.font
        || oldValue.position != p.position || oldValue.subtitleWidth != p.subtitleWidth
        || oldValue.subtitleX != p.subtitleX
        || oldValue.subtitleSize != p.subtitleSize
      {
        castEdit.resetProof()
        invalidate()
      }
      if !test { scheduleSave() }
    }
  }
  @Published var directories = [Provider: [TextModel]]()
  @Published var usageNotes = [Provider: String]()
  @Published var voices = [String: String]()
  @Published var session = SessionInfo()
  @Published var comparisons = [NSImage]()
  @Published var alternative = "Glacial blue"
  @Published var workspaceLayout = EditingLayout()
  @Published var customLayouts = [EditingLayout]()
  @Published var playhead: Double?
  weak var livePlayer: AVPlayer?
  var pendingSeek: UUID?
  var liveStart = 0.0
  @Published var hideMedia = false
  @Published var hideInspector = false
  @Published var overlayGuide = false
  @Published var guide = PlatformGuide.all[0]
  @Published var live = false
  @Published var liveScope = PreviewScope.shot
  @Published var liveAudio = false
  @Published var previewRevision: UInt64 = 0
  @Published var activeDepartment = "Brief"
  @Published var notes = ""
  @Published var replaceShot = false
  @Published var queue = [OutputJob]()
  @Published var rendering: OutputJob?
  @Published var renderLog = [String]()
  @Published var renderState = ""
  var renderRunner: Runner?
  @Published var lookName = ""
  @Published var presets =
    (try? JSONDecoder().decode(
      [Preset].self, from: UserDefaults.standard.data(forKey: "presets") ?? Data())) ?? []
  @Published var group = false
  @Published var research = false
  @Published var activities = [String]()
  lazy var history = Journal(
    test ? ":memory:" : support.appendingPathComponent("Journal.sqlite").path)
  func log(_ text: String) {
    activities.insert(Date.now.formatted(date: .omitted, time: .standard) + "   " + text, at: 0)
    if activities.count > 100 { activities.removeLast() }
    status = text
  }
  func account(_ login: Bool) {
    startJob(login ? "Complete login in the browser" : "Checking App Server") { r in
      self.session = try await Task.detached { try r.appServer(login ? .login : .status) }.value
      if let previous = self.mcpChoice, !self.session.inventory.contains(previous) {
        self.mcpChoice = nil
      }
      self.log("Account and models refreshed")
    }
  }
  var test: Bool, restoring = false, undoStack = [Project](), redoStack = [Project]()
  var runner: Runner?, worker: Task<Void, Never>?
  var current: Clip? { p.clips.indices.contains(selection) ? p.clips[selection] : nil }
  var start: Double { p.clips.prefix(max(0, selection)).reduce(0) { $0 + $1.seconds } }
  var checkFolder = fm.temporaryDirectory.appendingPathComponent(
    "Argon-Checks-" + UUID().uuidString)
  var generated: URL { (test ? checkFolder : support).appendingPathComponent("Generated") }
  var libraryGroups: [String] {
    categories + Set(library.map(\.category)).subtracting(categories).sorted()
  }
  var chosen: Resource? { shown.first { $0.id == libraryID } ?? shown.first }
  @Published var matches: [String]?
  var shown: [Resource] {
    if let matches {
      return matches.compactMap { m in library.first { $0.id == m } }.filter {
        !savedOnly || p.favorites.contains($0.id)
      }
    }
    return library.filter { r in
      (search.isEmpty
        ? r.category == selectedCategory
        : ("\(r.title) \(r.detail) \(r.prompt) \(r.demo.title) \(r.demo.fa)")
          .localizedCaseInsensitiveContains(search))
        && (!savedOnly || p.favorites.contains(r.id))
    }
  }
  func present(_ name: String) {
    sheet = name
    showing = true
  }
  init(test: Bool = false) {
    self.test = test
    if !test {
      voiceOptions = VoiceOptions.saved()
      loadLayouts()
    }
    do {
      library = try loadLibrary()
      if !test { loadPacks() }
      do {
        tracks = try TrackRecord.load(includeLocal: !test)
        trackID = tracks.first?.id ?? ""
      } catch { self.error = "Track catalog · " + error.localizedDescription }
      if !test {
        page = UserDefaults.standard.bool(forKey: "completedWelcome") ? 4 : 5
        try makeDir(support)
        let restore = support.appendingPathComponent("Recovery.argon")
        if let (id, last) = try store.last() {
          activeID = id
          p = last
          selection = min(2, max(0, p.clips.count - 1))
          status = "Restored " + p.name
        } else if fm.fileExists(atPath: restore.path) {
          let recovered = try JSONDecoder().decode(Project.self, from: Data(contentsOf: restore))
            .checked()
          p = recovered
          selection = min(2, max(0, p.clips.count - 1))
          status = "Recovered last session"
        }
        if let data = UserDefaults.standard.data(forKey: "configs") {
          configs = try JSONDecoder().decode([String: Config].self, from: data)
        }
        refreshKeys()
        renderSpeed = UserDefaults.standard.double(forKey: "secondsPerMegapixel")
        if let data = UserDefaults.standard.data(forKey: "delivery.recipes"),
          let saved = try? JSONDecoder().decode([DeliveryRecipe].self, from: data)
        {
          recipes = saved.filter(\.valid)
        }
        records = try store.list()
        creativePrompt = p.storyboard?.brief ?? p.brief
        if p.allowed.contains(Provider.codexCLI.id) && keys.contains(Provider.codexCLI.id) {
          creativeModel = Provider.codexCLI.id
        }
      }
    } catch { self.error = error.localizedDescription }
  }
  func testConnection() {
    let a = providerChoice
    let endpoint: [Provider: String] = [
      .router: "https://openrouter.ai/api/v1/key", .eleven: "https://api.elevenlabs.io/v2/voices",
      .open: "https://api.openai.com/v1/models",
      .google: "https://generativelanguage.googleapis.com/v1beta/models",
      .claude: "https://api.anthropic.com/v1/models",
    ]
    guard let url = endpoint[a] else { return }
    let alert = NSAlert()
    alert.messageText = "Check \(a.id) access?"
    alert.informativeText =
      "Use the saved key to request service metadata. No project content will be sent."
    alert.addButton(withTitle: "Check")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    startJob("Checking " + a.id) { _ in
      let client = Client(provider: a, config: self.config(a), key: try Vault.get(self.keyID(a)))
      let obj = try await client.json(client.request(url))
      if a == .router {
        self.usageNotes[a] = try? AccountSnapshot.parse(obj, provider: a).text
      }
      if a == .eleven, let list = obj["voices"] as? [Client.Map] {
        self.voices = [:]
        for v in list {
          if let key = v["voice_id"] as? String, let name = v["name"] as? String {
            self.voices[key] = name
          }
        }
      }
      self.status = "Metadata received from " + a.id
    }
  }
  func refreshKeys() {
    keys = Set(
      Provider.allCases.filter { $0 == .codexCLI ? codex != nil : Vault.exists(keyID($0)) }.map(
        \.rawValue))
  }
  func keyID(_ a: Provider) -> String {
    a.rawValue + (a == .custom ? "|" + config(a).endpoint : "")
  }
  func config(_ a: Provider) -> Config { configs[a.rawValue] ?? Config(a) }
  func saveKey(remove: Bool = false) {
    let a = providerChoice
    let id = keyID(a)
    do {
      if remove {
        try Vault.remove(id)
        p.allowed.removeAll { $0 == a.rawValue }
        directories[a] = nil
        usageNotes[a] = nil
        if a == .eleven { voices = [:] }
      } else {
        if a == .custom {
          guard let url = URL(string: config(a).endpoint), url.scheme == "https", url.host != nil,
            url.user == nil, url.password == nil, url.query == nil
          else {
            throw Failure(
              "Enter a full HTTPS chat completions URL without credentials or query parameters.")
          }
        }
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
          try Vault.set(id, key)
          directories[a] = nil
          usageNotes[a] = nil
          if a == .eleven { voices = [:] }
        }
        UserDefaults.standard.set(try JSONEncoder().encode(configs), forKey: "configs")
      }
      apiKey = ""
      refreshKeys()
      status = remove ? "Key deleted" : "Saved \(a.rawValue) settings"
    } catch { self.error = error.localizedDescription }
  }
  func invalidate() {
    previewRevision &+= 1
    pendingSeek = nil
    player?.pause()
    player = nil
    if let u = previewURL {
      try? fm.removeItem(at: u)
      previewURL = nil
    }
  }
  func stop() {
    runner?.cancel()
    worker?.cancel()
    status = "Stopping…"
  }
  func choose(_ i: Int) {
    playhead = nil
    selection = max(0, min(i, p.clips.count - 1))
    if let player {
      jump(player, to: start)
    } else if live, liveScope == .full, let livePlayer {
      jump(livePlayer, to: start)
    }
  }
  func restore(_ q: Project) {
    var next = p
    next.cues = q.cues
    next.soundDraft = q.soundDraft
    next.layers = q.layers
    next.characters = q.characters
    next.clips = q.clips
    next.media = q.media
    next.sounds = q.sounds
    next.ratio = q.ratio
    next.destination = q.destination
    next.burn = q.burn
    next.font = q.font
    next.fit = q.fit
    next.position = q.position
    next.subtitleX = q.subtitleX
    next.subtitleWidth = q.subtitleWidth
    next.subtitleSize = q.subtitleSize
    next.backdrop = q.backdrop
    next.captionDesign = q.captionDesign
    next.rate = q.rate
    next.duck = q.duck
    restoring = true
    p = next
    restoring = false
    if overlayGuide { guide = PlatformGuide.forOutput(next) }
    choose(selection)
  }
  func undo() {
    if let q = undoStack.popLast() {
      redoStack.append(p)
      restore(q)
    }
  }
  func redo() {
    if let q = redoStack.popLast() {
      undoStack.append(p)
      restore(q)
    }
  }
  func new(_ project: Project, url: URL? = nil, id: UUID? = nil) {
    do {
      if p != project || id != activeID { try flush() }
    } catch {
      self.error = "Could not save the current project. " + error.localizedDescription
      return
    }
    invalidate()
    proposals = []
    clearFrames()
    drawing = InkSession()
    castEdit = CastSession()
    screenSession = nil
    maskSession = nil
    artworkInput = nil
    languageSelection = nil
    stagedID = nil
    liveAudio = false
    live = false
    liveScope = .shot
    overlayGuide = false
    guide = PlatformGuide.forOutput(project)
    voiceOptions.externalEffects = false
    voiceOptions.price = 0
    voiceOptions.effectPrice = 0
    monitorAudio?.pause()
    monitorAudio = nil
    planVoice = true
    planEffects = false
    planMusic = false
    soundModel = "On device"
    mcpChoice = nil
    extensionValues = [:]
    mcpBrief = ""
    clearMCPResult()
    targetBoardShot = nil
    placeVoiceHere = false
    activeID = id ?? UUID()
    restoring = true
    p = project
    restoring = false
    page = 0
    file = url
    choose(project.name == "Beyond Earth" ? 2 : 0)
    undoStack = []
    redoStack = []
    plan = nil
    result = ""
    draft = ""
    creativePrompt = p.storyboard?.brief ?? p.brief
    choices = [:]
    stockNotes = [:]
    focusedShot = nil
    reviseMode = false
    sourceMode = 0
    creativeModel =
      project.allowed.contains("Codex") && keys.contains("Codex") ? "Codex" : "On device"
    status = "Ready"
    do {
      try flush()
      records = try store.list()
    } catch { self.error = error.localizedDescription }
  }
  func open(versions: Bool = false) {
    let o = NSOpenPanel()
    o.allowedContentTypes = [UTType(filenameExtension: "argon") ?? .data, .json]
    if versions { o.directoryURL = support.appendingPathComponent("Versions") }
    if o.runModal() == .OK, let u = o.url {
      loadDocument(u, asCopy: versions)
    }
  }
  func save(as copy: Bool = false) {
    var url = copy ? nil : file
    if url == nil {
      let s = NSSavePanel()
      s.allowedContentTypes = [UTType(filenameExtension: "argon") ?? .data]
      s.nameFieldStringValue = p.name + ".argon"
      guard s.runModal() == .OK else { return }
      url = s.url
    }
    guard let url else { return }
    do {
      if fm.fileExists(atPath: url.path), url.pathExtension.lowercased() == "argon" {
        let folder = support.appendingPathComponent("Versions")
        try makeDir(folder)
        try fm.copyItem(at: url, to: folder.appendingPathComponent("\(UUID().uuidString).argon"))
      }
      try flush()
      try store.write(p, id: UUID(), kind: .version, title: "Saved · " + p.name, owner: activeID)
      try write(try p.checked(), to: url)
      file = url
      status = "Saved · " + url.lastPathComponent
    } catch { self.error = error.localizedDescription }
  }
  func edit(_ block: (inout Clip) -> Void) {
    guard var c = current else { return }
    block(&c)
    c.seconds = max(0.05, min(c.seconds, c.maxDuration))
    var next = p
    next.clips[selection] = c
    if current?.seconds != c.seconds { next.alignGeneratedSound() }
    p = next
  }
  func duplicateClip() {
    guard var c = current else { return }
    c.id = UUID()
    var next = p
    next.clips.insert(c, at: selection + 1)
    next.copyArtwork([p.clips[selection].id: [c.id]])
    next.alignGeneratedSound()
    p = next
    choose(selection + 1)
  }
  func move(_ delta: Int) {
    let i = selection + delta
    guard current != nil, p.clips.indices.contains(i) else { return }
    var next = p
    next.clips.swapAt(selection, i)
    next.alignGeneratedSound()
    p = next
    choose(i)
  }
  func splitHere() {
    guard let c = current else { return }
    let moment = currentTime
    let index = moment.map { p.shotAt($0) } ?? selection
    let shot = p.clips.indices.contains(index) ? p.clips[index] : c
    let begin = p.clips.prefix(index).reduce(0.0) { $0 + $1.seconds }
    let t = moment.map { $0 - begin } ?? shot.seconds / 2
    if moment != nil && (t < 0.1 || t > shot.seconds - 0.1) {
      status = "Choose a split at least 0.1 seconds from either edge."
      return
    }
    var next = p
    guard next.splitShot(index, at: t) else {
      status = "The shot is too short to split here."
      return
    }
    p = next
    choose(index + 1)
  }
  func removeClip() {
    if current != nil {
      var next = p
      next.clips.remove(at: selection)
      next.reconcileCut(replacing: p.clips)
      p = next
      choose(selection)
    }
  }
  func add(_ asset: Asset, as role: String = "Voice") {
    var q = p
    if !q.media.contains(where: { $0.id == asset.id }) { q.media.append(asset) }
    if asset.kind == "audio" {
      q.sounds.append(Sound(asset: asset, role: role, gain: role == "Music" ? 0.23 : 1))
      mediaTab = 1
    } else {
      q.clips.append(Clip(asset: asset, seconds: min(600, asset.length)))
      selection = q.clips.count - 1
      mediaTab = 0
    }
    p = q
  }
  func importFiles(_ items: [URL]? = nil) {
    guard !busy else { return }
    var urls = items ?? []
    if items == nil {
      let o = NSOpenPanel()
      o.allowsMultipleSelection = true
      o.allowedContentTypes = [.image, .movie, .audio, .audiovisualContent]
      guard o.runModal() == .OK else { return }
      urls = o.urls
    }
    startJob("Importing media") { r in
      let assets = try await Task.detached { try urls.map { try r.probe($0) } }.value
      for a in assets { self.add(a, as: a.kind == "audio" ? "Music" : "Voice") }
      self.status = "Imported \(assets.count) files"
    }
  }
  func startJob(_ text: String, body: @escaping @MainActor (Runner) async throws -> Void) {
    guard !busy else { return }
    let r = Runner()
    runner = r
    busy = true
    status = text
    worker = Task {
      defer {
        busy = false
        runner = nil
        worker = nil
      }
      do {
        self.log(text)
        try await body(r)
        self.log(self.status)
      } catch {
        if Task.isCancelled {
          status = "Stopped · check any submitted provider job before retrying"
        } else {
          log("Task stopped · " + error.localizedDescription)
          self.error = error.localizedDescription
        }
      }
    }
  }
  func preview() {
    playhead = nil
    pendingSeek = nil
    if let pl = player {
      pl.seek(to: .zero)
      pl.play()
      return
    }
    let project = p
    let u = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
    startJob("Rendering preview") { r in
      try await Task.detached { try r.render(project, to: u, edge: 360) }.value
      self.previewURL = u
      self.player = AVPlayer(url: u)
      self.player?.play()
      self.status = "Preview ready · \(project.fps) fps"
    }
  }
  func export() {
    let o = NSOpenPanel()
    o.canChooseDirectories = true
    o.canChooseFiles = false
    o.canCreateDirectories = true
    o.prompt = "Export here"
    guard o.runModal() == .OK, let dir = o.url else { return }
    showing = false
    let name = p.name.replacingOccurrences(of: "/", with: "-").prefix(80)
    let folder = dir.appendingPathComponent("\(name) – \(UUID().uuidString.prefix(6))")
    let job = OutputJob(
      project: p, folder: folder, all: batch ? ratios : [p.ratio], size: edge,
      loopSeconds: addLoop && p.duration >= 0.6 ? loopSpan : nil)
    guard let reviewed = reviewedOutput([job]) else { return }
    queue += reviewed
    processQueue()
  }
  func processQueue() {
    guard rendering == nil, !queue.isEmpty else { return }
    let job = queue.removeFirst()
    let r = Runner()
    rendering = job
    renderRunner = r
    renderState = "Exporting"
    let folder = job.folder
    let project = job.project
    let all = job.all
    let size = job.size
    let started = ProcessInfo.processInfo.systemUptime
    Task {
      do {
        try await Task.detached {
          try makeDir(folder)
          for ratio in all {
            var q = project
            q.ratio = ratio
            let file = folder.appendingPathComponent(
              "Video-" + ratio.replacingOccurrences(of: ":", with: "x") + ".mp4")
            try r.render(q, to: file, edge: size) { msg in
              Task { @MainActor in
                if self.rendering?.id == job.id { self.renderState = ratio + " · " + msg }
              }
            }
            let report: String
            do {
              report = try r.review(r.probe(file), project: q)
            } catch is CancellationError {
              throw CancellationError()
            } catch {
              report = "Output review failed. Check manually.\n" + error.localizedDescription
            }
            try report.write(
              to: file.deletingPathExtension().appendingPathExtension("review.txt"),
              atomically: true, encoding: .utf8)
            for (i, t) in [min(q.duration / 2, 1.0), q.duration * 0.4, q.duration * 0.8]
              .enumerated()
            {
              let output =
                file.deletingPathExtension().path + (i == 0 ? "" : "-cover-\(i+1)") + ".jpg"
              try r.exec(
                ff,
                [
                  "-v", "error", "-ss", number(t), "-i", file.path, "-frames:v", "1", "-q:v", "2",
                  output,
                ])
            }
            if let title = job.titleCard, !title.isEmpty {
              let picture = try r.cover(q, shot: 0, title: title, edge: size)
              try picture.write(
                to: file.deletingPathExtension().appendingPathExtension("title.jpg"))
            }
            if let bridge = job.loopSeconds {
              let movie = file.deletingPathExtension().appendingPathExtension("loop.mp4")
              let skip = try r.loopMovie(
                file, to: movie, at: q.fps, bridge: bridge, seconds: q.duration)
              try q.loopCaptions(skipping: skip).write(
                to: movie.deletingPathExtension().appendingPathExtension("srt"), atomically: true,
                encoding: .utf8)
            }
          }
          if let recipe = job.recipe {
            try write(recipe, to: folder.appendingPathComponent("Workflow.json"))
          }
          try project.srt().write(
            to: folder.appendingPathComponent("Captions.srt"), atomically: true, encoding: .utf8)
          for (n, track) in project.languages.enumerated() {
            let safe = String(
              track.title.filter { $0.isNumber || $0.isLetter || $0 == "-" }.prefix(60))
            try track.srt.write(
              to: folder.appendingPathComponent("Captions-\(n+1)-\(safe).srt"), atomically: true,
              encoding: .utf8)
          }
          if !project.credits.isEmpty {
            try project.credits.write(
              to: folder.appendingPathComponent("Credits.txt"), atomically: true, encoding: .utf8)
          }
          try project.post.write(
            to: folder.appendingPathComponent("Post.txt"), atomically: true, encoding: .utf8)
          try write(project, to: folder.appendingPathComponent("Project.argon"))
        }.value
        let elapsed = ProcessInfo.processInfo.systemUptime - started
        let mp = project.workload(size, all)
        if mp > 0.5 {
          self.renderSpeed = elapsed / mp
          if !self.test {
            UserDefaults.standard.set(self.renderSpeed, forKey: "secondsPerMegapixel")
          }
        }
        self.renderLog.insert("Complete · " + folder.path, at: 0)
        if !self.busy { self.status = "Export complete" }
        if !self.test { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
      } catch {
        self.renderLog.insert(job.project.name + " · " + error.localizedDescription, at: 0)
        if !self.busy { self.status = "Export stopped · see queue" }
      }
      self.rendering = nil
      self.renderRunner = nil
      self.processQueue()
    }
  }
  func route(_ a: Provider, _ action: String, _ text: String) {
    artworkInput = nil
    stagedID = nil
    targetBoardShot = nil
    placeVoiceHere = false
    replaceShot = false
    provider = a
    task = action
    draft = text
    page = 0
    inspector = 0
    result = ""
    plan = nil
  }
  func submit() {
    let a = provider
    let action = task
    let c = config(a)
    let source = current
    let requestID = stagedID
    let boardID = targetBoardShot
    let bridge = action == "Plan production" && a == .codexCLI ? productionRules : nil
    if bridge?.providers.isEmpty == true {
      error = "Enable at least one production provider in AI connections first."
      return
    }
    guard a.tasks.contains(action) else {
      error = "Choose an available task."
      return
    }
    guard keys.contains(a.id), p.allowed.contains(a.id) else {
      providerChoice = a
      page = 2
      status = "Connect and enable \(a.id) for this project"
      return
    }
    if action == "Plan edit" && p.clips.isEmpty {
      error = "Add a shot first or use Write to create a script."
      return
    }
    let animated = action == "Image to video"
    let prepared = animated && a == .runway ? artworkInput : nil
    if let prepared, !p.media.contains(prepared.source) || prepared.portrait != (p.ratio == "9:16")
    {
      error = "The artwork or frame shape changed. Prepare a fresh input in Characters."
      return
    }
    if animated && prepared == nil && source?.asset.kind != "image" {
      error = "Select a still image on the timeline to animate."
      return
    }
    let timed = action == "Transcribe" || action == "Word captions"
    if timed && source?.asset.audio != true {
      error = "Select a video with sound to transcribe its source audio."
      return
    }
    let input =
      bridge?.prompt(p, draft)
      ?? (action == "Plan edit"
        ? Plan.prompt(p, draft)
        : action == "Write" ? "Brand context: \(p.direction)\n\(draft)" : draft)
    guard !draft.isEmpty || timed else {
      error = "Enter a direction or text first."
      return
    }
    let amount = a == .codexCLI ? 0 : estimate
    guard amount.isFinite, amount >= 0, amount + p.spend <= p.budget + 0.00001,
      amount > 0 || a == .codexCLI
    else {
      error = "Enter a positive estimated cost within your project budget. Estimates are manual."
      return
    }
    let alert = NSAlert()
    alert.messageText = "Send to \(a.id)?"
    let desc =
      bridge != nil
      ? "Brand, prompt, timed captions and enabled service names. Providers run only after a separate approval."
      : animated
        ? (prepared.map { "Prompt and the displayed JPEG · " + $0.caption }
          ?? "Prompt and a cropped JPEG of \(source?.asset.name ?? "")")
        : timed
          ? "Selected segment of source audio of \(source?.asset.name ?? "")"
          : action == "Plan edit"
            ? "Your brief, brand, clip names, captions and timeline settings"
            : action == "Write" ? "Brand and prompt" : "Prompt text"
    alert.informativeText =
      "\(action) · \(desc)\n\(a == .custom ? c.endpoint:c.model)\n"
      + (a == .codexCLI
        ? "Uses Codex App Server in read-only mode. \(group && bridge == nil ? "Specialist delegation enabled.":"") \(research && bridge == nil ? "Web research enabled.":"") Account limits may apply."
        : "Reserve $\(number(amount)) from your local budget. Actual charges may differ. Failed or interrupted calls keep this reservation.")
    if let prepared {
      let preview = NSImageView(
        frame: NSRect(x: 0, y: 0, width: 300, height: prepared.portrait ? 320 : 169))
      guard let image = NSImage(data: prepared.bytes) else {
        error = "Prepare the artwork again to review its image before sharing."
        return
      }
      preview.image = image
      preview.imageScaling = .scaleProportionallyUpOrDown
      preview.setAccessibilityLabel(prepared.caption)
      alert.accessoryView = preview
    }
    alert.addButton(withTitle: "Send")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    let key: String
    do { key = a == .codexCLI ? "" : try Vault.get(keyID(a)) } catch {
      self.error = error.localizedDescription
      return
    }
    let team = group && bridge == nil
    let web = research && bridge == nil
    let portrait = (boardID == nil ? p.ratio : p.storyboard?.ratio) == "9:16"
    result = ""
    plan = nil
    jobID = ""
    startJob("\(a.id) · \(action)") { r in
      let client = Client(provider: a, config: c, key: key)
      let answer: ResultMedia
      if a == .codexCLI {
        let result = try await Task.detached {
          try r.appServer(
            .turn, prompt: input, model: c.model, team: team, research: web, bridge: bridge
          ) {
            msg in Task { @MainActor in self.log(msg) }
          }
        }.value
        try Task.checkCancellation()
        self.proposals += result.proposed
        answer = .text(result.reply)
      } else if timed, let source {
        let dir = try tempDir()
        defer { try? fm.removeItem(at: dir) }
        let url = dir.appendingPathComponent("speech.mp3")
        try await Task.detached { try r.extractAudio(source, to: url) }.value
        let (text, cues) = try await self.metered(client, action, estimate: amount, characters: 0) {
          service in
          try await service.transcribe(url, words: action == "Word captions")
        }
        let start = self.start
        let mapped = cues.compactMap { cue -> Cue? in
          let a = source.playbackTime(cue.start + source.start)
          let b = source.playbackTime(cue.end + source.start)
          guard a < b else { return nil }
          return Cue(start: start + a, end: start + b, text: cue.text)
        }
        if !mapped.isEmpty {
          if action == "Word captions" { self.p.captionDesign = "cap-words" }
          self.p.cues =
            (self.p.cues.filter { $0.end <= start || $0.start >= start + source.seconds } + mapped)
            .sorted { $0.start < $1.start }
        }
        answer = .text(text)
      } else {
        var image: Data?
        if let prepared {
          image = prepared.bytes
        } else if animated, let source {
          image = try await Task.detached { try r.inputFrame(source.asset, portrait: portrait) }
            .value
        }
        answer = try await self.metered(client, action, estimate: amount, characters: input.count) {
          service in
          try await service.create(input, task: action, portrait: portrait, image: image) {
            id in
            Task { @MainActor in
              self.jobID = id
              self.status = "Provider job · " + id
              UserDefaults.standard.set(a.id + " · " + id, forKey: "lastJob")
            }
          }
        }
      }
      switch answer {
      case .text(let text):
        self.history.add(
          self.p.name + " · " + a.id + " · " + Date.now.formatted(), self.draft, text)
        self.result = text
        if action == "Plan edit" {
          let plan = try Plan.parse(text)
          _ = try plan.apply(self.p)
          self.plan = plan
          self.result = plan.summary
        }
      case .file(let bytes, let ext):
        try makeDir(self.generated)
        let u = self.generated.appendingPathComponent("\(a.id)-\(UUID()).\(ext)")
        try bytes.write(to: u, options: .atomic)
        let asset = try await Task.detached { try r.probe(u) }.value
        if let boardID, asset.kind != "audio",
          self.p.storyboard?.shots.contains(where: { $0.id == boardID }) == true
        {
          self.attach(asset, to: boardID)
          self.focusedShot = boardID
          self.page = 4
        } else if self.replaceShot && asset.kind != "audio", let previous = self.current {
          self.p.media.append(asset)
          self.edit {
            $0.asset = asset
            $0.start = 0
            $0.speed = 1
            $0.endSpeed = nil
            $0.seconds =
              asset.kind == "image" ? previous.seconds : min(asset.length, previous.seconds)
          }
          self.replaceShot = false
        } else {
          self.add(
            asset,
            as: action == "Sound effect" ? "Effect" : "Voice"
          )
          if self.placeVoiceHere && asset.kind == "audio",
            let i = self.p.sounds.firstIndex(where: { $0.asset.id == asset.id })
          {
            self.p.sounds[i].offset = self.start
          }
        }
      }
      if let requestID { self.proposals.removeAll { $0.id == requestID } }
      self.stagedID = nil
      self.targetBoardShot = nil
      self.artworkInput = nil
      self.status = "\(a.id) · Done"
    }
  }
}
