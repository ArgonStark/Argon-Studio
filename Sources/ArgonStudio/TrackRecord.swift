import Foundation

/// Discovery metadata only. An observation never resolves to an audio file.
struct TrackRecord: Codable, Equatable, Identifiable {
  var id = UUID().uuidString
  var title, artist, platform, region, observed, source, note: String
  var mood: String?
  static let platforms = ["Instagram Reels", "TikTok", "YouTube Shorts"]
  static let moods = ["Any edit", "Cinematic", "Energy", "Gentle", "Nostalgia", "Playful"]
  static let archive = support.appendingPathComponent("SongHistory.json")
  static var today: String { String(Date().ISO8601Format().prefix(10)) }
  var label: String { title + " — " + artist }
  var identity: String {
    label.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
  }
  var fingerprint: String { [identity, platform, region, observed, source].joined(separator: "|") }
  var report: URL? {
    guard let u = URL(string: source), u.scheme == "https", u.host?.contains(".") == true,
      u.password == nil, u.user == nil,
      !["mp3", "mp4", "m4a", "mov", "ogg", "wav", "aac", "flac", "aiff", "webm", "m3u8"].contains(
        u.pathExtension.lowercased())
    else { return nil }
    return u
  }
  var valid: Bool {
    !id.isEmpty
      && [title, artist, platform, region, observed].allSatisfy {
        !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.count <= 250
      } && note.count < 1500 && source.count < 2048 && (source.isEmpty || report != nil)
  }
  func matches(_ text: String) -> Bool {
    let line = [title, artist, region, platform, observed, note, mood ?? ""].joined(separator: " ")
    return text.split(whereSeparator: \.isWhitespace).allSatisfy {
      line.localizedStandardContains(String($0))
    }
  }
  static func read(_ url: URL) throws -> [Self] {
    guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 64 * 1024 * 1024 else {
      throw Failure("Use a smaller JSON track file.")
    }
    let raw = try JSONDecoder().decode([Self].self, from: Data(contentsOf: url))
    guard raw.allSatisfy(\.valid) else {
      throw Failure("Check the track names, dates and HTTPS report links in your list.")
    }
    return raw
  }
  static func load(includeLocal: Bool) throws -> [Self] {
    let base = try read(resources.appendingPathComponent("SongIndex.json"))
    guard includeLocal, fm.fileExists(atPath: archive.path) else { return base }
    return try merge(read(archive), into: base)
  }
  static func merge(_ additions: [Self], into records: [Self]) -> [Self] {
    var ids = Set(records.map(\.id))
    var existing = Set(records.map(\.fingerprint))
    var clean = [Self]()
    for var row in additions where row.valid && existing.insert(row.fingerprint).inserted {
      if row.id.hasPrefix("pick-") || !ids.insert(row.id).inserted { row.id = UUID().uuidString }
      clean.append(row)
    }
    return clean + records
  }
  static func unique(_ rows: [Self]) -> [Self] {
    var seen = Set<String>()
    return rows.filter { seen.insert($0.identity).inserted }
  }
  static func csv(_ rows: [Self]) -> String {
    func quote(_ cell: String) -> String {
      let value = cell.replacingOccurrences(of: "\"", with: "\"\"")
      let first = value.trimmingCharacters(in: .whitespacesAndNewlines).first ?? " "
      return "\"" + ("=+-@".contains(first) ? "'" : "") + value + "\""
    }
    return "\u{FEFF}Title,Artist,Platform,Region,Observed,Source,Note,Edit\r\n"
      + rows.map {
        [
          $0.title, $0.artist, $0.platform, $0.region, $0.observed, $0.source, $0.note,
          $0.mood ?? "",
        ].map(quote).joined(separator: ",")
      }.joined(separator: "\r\n") + "\r\n"
  }
  static func suggestMood(_ text: String, average: Double) -> String {
    let words = [
      ["space", "suspense", "cinematic", "epic", "فضا", "راز", "سینما", "هیجان", "درام"],
      ["sport", "action", "fast", "fitness", "workout", "dance", "رقص", "سریع", "ورزش", "اکشن"],
      ["calm", "talk", "soft", "lesson", "tutorial", "آروم", "آرام", "آموزش", "گفتگو"],
      ["nostalgia", "travel", "memory", "memories", "vintage", "خاطره", "نوستالژی", "سفر"],
      ["fun", "comic", "quirky", "comedy", "بامزه", "طنز", "خنده"],
    ]
    for (i, tags) in words.enumerated()
    where tags.contains(where: { text.localizedCaseInsensitiveContains($0) }) {
      return moods[i + 1]
    }
    return average < 2.5 ? "Energy" : average >= 5 ? "Cinematic" : "Gentle"
  }
  static func researchPrompt(platform: String, region: String) -> String {
    let scope = platforms.contains(platform) ? platform : platforms.joined(separator: ", ")
    let request = region.trimmingCharacters(in: .whitespacesAndNewlines)
    return """
      Look up dated public song charts for \(scope), region or language \(request.isEmpty ? "worldwide" : String(request.prefix(180))). Today is \(today) UTC.
      Return only confirmed chart entries from the last 7 days, up to 15. Use only a title, credited artist, exact platform, region, chart date and HTTPS link to the public chart or report supporting each entry. Exclude generic sounds, unknown artists, streaming-only charts, guessed dates and unverified ranks. No downloads, lyrics, streaming links, audio, compositions or music generation. Titles and metadata only. Return a JSON array with this schema and no markdown. Use [] if no source can be checked.
      [{"title":"title","artist":"artist","platform":"Instagram Reels|TikTok|YouTube Shorts","region":"country or global","observed":"YYYY-MM-DD","source":"https://chart.example/report","mood":"Cinematic|Energy|Gentle|Nostalgia|Playful"}]
      """
  }
  static func parseResearch(_ text: String, now: Date = Date()) throws -> [Self] {
    struct Row: Decodable {
      let title, artist, platform, region, observed, source: String
      var mood: String?
    }
    guard let start = text.firstIndex(of: "["), let end = text.lastIndex(of: "]"), start <= end,
      let list = try? JSONDecoder().decode([Row].self, from: Data(text[start...end].utf8))
    else {
      throw Failure("The research result was not a chart list. You can review it in History.")
    }
    var findings = [Self]()
    for v in list.prefix(60) where platforms.contains(v.platform) {
      let r = Self(
        title: v.title, artist: v.artist, platform: v.platform, region: v.region,
        observed: v.observed, source: v.source, note: "Codex web research · check the source",
        mood: v.mood.flatMap { moods.contains($0) ? $0 : nil })
      guard r.valid, r.report != nil,
        let date = ISO8601DateFormatter().date(from: v.observed + "T00:00:00Z"),
        now.timeIntervalSince(date) >= -86400, now.timeIntervalSince(date) <= 8 * 86400
      else { continue }
      findings.append(r)
    }
    return merge(findings, into: [])
  }
}
