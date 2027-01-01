import Foundation

/// The only fields retained from provider billing metadata are nonnegative,
/// bounded numbers. Provider responses, credentials and prompts stay out of this log.
struct ReportedUsage: Codable, Equatable {
  var input: Int?
  var output: Int?
  var total: Int?
  var credits: Double?
  var mediaSeconds: Double?
  var empty: Bool {
    input == nil && output == nil && total == nil && credits == nil && mediaSeconds == nil
  }
  static func checked(_ value: Any?) -> Double? {
    guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
    let v = n.doubleValue
    return v.isFinite && (0...1e12).contains(v) ? v : nil
  }
  static func count(_ value: Any?) -> Int? {
    guard let v = checked(value), v.rounded() == v else { return nil }
    return Int(v)
  }
  static func parse(_ payload: [String: Any], from source: Provider) -> Self {
    let record = (payload["response"] as? Client.Map) ?? payload
    guard let use = (record["usage"] ?? record["usageMetadata"]) as? Client.Map else {
      return Self()
    }
    let turns = source == .router ? use["deferred_tools_details"] as? Client.Map : nil
    let tokens = turns ?? use
    var input = count(
      tokens["input_tokens"] ?? tokens["prompt_tokens"] ?? tokens["promptTokenCount"])
    if source == .claude, let raw = input {
      input =
        raw + (count(tokens["cache_read_input_tokens"]) ?? 0)
        + (count(tokens["cache_creation_input_tokens"]) ?? 0)
    }
    let output = count(
      tokens["output_tokens"] ?? tokens["completion_tokens"] ?? tokens["candidatesTokenCount"])
    let total = count(tokens["total_tokens"] ?? tokens["totalTokenCount"])
    return ReportedUsage(
      input: input, output: output, total: total ?? input.flatMap { i in output.map { i + $0 } },
      credits: source == .router ? checked(use["cost"]) : nil, mediaSeconds: checked(use["seconds"])
    )
  }
}

struct UsageEntry: Codable, Equatable, Identifiable {
  enum Status: String, Codable {
    case pending = "Unconfirmed"
    case received = "Received"
    case uncertain = "Check provider"
  }
  var id = UUID()
  let project: UUID
  var date = Date()
  let provider: Provider
  let action: String
  let reserved: Double
  let characters: Int
  var status = Status.pending
  var usage = ReportedUsage()

  static func csv(_ rows: [Self]) -> String {
    let format = ISO8601DateFormatter()
    let header =
      "utc,provider,action,status,estimate_usd,input_characters,reported_input_tokens,reported_output_tokens,reported_total_tokens,reported_openrouter_credits,reported_seconds"
    func safe(_ text: String) -> String {
      let deny = ["=", "+", "-", "@", "\t", "\n", "\r"]
      let cleaned = text.replacingOccurrences(of: "\"", with: "\"\"")
      return "\"" + (deny.contains(where: cleaned.hasPrefix) ? "'" : "") + cleaned + "\""
    }
    func value<T>(_ x: T?) -> String { x.map { String(describing: $0) } ?? "" }
    let lines = rows.map { row in
      let m = row.usage
      return [
        format.string(from: row.date), safe(row.provider.id), safe(row.action),
        safe(row.status.rawValue),
        String(row.reserved), String(row.characters), value(m.input), value(m.output),
        value(m.total), value(m.credits), value(m.mediaSeconds),
      ].joined(separator: ",")
    }
    return ([header] + lines).joined(separator: "\r\n") + "\r\n"
  }
}

/// A snapshot of limits has a scope and retrieval time. It is never applied
/// to the project's local budget, even if the same key is used for all work.
struct AccountSnapshot: Equatable {
  let provider: Provider
  var seen = Date()
  let lines: [String]
  static func parse(_ response: Client.Map, provider: Provider) throws -> Self {
    var lines = [String]()
    switch provider {
    case .router:
      let data = response["data"] as? Client.Map ?? [:]
      for (field, label) in [
        ("usage", "Lifetime key usage"), ("usage_daily", "Today UTC"), ("usage_weekly", "Week UTC"),
        ("usage_monthly", "Month UTC"), ("limit", "Key limit"),
        ("limit_remaining", "Remaining key limit"),
      ] {
        if let v = ReportedUsage.checked(data[field]) {
          lines.append(label + " · " + String(format: "%.4f credits", v))
        }
      }
      if let reset = data["limit_reset"] as? String, ["daily", "weekly", "monthly"].contains(reset)
      {
        lines.append("Key cap resets " + reset)
      }
      if !lines.isEmpty && data["limit"] is NSNull { lines.append("No cap set on this key") }
    case .eleven:
      if let used = ReportedUsage.count(response["character_count"]),
        let cap = ReportedUsage.count(response["character_limit"])
      {
        lines.append("Character usage · \(used.formatted()) of \(cap.formatted())")
        lines.append("Remaining in plan · \(max(0,cap-used).formatted())")
      }
      if let next = ReportedUsage.checked(response["next_character_count_reset_unix"]), next > 0,
        next < 32_503_680_000
      {
        lines.append(
          "Plan reset · "
            + Date(timeIntervalSince1970: next).formatted(date: .abbreviated, time: .shortened))
      }
    default: break
    }
    guard !lines.isEmpty else { throw Failure("This key did not return usable account counters.") }
    return AccountSnapshot(provider: provider, lines: lines)
  }
  var text: String {
    (lines + ["Updated " + seen.formatted(date: .abbreviated, time: .shortened)]).joined(
      separator: "\n")
  }
}
extension Client {
  func accountCounters() async throws -> AccountSnapshot {
    let url: String
    switch provider {
    case .router: url = "https://openrouter.ai/api/v1/key"
    case .eleven: url = "https://api.elevenlabs.io/v1/user/subscription"
    default: throw Failure("Usage snapshots are unavailable for this service.")
    }
    return try await AccountSnapshot.parse(json(request(url)), provider: provider)
  }
  func report(_ result: Map) async {
    guard let onUsage else { return }
    let usage = ReportedUsage.parse(result, from: provider)
    if !usage.empty { await onUsage(usage) }
  }
}

/// A scenario is a planning aid. It cannot authorize tools, change the budget
/// or submit a request. Rates are explicit so negotiated plans can be used.
struct ProductionForecast: Equatable {
  var images = 0, videos = 0, voices = 0, effects = 0
  var takes = 1
  var imageRate = 0.0, videoRate = 0.0, voiceRate = 0.0, effectRate = 0.0, extra = 0.0
  var valid: Bool {
    [images, videos, voices, effects].allSatisfy { (0...10000).contains($0) }
      && (1...25).contains(takes)
      && [imageRate, videoRate, voiceRate, effectRate, extra].allSatisfy {
        $0.isFinite && (0...1e6).contains($0)
      }
  }
  var attempts: Int { (images + videos) * takes + voices + effects }
  var total: Double {
    (Double(images) * imageRate + Double(videos) * videoRate) * Double(takes)
      + Double(voices) * voiceRate + Double(effects) * effectRate + extra
  }
  var unpriced: Int {
    (imageRate == 0 ? images * takes : 0) + (videoRate == 0 ? videos * takes : 0)
      + (voiceRate == 0 ? voices : 0) + (effectRate == 0 ? effects : 0)
  }
  static func remaining(_ p: Project) -> Self {
    let done = Set(p.sounds.compactMap(\.generatedCue))
    let cues = (p.soundDraft ?? []).filter { $0.enabled && !done.contains($0.id) }
    let ready = Set(p.media.filter { !$0.bundled && $0.kind != "audio" }.map(\.id))
    let missing =
      p.storyboard?.shots.filter { $0.assetID.map(ready.contains) != true }.count
      ?? p.clips.filter { $0.asset.bundled }.count
    return Self(
      images: missing, voices: cues.filter { $0.kind == .speech }.count,
      effects: cues.filter { $0.kind == .effect }.count)
  }
}
