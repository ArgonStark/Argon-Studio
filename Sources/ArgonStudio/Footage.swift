import Foundation

/// A download is allowed only after the media API has identified a silent video
/// stream. Never use a model-supplied URL as a media source.
struct StockShot: Identifiable, Equatable {
  var id: String
  var credit: MediaCredit
  var media: URL
  var thumbnail: URL?
  var width: Int, height: Int, duration: Double, approxBytes: Int
  var priority: Double
  var isShareAlike: Bool { credit.license.uppercased().contains("BY-SA") }
}
extension MediaCredit {
  // Producers often publish labels, captions and clean plates as separate files.
  // Match these variants for automatic assembly, but keep them selectable by hand.
  var footageFamily: String {
    let key = title.lowercased()
      .replacingOccurrences(
        of:
          #"\b(?:(?:no|without|with)[ -]?)?(labels?|captions?|annotations?|subtitles?|portrait|landscape|horizontal|vertical|square|cropped)\b"#,
        with: " ", options: .regularExpression
      )
      .replacingOccurrences(of: #"[^\p{L}\p{N}]+"#, with: " ", options: .regularExpression)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return key.isEmpty ? source : platform + "|" + author + "|" + key
  }
}
enum StockPolicy: String, CaseIterable, Identifiable {
  case open = "Public domain & CC0"
  case attribution = "Also CC BY"
  case shareAlike = "Also CC BY-SA"
  var id: String { rawValue }
  func permits(_ label: String) -> Bool {
    let v = label.lowercased().trimmingCharacters(in: .whitespaces)
    if ["cc0", "cc0 1.0", "public domain", "pd", "public domain mark 1.0"].contains(v) {
      return true
    }
    guard self != .open else { return false }
    if v.range(of: #"^cc by (1\.0|2\.0|2\.5|3\.0|4\.0)$"#, options: .regularExpression) != nil {
      return true
    }
    return self == .shareAlike
      && v.range(of: #"^cc by-sa (1\.0|2\.0|2\.5|3\.0|4\.0)$"#, options: .regularExpression) != nil
  }
}
struct FootageSearch {
  typealias Map = [String: Any]
  static let transferLimit = 64_000_000
  static let batchLimit = 240_000_000
  static let agent = "ArgonStudio/0.2 (macOS desktop editor, on-demand Commons video research)"
  var session = Client.secure
  static func sourceURL(_ s: String) -> URL? {
    guard let url = URL(string: s), url.scheme == "https", url.host == "upload.wikimedia.org",
      url.port == nil, url.user == nil, url.password == nil, url.fragment == nil,
      url.path.hasPrefix("/wikipedia/commons/"),
      ["webm", "ogv", "mov", "mp4"].contains(url.pathExtension.lowercased())
    else { return nil }
    return url
  }
  static func queryText(_ input: String) throws -> String {
    let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed.count <= 100, !trimmed.contains("@"), !trimmed.contains("://"),
      !trimmed.contains("/"), !trimmed.contains("\\"),
      trimmed.range(
        of:
          #"(?:\bsk-|\bapi[_ -]?key\b|password|token=|\b(?:music|song|soundtrack|lyrics|karaoke|concert)\b|آهنگ|موسیقی)"#,
        options: [.regularExpression, .caseInsensitive]) == nil
    else {
      throw Failure("Use short visual keywords without paths, account details or music requests.")
    }
    let text = trimmed.components(
      separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted
    ).joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    guard !text.isEmpty else { throw Failure("Enter visual keywords for this shot.") }
    return text
  }
  static func commonsURL(_ path: String, _ fields: [(String, String)]) throws -> URL {
    var c = URLComponents()
    c.scheme = "https"
    c.host = "commons.wikimedia.org"
    c.path = path
    c.queryItems = fields.map { URLQueryItem(name: $0.0, value: $0.1) }
    guard let u = c.url else { throw Failure("Could not form search request.") }
    return u
  }
  func get(_ url: URL) async throws -> Map {
    var r = URLRequest(url: url, timeoutInterval: 30)
    r.setValue(Self.agent, forHTTPHeaderField: "User-Agent")
    r.setValue("application/json", forHTTPHeaderField: "Accept")
    for attempt in 0...2 {
      try Task.checkCancellation()
      let (data, reply) = try await session.data(for: r)
      let status = (reply as? HTTPURLResponse)?.statusCode ?? 0
      if [429, 502, 503, 504].contains(status), attempt < 2 {
        let delay =
          Int((reply as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After") ?? "")
          ?? (attempt + 1) * 2
        if delay > 15 { break }
        try await Task.sleep(nanoseconds: UInt64(max(1, delay)) * 1_000_000_000)
        continue
      }
      guard status == 200, data.count < 14_000_000,
        let a = try JSONSerialization.jsonObject(with: data) as? Map
      else { throw Failure("Commons search returned HTTP \(status).") }
      if let message = (a["error"] as? Map)?["code"] as? String {
        if message.contains("too-busy"), attempt < 2 {
          try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 1_000_000_000)
          continue
        }
        throw Failure("Commons search · \(message)")
      }
      return a
    }
    throw Failure("Commons is busy. Please retry after the current rate limit expires.")
  }
  func search(
    _ keywords: String, seconds: Double, portrait: Bool, policy: StockPolicy = .attribution
  ) async throws -> [StockShot] {
    let query = try Self.queryText(keywords)
    let url = try Self.commonsURL(
      "/w/rest.php/v1/search/page", [("q", "filetype:video \(query)"), ("limit", "24")])
    let search = try await get(url)
    let pages = search["pages"] as? [Map] ?? []
    let ids = pages.compactMap { ($0["id"] as? Int).map(String.init) }
    guard !ids.isEmpty else { return [] }
    let infoURL = try Self.commonsURL(
      "/w/api.php",
      [
        ("action", "query"), ("pageids", ids.joined(separator: "|")), ("prop", "videoinfo"),
        ("viprop", "url|size|extmetadata|derivatives|metadata"), ("viurlwidth", "320"),
        ("viextmetadatafilter", "Artist|LicenseShortName|LicenseUrl|Restrictions|Attribution"),
        ("format", "json"), ("formatversion", "2"),
      ])
    let data = try await get(infoURL)
    let results = (data["query"] as? Map)?["pages"] as? [Map] ?? []
    return results.compactMap { row -> StockShot? in
      let index = ids.firstIndex(of: String(row["pageid"] as? Int ?? 0)) ?? 24
      return Self.parse(
        row, rank: index, query: query, seconds: seconds, portrait: portrait, policy: policy)
    }.sorted { $0.priority > $1.priority }
  }
  static func plainText(_ input: String) -> String {
    var txt = input.replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
    for (a, b) in [
      ("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&#39;", "'"), ("&quot;", "\""),
      ("&amp;", "&"),
    ] {
      txt = txt.replacingOccurrences(of: a, with: b)
    }
    return String(txt.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(600))
  }
  static func parse(
    _ row: Map, rank: Int, query: String, seconds: Double, portrait: Bool, policy: StockPolicy
  ) -> StockShot? {
    guard let id = row["pageid"] as? Int,
      let info = (row["videoinfo"] as? [Map])?.first,
      let metadata = info["metadata"] as? [Map],
      metadata.contains(where: { ($0["name"] as? String) == "video" }),
      !metadata.contains(where: { ["audio", "error"].contains($0["name"] as? String ?? "") }),
      let ext = info["extmetadata"] as? Map,
      let duration = info["duration"] as? Double, duration >= 0.75, duration <= 600,
      let w = info["width"] as? Int, let h = info["height"] as? Int, w >= 160, h >= 90, w <= 16384,
      h <= 16384,
      let raw = row["title"] as? String, raw.hasPrefix("File:"),
      let page = info["descriptionurl"] as? String, let canonical = URL(string: page),
      canonical.scheme == "https", canonical.host == "commons.wikimedia.org",
      canonical.user == nil, canonical.password == nil
    else { return nil }
    func field(_ key: String) -> String { plainText((ext[key] as? Map)?["value"] as? String ?? "") }
    let license = field("LicenseShortName")
    let restrictions = field("Restrictions")
    let author = field("Attribution").isEmpty ? field("Artist") : field("Attribution")
    let link = field("LicenseUrl")
    guard restrictions.isEmpty, policy.permits(license),
      !license.uppercased().contains("BY")
        || (!author.isEmpty && link.contains("creativecommons.org/"))
    else { return nil }
    let name = (String(raw.dropFirst(5)) as NSString).deletingPathExtension.replacingOccurrences(
      of: "_", with: " ")
    guard
      name.range(
        of:
          #"\b(song|music|lyrics|concert|trailer|karaoke|official video|soundtrack|nsfw|uncensored|porn|nude|execution|gore)\b"#,
        options: [.regularExpression, .caseInsensitive]) == nil
    else { return nil }
    struct Rendition { var url: URL, w: Int, h: Int, size: Int, score: Double }
    var options = [Rendition]()
    func consider(_ location: String, _ width: Int, _ height: Int, _ size: Int) {
      guard let url = sourceURL(location), size > 0, size <= transferLimit, width >= 160,
        height >= 90, width <= 4096, height <= 4096
      else { return }
      let score =
        min(1.0, Double(min(width, height)) / 1080.0) * 3 - Double(size) / Double(transferLimit)
      options.append(.init(url: url, w: width, h: height, size: size, score: score))
    }
    consider(info["url"] as? String ?? "", w, h, info["size"] as? Int ?? 0)
    for d in (info["derivatives"] as? [Map]) ?? [] {
      guard let url = d["src"] as? String, let dw = d["width"] as? Int,
        let dh = d["height"] as? Int,
        let bandwidth = d["bandwidth"] as? Int, bandwidth > 0, bandwidth < 1_000_000_000
      else { continue }
      consider(url, dw, dh, Int(Double(bandwidth) * duration / 8 * 1.04))
    }
    guard let best = options.max(by: { $0.score < $1.score }) else { return nil }
    var score = (24.0 - Double(rank)) / 10.0 + best.score
    score += (h > w) == portrait ? 2 : 0
    score += duration >= seconds ? 3 : -1
    if name.range(
      of: #"\b(labels?|subtitles?|annotations?)\b"#,
      options: [.regularExpression, .caseInsensitive]) != nil
      && !query.lowercased().contains("label")
    {
      score -= 1.2
    }
    score += StockPolicy.open.permits(license) ? 1.5 : 0
    for term in query.split(separator: " ")
    where name.localizedCaseInsensitiveContains(String(term)) { score += 1.7 }
    let credit = MediaCredit(
      title: name, author: author.isEmpty ? "See source page" : author,
      platform: "Wikimedia Commons", source: page, license: license, licenseURL: link,
      modifications: "Edited for length, framing and color. Video only.")
    let thumb = URL(string: info["thumburl"] as? String ?? "")
    let thumbnail = thumb.flatMap { u in
      u.scheme == "https" && ["upload.wikimedia.org", "thumb.wikimedia.org"].contains(u.host ?? "")
        && u.path.hasPrefix("/wikipedia/commons/") && u.user == nil && u.password == nil
        && ["jpg", "jpeg", "png", "webp"].contains(u.pathExtension.lowercased()) ? u : nil
    }
    return StockShot(
      id: String(id), credit: credit, media: best.url, thumbnail: thumbnail, width: best.w,
      height: best.h, duration: duration, approxBytes: best.size, priority: score)
  }
}

/// A fresh, cookie-less session for each approved download. Enforce the budget
/// on received bytes as well as advertised Content-Length.
private final class VideoTransfer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
  let cap: Int
  private let lock = NSLock()
  private var received = Data()
  private var continuation: CheckedContinuation<Data, Error>?
  private var current: URLSessionDataTask?
  private var stopped = false
  init(cap: Int) { self.cap = cap }
  func load(_ url: URL) async throws -> Data {
    guard FootageSearch.sourceURL(url.absoluteString) != nil else {
      throw Failure("Unknown video host.")
    }
    let conf = URLSessionConfiguration.ephemeral
    conf.urlCache = nil
    conf.httpCookieStorage = nil
    conf.urlCredentialStorage = nil
    conf.timeoutIntervalForResource = 120
    let session = URLSession(configuration: conf, delegate: self, delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    var request = URLRequest(url: url, timeoutInterval: 45)
    request.setValue(FootageSearch.agent, forHTTPHeaderField: "User-Agent")
    return try await withTaskCancellationHandler(
      operation: {
        try await withCheckedThrowingContinuation { (callback: CheckedContinuation<Data, Error>) in
          let job = session.dataTask(with: request)
          let active = lock.withLock {
            guard !stopped else { return false }
            continuation = callback
            current = job
            return true
          }
          if active { job.resume() } else { callback.resume(throwing: CancellationError()) }
        }
      }, onCancel: { self.finish(.failure(CancellationError())) })
  }
  private func finish(_ answer: Result<Data, Error>) {
    let (callback, job) = lock.withLock {
      stopped = true
      defer {
        continuation = nil
        current = nil
      }
      return (continuation, current)
    }
    job?.cancel()
    callback?.resume(with: answer)
  }
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
  func urlSession(
    _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
  ) {
    guard (response as? HTTPURLResponse)?.statusCode == 200,
      response.expectedContentLength <= cap,
      let mime = response.mimeType,
      mime.hasPrefix("video/") || ["application/ogg", "application/octet-stream"].contains(mime)
    else {
      completionHandler(.cancel)
      finish(.failure(Failure("The video is unavailable, mislabeled or above the size limit.")))
      return
    }
    completionHandler(.allow)
  }
  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    guard received.count + data.count <= cap else {
      finish(.failure(Failure("Video exceeded the transfer limit.")))
      return
    }
    received.append(data)
  }
  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    if let error {
      finish(.failure(error))
    } else if received.isEmpty {
      finish(.failure(Failure("No media received.")))
    } else {
      finish(.success(received))
    }
  }
}

extension Runner {
  func importStock(_ item: StockShot, to folder: URL, remaining: Int = FootageSearch.transferLimit)
    async throws -> (Asset, Int)
  {
    let cap = min(FootageSearch.transferLimit, remaining)
    guard item.approxBytes <= cap else {
      throw Failure("This video exceeds the remaining transfer budget.")
    }
    let bytes = try await VideoTransfer(cap: cap).load(item.media)
    try Task.checkCancellation()
    let temp = try tempDir()
    defer { try? fm.removeItem(at: temp) }
    let input = temp.appendingPathComponent("Silent." + item.media.pathExtension)
    try bytes.write(to: input, options: .atomic)
    let candidate = try probe(input)
    guard candidate.kind == "video", !candidate.audio, candidate.length <= 605 else {
      throw Failure("This source did not match the silent video metadata.")
    }
    try makeDir(folder)
    let out = folder.appendingPathComponent("Commons-\(item.id)-\(UUID()).mp4")
    do {
      try exec(
        ff,
        [
          "-nostdin", "-v", "error", "-protocol_whitelist", "file,pipe", "-i", input.path,
          "-map", "0:v:0", "-an", "-sn", "-dn", "-map_metadata", "-1", "-vf",
          "scale=w='min(iw,1920)':h='min(ih,1920)':force_original_aspect_ratio=decrease:force_divisible_by=2,setsar=1",
          "-c:v", "libx264", "-preset", "veryfast", "-crf", "18", "-pix_fmt", "yuv420p",
          "-movflags", "+faststart", out.path,
        ])
      try Task.checkCancellation()
      var asset = try probe(out)
      guard asset.kind == "video", !asset.audio else { throw Failure("Expected silent footage.") }
      asset.credit = item.credit
      return (asset, bytes.count)
    } catch {
      try? fm.removeItem(at: out)
      throw error
    }
  }
}
