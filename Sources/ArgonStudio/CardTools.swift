import SwiftUI
import UniformTypeIdentifiers

let frameRecipes = [
  "mg-chart": 4, "mg-line": 5, "mg-progress": 6, "mg-lower": 7, "mg-ribbon": 7, "vfx-dust": 9,
]
let cameraRecipes = [
  "cam-pan": "Pan right", "cam-tilt": "Tilt down", "cam-track": "Follow left",
  "cam-dolly": "Ease in",
  "cam-retreat": "Ease out", "cam-arc": "Arc pan", "cam-jib": "Rise", "cam-hand": "Handheld",
  "cam-lead": "Follow left", "cam-dollyzoom": "Quick punch", "cam-locked": "Still",
  "cam-roll": "Drift",
  "push": "Slow push", "slide": "Pan left", "rack-focus": "Ease in", "ramp": "Quick punch",
  "float": "Drift",
  "reduced-motion": "Still",
]
let transitionRecipes = [
  "fxcut-shape": "Center reveal", "fxcut-motion": "Slide", "fxcut-blur": "Whip",
  "fxcut-foreground": "Wipe",
  "fxcut-dark": "Dip to black", "fxcut-reflect": "Mirror", "fxcut-iris": "Iris reveal",
  "fxcut-tilt": "Slide up", "fxcut-page": "Page",
  "wipe": "Wipe", "water": "Dissolve", "flip": "Page",
]

extension Studio {
  func resetGallery(_ group: String) {
    selectedCategory = group
    matches = nil
    search = ""
    savedOnly = false
    libraryID = shown.first?.id ?? ""
  }
  func cardAction(_ r: Resource) -> String? {
    if frameRecipes[r.id] != nil { return "Open motion studio" }
    if grades.contains(r.title) { return "Apply grade" }
    if r.category == "Music" { return "Find songs" }
    if r.category == "Hooks" { return "Set selected caption" }
    if r.category == "Caption styles" || r.category == "Typography" { return "Use text style" }
    if r.id.hasPrefix("transition-") { return "Apply transition" }
    if r.id.hasPrefix("native-") { return "Apply motion" }
    if let motion = cameraRecipes[r.id] { return "Try " + motion }
    if let cut = transitionRecipes[r.id] { return "Try " + cut }
    if r.category == "Motion graphics" { return "Add editable graphic" }
    if let fx = ["vfx-dust": "Film dust", "vfx-fog": "Haze", "vfx-glow": "Bloom"][r.id] {
      return "Apply " + fx
    }
    return nil
  }
  func applyCard(_ r: Resource) {
    if let style = frameRecipes[r.id] {
      openMotion(style, text: style == 9 ? "" : r.demo.title)
      return
    }
    if r.category == "Music" {
      page = 3
      trackFilter(r.id == "music-persian" ? "Iranian artists" : "Social")
      if r.prompt.contains("Suggest dated") {
        trackMood =
          TrackRecord.moods.first { r.prompt.localizedCaseInsensitiveContains($0) } ?? "Any edit"
      }
      return
    }
    if ["Caption styles", "Typography"].contains(r.category) {
      var q = p
      q.burn = true
      q.captionDesign = r.id
      q.font =
        ["serif", "quote", "cap-quiet"].contains(r.id)
        ? "Georgia-Bold"
        : ["mono", "chapters"].contains(r.id)
          ? "Menlo-Bold"
          : ["fa-dialogue", "cap-fa", "fa-mixed", "fa-learning"].contains(r.id)
            ? "GeezaPro-Bold" : "AvenirNext-Bold"
      q.position = ["cover", "quote", "cap-block", "chapters"].contains(r.id) ? 0.49 : 0.81
      q.subtitleSize =
        ["kinetic", "cover", "chapters", "cap-block"].contains(r.id)
        ? 1.48 : r.id == "cap-quiet" ? 0.78 : 1
      q.backdrop = [
        "cap-box", "cap-dual", "cap-label", "cap-access", "cap-inset", "cap-block", "contrast",
        "lower-third",
      ].contains(r.id)
      p = q
    } else if r.category == "Motion graphics" {
      var layer = Layer(text: r.demo.title, start: start, duration: min(3, current?.seconds ?? 3))
      layer.design = r.id
      layer.size = 0.33
      layer.y = r.id == "mg-lower" ? 0.8 : 0.55
      layer.endY = layer.y - 0.06
      layer.x = r.id == "mg-ribbon" ? 0.26 : 0.5
      p.layers.append(layer)
      inspector = 3
      hideInspector = false
      page = 0
      status = "Editable text layer added. Change the title and timing under Layers."
      return
    } else {
      edit { clip in
        if grades.contains(r.title) {
          clip.grade = r.title
        } else if let effect = ["vfx-dust": "Film dust", "vfx-fog": "Haze", "vfx-glow": "Bloom"][
          r.id]
        {
          clip.tone.effect = effect
        } else if r.category == "Hooks" {
          clip.caption = r.title
        } else if r.id.hasPrefix("native-") {
          clip.motion = r.title
        } else if r.id.hasPrefix("transition-") {
          clip.transition = r.title
        } else if let motion = cameraRecipes[r.id] {
          clip.motion = motion
        } else if let cut = transitionRecipes[r.id] {
          clip.transition = cut
        }
      }
    }
    page = 0
    inspector = 1
    hideInspector = false
    status = "Updated · Preview the cut to see the render"
  }
  func useAsDirection(_ r: Resource) {
    creativePrompt = [
      r.prompt, p.brief.isEmpty ? "" : p.brief, "Example · " + r.demo.title,
      r.demo.beats.joined(separator: " "),
    ].filter { !$0.isEmpty }.joined(separator: "\n")
    if p.allowed.contains(Provider.codexCLI.id) { creativeModel = Provider.codexCLI.id }
    reviseMode = false
    if r.category == "Music" {
      trackRegion = p.destination
      page = 3
      return
    }
    page = 4
  }
  func makeExample(_ r: Resource) {
    let demo = r.demo
    let all = library.filter { $0.category == r.category }
    let n = all.firstIndex(where: { $0.id == r.id }) ?? 0
    let sets = [
      "Art styles": "art", "Characters": "character", "Animation": "anim", "Lighting": "light",
      "Cinematography": "shot", "Composition": "comp", "Environments": "env",
    ]
    let sequence = demo.beats.enumerated().map { i, beat -> ShotIdea in
      let grade = grades.contains(r.title) ? r.title : "Original"
      let motion =
        r.id.hasPrefix("native-")
        ? r.title : cameraRecipes[r.id] ?? ["Push in", "Still", "Pull out"][i % 3]
      let transition =
        r.id.hasPrefix("transition-") ? r.title : transitionRecipes[r.id] ?? "Dissolve"
      let plate =
        sets[r.category].map { $0 + "-" + String(format: "%02d", n + 1) }
        ?? Storyboard.reference(beat + " " + r.title, index: i)
      let subtitle = r.category == "Hooks" ? (i == 0 ? r.title : "") : ""
      return ShotIdea(
        title: beat, caption: subtitle, keywords: String(beat.prefix(95)),
        seconds: [2.5, 3.2, 3.3][i % 3], grade: grade, camera: motion,
        transition: i == 0 ? "Cut" : transition, plate: plate)
    }
    let board = Storyboard(brief: r.prompt, title: demo.title, ratio: p.ratio, shots: sequence)
    guard board.valid else {
      error = "Check the example's three shot directions."
      return
    }
    creativePrompt = r.prompt
    setBoard(board)
    status = "Three editable example shots · Replace the draft stills with your media"
  }
  func appendExample(_ r: Resource) {
    guard r.movie != nil else { return }
    let clip = Asset(path: "preview:" + (r.previewID ?? r.id), kind: "video", length: 3.6)
    add(clip)
    page = 0
    status = "Added a silent 640 × 360 reference preview"
  }
  func exportCards(_ rows: [Resource]) {
    guard !rows.isEmpty else { return }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.json]
    panel.nameFieldStringValue = "Argon library pack.json"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      let exported = rows.map { source -> Resource in
        var r = source
        r.id = UUID().uuidString
        r.previewID = source.previewID ?? source.id
        r.category = "Shared · " + source.category
        return r
      }
      try write(exported, to: url)
      status = "Exported \(rows.count) editable cards"
    } catch { self.error = error.localizedDescription }
  }
  func addCards(_ rows: [Resource]) throws {
    var used = Set(library.map(\.id))
    guard !rows.isEmpty else { throw Failure("The pack is empty.") }
    for r in rows {
      guard r.validForPack, used.insert(r.id).inserted else {
        throw Failure("Invalid or duplicate entry · " + r.title)
      }
    }
    if !test {
      try makeDir(packs)
      try write(rows, to: packs.appendingPathComponent(UUID().uuidString + ".json"))
    }
    library += rows
    resetGallery(rows[0].category)
    libraryID = rows[0].id
    status = "Added \(rows.count) cards"
  }
  func inspireMore() {
    let question = NSAlert()
    question.messageText = "Add directions to \(selectedCategory)"
    question.informativeText =
      "Choose a theme. Codex will propose a set of examples to review before you add them."
    let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 337, height: 27))
    input.stringValue = search.isEmpty ? p.brief : search
    input.placeholderString = "e.g. an atmospheric product launch"
    question.accessoryView = input
    question.addButton(withTitle: "Generate with Codex")
    question.addButton(withTitle: "Cancel")
    guard keys.contains("Codex"), p.allowed.contains("Codex") else {
      providerChoice = .codexCLI
      page = 2
      status = "Enable Codex for this project to add AI suggestions."
      return
    }
    guard question.runModal() == .alertFirstButtonReturn else { return }
    let group = selectedCategory
    let request = """
      Create six original, distinct, usable \(group) examples for the theme below. No music or audio generation, no lyrics, no downloads, no factual rankings or platform rules. If the topic is music, discuss edit ideas for supplied tracks only. Output JSON only without markup. Use English unless a content example explicitly requests another language. Return this exact shape:
      [{"title":"name","detail":"short intent","prompt":"concrete application directions","example":{"title":"mini project","beats":["action one","action two","action three"],"fa":""}}]
      Theme: \(input.stringValue)
      """
    let model = config(.codexCLI).model
    startJob("Exploring \(group)") { runner in
      struct Suggestion: Decodable {
        var title, detail, prompt: String
        var example: CreativeExample
      }
      let raw = try await Task.detached {
        try runner.appServer(.turn, prompt: request, model: model).reply
      }.value
      self.history.add("Library · " + group, request, raw)
      guard let a = raw.firstIndex(of: "["), let b = raw.lastIndex(of: "]"), a < b,
        let items = try? JSONDecoder().decode([Suggestion].self, from: Data(raw[a...b].utf8))
      else { throw Failure("No usable cards. Review the raw answer in History.") }
      let list = items.prefix(24).map { v in
        Resource(
          id: UUID().uuidString, category: group, title: v.title, detail: v.detail,
          prompt: v.prompt, url: "", colors: [], example: v.example)
      }.filter(\.validForPack)
      guard !list.isEmpty else {
        throw Failure("No valid examples. The answer is saved in History.")
      }
      let ask = NSAlert()
      ask.messageText = "Save \(list.count) new cards locally?"
      ask.informativeText = list.map { $0.title + " · " + String($0.detail.prefix(64)) }.joined(
        separator: "\n")
      ask.addButton(withTitle: "Save cards")
      ask.addButton(withTitle: "Cancel")
      guard ask.runModal() == .alertFirstButtonReturn else {
        self.status = "Drafts available in History"
        return
      }
      try self.addCards(list)
    }
  }
}
extension Resource {
  var validForPack: Bool {
    let u = URL(string: url)
    guard !id.isEmpty, id.range(of: #"^[a-zA-Z0-9_-]{1,128}$"#, options: .regularExpression) != nil,
      !id.hasPrefix("native-"), !id.hasPrefix("transition-"),
      !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, title.count < 400,
      !category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, category.count <= 100,
      !detail.isEmpty, !prompt.isEmpty, detail.count <= 4096, prompt.count <= 16000,
      url.isEmpty
        || (u?.scheme == "https" && u?.host != nil && u?.user == nil && u?.password == nil),
      colors.count <= 20,
      colors.allSatisfy({ $0.range(of: #"^#[0-9A-Fa-f]{6}$"#, options: .regularExpression) != nil })
    else { return false }
    if let example {
      return example.beats.count == 3 && !example.title.isEmpty
        && example.beats.allSatisfy { !$0.isEmpty && $0.count < 512 }
    }
    return true
  }
}
struct CardEditor: View {
  @EnvironmentObject var s: Studio
  @Environment(\.dismiss) var dismiss
  @State var card: Resource
  @State private var example: CreativeExample
  @State private var error = ""
  init(card: Resource) {
    _card = State(initialValue: card)
    _example = State(
      initialValue: card.example ?? CreativeExample(title: "", beats: ["", "", ""], fa: ""))
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("New library card").font(.title.bold())
      TextField("Category · enter a new name to create one", text: $card.category)
      TextField("Name", text: $card.title)
      TextField("Short description", text: $card.detail)
      TextField("Direction or prompt", text: $card.prompt, axis: .vertical).lineLimit(2...5)
      Text("Worked example").kicker()
      TextField("Example title", text: $example.title)
      ForEach(0..<3, id: \.self) { n in TextField("Step \(n+1)", text: $example.beats[n]) }
      TextField("Optional Persian content", text: $example.fa)
      TextField("Optional HTTPS reference", text: $card.url)
      if !error.isEmpty { Text(error).font(.callout).foregroundStyle(.orange) }
      HStack {
        Spacer()
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Save card") {
          card.example = example
          do {
            try s.addCards([card])
            dismiss()
          } catch { self.error = error.localizedDescription }
        }.keyboardShortcut(.defaultAction)
      }
    }.frame(width: 462).padding(24)
  }
}
