import Foundation

struct TextModel: Identifiable, Equatable {
  let id, label: String
  let inputPrice, outputPrice: Double?
  let context: Int?
  var details: String {
    var items = [id]
    if let size = context { items.append("\(size) context") }
    if let inputPrice, let outputPrice {
      items.append("$\(number(inputPrice*1e6)) in · $\(number(outputPrice*1e6)) out / 1M tokens")
    }
    return items.joined(separator: "\n")
  }
  func estimate(_ prompt: String, completion: Int) -> Double? {
    guard let rate = inputPrice, let generation = outputPrice else { return nil }
    let tokens = max(1, Int(ceil(Double(prompt.utf8.count) / 3.2)))
    return rate * Double(tokens) + generation * Double(completion)
  }
}
extension Client {
  func directory() async throws -> [TextModel] {
    let addresses: [Provider: String] = [
      .router: "https://openrouter.ai/api/v1/models/user",
      .open: "https://api.openai.com/v1/models",
      .google: "https://generativelanguage.googleapis.com/v1beta/models",
      .claude: "https://api.anthropic.com/v1/models",
    ]
    guard let address = addresses[provider] else {
      throw Failure("Model directory unavailable. Enter a model ID.")
    }
    let options = try await json(request(address))
    return Self.parseModels(options)
  }
  static func parseModels(_ object: Map) -> [TextModel] {
    var seen = Set<String>()
    let list = (object["data"] ?? object["models"]) as? [Map] ?? []
    var parsed = [TextModel]()
    for item in list {
      guard let name = (item["id"] ?? item["name"]) as? String else { continue }
      let id = name.hasPrefix("models/") ? String(name.dropFirst(7)) : name
      if id.isEmpty || id.count > 500 || !seen.insert(id).inserted { continue }
      if let methods = item["supportedGenerationMethods"] as? [String],
        !methods.contains("generateContent")
      {
        continue
      }
      let rates = item["pricing"] as? Map
      func price(_ field: String) -> Double? {
        let x = Double(rates?[field] as? String ?? "") ?? (rates?[field] as? Double)
        guard let v = x, v >= 0, v.isFinite, v < 1e6 else { return nil }
        return v
      }
      let display = (item["displayName"] ?? item["display_name"] ?? item["name"]) as? String ?? id
      parsed.append(
        TextModel(
          id: id, label: display, inputPrice: price("prompt"), outputPrice: price("completion"),
          context: (item["context_length"] ?? item["inputTokenLimit"]) as? Int))
    }
    return parsed.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
  }
}
