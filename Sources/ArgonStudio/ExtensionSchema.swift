import Foundation

/// A Studio extension is a bounded, declarative form. Its only output is a
/// reviewed native draft or a file the editor chooses to save.
struct StudioExtension: Codable, Identifiable, Equatable {
  enum Target: String, Codable, CaseIterable {
    case director, edit, sound, motion, reference, delivery, engine
    var label: String {
      switch self {
      case .director: return "Create brief"
      case .edit: return "Local edit"
      case .sound: return "Sound studio"
      case .motion: return "Motion studio"
      case .reference: return "MCP question"
      case .delivery: return "Delivery workflow"
      case .engine: return "External render job"
      }
    }
  }
  struct Field: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case text, choice, number }
    let id: String
    let label: String
    let kind: Kind
    let sample: String
    var choices: [String]?
    var min: Double?
    var max: Double?
    func checked(_ raw: String) throws -> String {
      let value = raw.trimmingCharacters(in: .whitespaces)
      guard StudioExtension.single(value, max: 650), !value.contains("{{"), !value.contains("}}")
      else {
        throw Failure("Use one line of plain text for " + label + ".")
      }
      switch kind {
      case .choice:
        guard let choices, choices.contains(value) else {
          throw Failure("Choose an option for " + label + ".")
        }
      case .number:
        guard let n = Double(value), n.isFinite, let min, let max, (min...max).contains(n),
          value.range(of: #"^-?[0-9]+(\.[0-9]+)?$"#, options: .regularExpression) != nil
        else { throw Failure("Check the range for " + label + ".") }
      case .text: break
      }
      return value
    }
    func validate() throws {
      guard StudioExtension.slug(id), StudioExtension.single(label, max: 76) else {
        throw Failure("Invalid extension field.")
      }
      switch kind {
      case .choice:
        guard let choices, (2...24).contains(choices.count), Set(choices).count == choices.count,
          choices.allSatisfy({
            StudioExtension.single($0, max: 150) && !$0.contains("{{") && !$0.contains("}}")
          }), min == nil, max == nil
        else { throw Failure("Check extension choices.") }
      case .number:
        guard let min, let max, min.isFinite, max.isFinite, min <= max, min >= -1e9, max <= 1e9,
          choices == nil
        else { throw Failure("Check numeric limits.") }
      case .text:
        guard choices == nil, min == nil, max == nil else {
          throw Failure("Use a plain text field.")
        }
      }
      _ = try checked(sample)
    }
  }

  let schema: Int
  let id: String
  let name: String
  let author: String
  let summary: String
  let target: Target
  let fields: [Field]
  let template: String
  var motion: MotionRecipe?
  var workflow: DeliveryRecipe?
  var seconds: Double?

  static let maxBytes = 65536
  static func slug(_ value: String) -> Bool {
    (1...64).contains(value.utf8.count)
      && value.range(of: #"^[a-z][a-z0-9-]*\z"#, options: .regularExpression) != nil
  }
  static func single(_ value: String, max: Int) -> Bool {
    !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && value.utf8.count <= max
      && value.rangeOfCharacter(from: .newlines) == nil
      && value.range(
        of: #"[\u0000-\u001F\u007F-\u009F\u202A-\u202E\u2066-\u2069]"#, options: .regularExpression)
        == nil
  }
  var samples: [String: String] {
    Dictionary(uniqueKeysWithValues: fields.map { ($0.id, $0.sample) })
  }

  func expand(_ entries: [String: String]) throws -> String {
    guard Set(entries.keys) == Set(fields.map(\.id)) else {
      throw Failure("Fill in the listed fields.")
    }
    var text = template
    for item in fields {
      let token = "{{" + item.id + "}}"
      guard text.contains(token) else { throw Failure("Unused input · " + item.label) }
      let value = try item.checked(entries[item.id] ?? "")
      if target == .edit, item.kind == .text {
        let quoted = "\"" + token + "\""
        guard !text.replacingOccurrences(of: quoted, with: "").contains(token),
          value.rangeOfCharacter(from: CharacterSet(charactersIn: "\"«»“”")) == nil
        else {
          throw Failure(
            "Use a whole double-quoted placeholder and leave quotation marks out of the title.")
        }
      }
      // Refuse unbounded repetition before allocating the substituted string.
      let count = text.components(separatedBy: token).count - 1
      guard count <= 16 else { throw Failure("Too many copies of one input.") }
      text = text.replacingOccurrences(of: token, with: value)
    }
    let limit = target == .reference ? 6000 : (target == .motion ? 220 : 8192)
    guard !text.contains("{{"), !text.contains("}}"), text.utf8.count <= limit,
      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { throw Failure("Check the template length and placeholders.") }
    return text
  }

  static func read(_ data: Data) throws -> Self {
    guard (1...maxBytes).contains(data.count),
      let manifest = try? JSONDecoder().decode(Self.self, from: data),
      let raw = try? JSONSerialization.jsonObject(with: data) as? NSDictionary,
      let canonical = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(manifest))
        as? NSDictionary,
      raw == canonical
    else { throw Failure("Use a Studio extension JSON up to 64 KB with only documented fields.") }
    guard manifest.schema == 1, slug(manifest.id), single(manifest.name, max: 86),
      single(manifest.author, max: 96), single(manifest.summary, max: 600),
      manifest.fields.count <= 12, Set(manifest.fields.map(\.id)).count == manifest.fields.count,
      manifest.template.utf8.count <= 8192,
      manifest.template.split(separator: "\n", omittingEmptySubsequences: false).allSatisfy({
        line in
        line.isEmpty || single(String(line), max: 8192)
      }),
      (manifest.target == .motion) == (manifest.motion != nil),
      (manifest.target == .delivery) == (manifest.workflow != nil),
      (manifest.target == .engine) == (manifest.seconds != nil)
    else { throw Failure("Invalid extension name, target, template or field list.") }
    for field in manifest.fields { try field.validate() }
    if let recipe = manifest.motion, !recipe.valid { throw Failure("Check the motion settings.") }
    if let workflow = manifest.workflow {
      guard workflow.valid, workflow.targets.count <= 12, manifest.fields.isEmpty,
        single(workflow.name, max: 86)
      else { throw Failure("Check the delivery workflow.") }
    }
    if let seconds = manifest.seconds, !(0.5...60).contains(seconds) {
      throw Failure("Choose a duration from 0.5 to 60 seconds.")
    }
    _ = try manifest.expand(manifest.samples)
    return manifest
  }

  static func load(_ file: URL) throws -> Self {
    let metadata = try file.resourceValues(forKeys: [
      .fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey,
    ])
    guard file.isFileURL, metadata.isRegularFile == true, metadata.isSymbolicLink != true,
      let size = metadata.fileSize, (1...maxBytes).contains(size)
    else { throw Failure("Choose a local JSON file up to 64 KB.") }
    let handle = try FileHandle(forReadingFrom: file)
    defer { try? handle.close() }
    return try read(handle.read(upToCount: maxBytes + 1) ?? Data())
  }

  func copy(name: String, values: [String: String]) throws -> Self {
    _ = try expand(values)
    let custom = Self(
      schema: schema, id: "local-" + UUID().uuidString.lowercased(), name: name,
      author: "Local editor", summary: summary, target: target,
      fields: try fields.map { field in
        Field(
          id: field.id, label: field.label, kind: field.kind,
          sample: try field.checked(values[field.id] ?? ""), choices: field.choices, min: field.min,
          max: field.max)
      }, template: template, motion: motion, workflow: workflow, seconds: seconds)
    return try Self.read(custom.json())
  }

  func json() throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    let pretty = try encoder.encode(self)
    return pretty.count <= Self.maxBytes ? pretty : try JSONEncoder().encode(self)
  }

  func job(_ entries: [String: String], ratio: String, edge: Int, fps: Int) throws -> Data {
    guard target == .engine, let seconds, ratios.contains(ratio), rates.contains(fps),
      DeliveryRecipe.Destination.sizes.contains(edge)
    else { throw Failure("Choose a supported external render format.") }
    let text = try expand(entries)
    let size = dimensions(ratio, edge)
    let data: [String: Any] = [
      "schema": 1, "extension": id, "width": size.0, "height": size.1,
      "fps": fps, "seconds": seconds, "brief": text,
      "parameters": entries.mapValues { $0.trimmingCharacters(in: .whitespaces) },
    ]
    return try JSONSerialization.data(
      withJSONObject: data, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
  }
}

struct ExtensionShelf {
  var included: URL
  var installed: URL
  struct Item: Identifiable {
    let manifest: StudioExtension
    let bundled: Bool
    var id: String { manifest.id }
  }
  func list() throws -> (items: [Item], skipped: Int) {
    var items = [Item]()
    var ids = Set<String>()
    var skipped = 0
    for root in [included, installed] where fm.fileExists(atPath: root.path) {
      let files = try fm.contentsOfDirectory(
        at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
      for file in files.filter({ $0.pathExtension.lowercased() == "json" }).sorted(by: {
        $0.lastPathComponent < $1.lastPathComponent
      }) {
        guard let card = try? StudioExtension.load(file),
          file.lastPathComponent == card.id + ".json",
          ids.insert(card.id).inserted
        else {
          skipped += 1
          continue
        }
        items.append(Item(manifest: card, bundled: root == included))
      }
    }
    return (items, skipped)
  }
  func install(_ reviewed: StudioExtension) throws {
    let bytes = try reviewed.json()
    guard try StudioExtension.read(bytes) == reviewed,
      !(try list().items.contains { $0.id == reviewed.id })
    else {
      throw Failure(
        "That identifier is already installed. Use a new ID or remove your earlier copy first.")
    }
    try makeDir(installed)
    let location = installed.appendingPathComponent(reviewed.id + ".json")
    try bytes.write(to: location, options: .withoutOverwriting)
  }
  func remove(_ item: Item) throws {
    guard !item.bundled, StudioExtension.slug(item.id), installed != included else {
      throw Failure("Bundled examples are read-only.")
    }
    let file = installed.appendingPathComponent(item.id + ".json")
    guard try StudioExtension.load(file) == item.manifest else {
      throw Failure("The extension changed. Reload before removing it.")
    }
    try fm.removeItem(at: file)
  }
}
