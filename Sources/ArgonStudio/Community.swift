import AVFoundation
import CryptoKit
import Foundation
import ImageIO

/// The catalog is data. No response can specify a host, file path or executable.
struct PromptOrigin: Codable, Equatable {
  static let upstream = "ArgonStark/Argon-Studio"
  let repository: String, branch: String, commit: String
  static func matches(_ value: String, _ pattern: String) -> Bool {
    value.range(of: pattern, options: .regularExpression) == value.startIndex..<value.endIndex
  }
  static func coordinates(_ input: String, ref: String) throws -> (String, String) {
    var value = input.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.hasPrefix("https://github.com/") { value.removeFirst("https://github.com/".count) }
    if value.hasSuffix("/") { value.removeLast() }
    if value.hasSuffix(".git") { value.removeLast(4) }
    let branch = ref.trimmingCharacters(in: .whitespacesAndNewlines)
    guard matches(value, #"^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,99}$"#),
      matches(branch, #"^[A-Za-z0-9_-][A-Za-z0-9_./-]{0,160}$"#),
      !value.contains(".."), !branch.contains(".."), !branch.contains("//"), !branch.hasSuffix("/"),
      !branch.hasSuffix(".lock"), !branch.hasSuffix("."), !branch.contains("/.")
    else { throw Failure("Use a public GitHub owner/repository and a branch, tag or commit.") }
    return (value, branch)
  }
  var valid: Bool {
    guard let (repo, ref) = try? Self.coordinates(repository, ref: branch) else { return false }
    return repo == repository && branch == ref && Self.matches(commit, "^[a-f0-9]{40}$")
  }
  func raw(_ path: String) throws -> URL {
    guard valid,
      Self.matches(
        path,
        #"^(Prompts/catalog\.json|(Prompts/media|Sources/ArgonStudio/Resources/(Posters|Previews))/[a-z0-9-]+\.(jpg|mp4))$"#
      ),
      let url = URL(string: "https://raw.githubusercontent.com/\(repository)/\(commit)/\(path)")
    else { throw Failure("Unsafe repository path.") }
    return url
  }
  func page(_ link: String) -> URL? {
    guard valid else { return nil }
    return URL(string: "https://github.com/\(repository)/\(link)")
  }
}
struct StyleDigest: Codable, Equatable {
  let sha256: String
  let bytes: Int
  func valid(_ limit: Int) -> Bool {
    (1...limit).contains(bytes) && PromptOrigin.matches(sha256, "^[0-9a-f]{64}$")
  }
  func accepts(_ data: Data) -> Bool {
    data.count == bytes
      && SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == sha256
  }
}
struct CommunityStyle: Codable, Identifiable, Equatable {
  struct Look: Codable, Equatable {
    let ratio, grade, camera, transition: String
    var valid: Bool {
      ratios.contains(ratio) && grades.contains(grade) && motions.contains(camera)
        && cuts.contains(transition)
    }
  }
  let id, title, category, author, summary, template, subject, check, example: String
  let tags: [String]
  let look: Look?
  let poster, movie: StyleDigest
  let mediaLicense, mediaCredit: String?
  var isLibrary: Bool { id.hasPrefix("library-") }
  static let fields = ["subject", "audience", "seconds", "platform", "language"]
  var valid: Bool {
    let pattern = "^[a-z0-9]+(-[a-z0-9]+)*$"
    guard id.utf8.count <= 88, example.utf8.count <= 80, PromptOrigin.matches(id, pattern),
      PromptOrigin.matches(example, pattern), poster.valid(2_000_000), movie.valid(16_000_000),
      tags.count <= 16, look?.valid != false, template.contains("{{subject}}"),
      template.count <= 9000,
      (tags + [title, category, author, summary, check, subject]).allSatisfy({
        !$0.isEmpty && $0.count <= 650
      }),
      (tags + [template, title, category, author, summary, check, subject, mediaCredit ?? ""])
        .allSatisfy({
          $0.range(
            of: #"[\u0000-\u0009\u000b-\u001f\u202a-\u202e\u2066-\u2069]"#,
            options: .regularExpression) == nil
        })
    else { return false }
    if example == "custom" {
      guard let license = mediaLicense, ["MIT", "CC0-1.0", "CC-BY-4.0"].contains(license),
        let credit = mediaCredit, !credit.isEmpty, credit.count <= 450
      else { return false }
    }
    let unfilled = Self.fields.reduce(template) {
      $0.replacingOccurrences(of: "{{" + $1 + "}}", with: "")
    }
    return !unfilled.contains("{") && !unfilled.contains("}")
  }
  func fill(_ input: [String: String]) -> String {
    let parts = template.components(separatedBy: "{{")
    var output = parts[0]
    for part in parts.dropFirst() {
      guard let i = part.range(of: "}}") else { continue }
      let name = String(part[..<i.lowerBound])
      let value = (input[name] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      output +=
        (value.isEmpty ? (name == "subject" ? subject : "{{" + name + "}}") : value)
        + String(part[i.upperBound...])
    }
    return output
  }
  func file(_ video: Bool) -> String {
    let ext = video ? ".mp4" : ".jpg"
    if example == "custom" { return "Prompts/media/" + id + ext }
    return "Sources/ArgonStudio/Resources/" + (video ? "Previews/" : "Posters/") + example + ext
  }
  func matches(_ text: String) -> Bool {
    let line = ([title, summary, category, author, template, subject, check, id] + tags).joined(
      separator: " ")
    return text.split(whereSeparator: \.isWhitespace).allSatisfy {
      line.localizedStandardContains(String($0))
    }
  }
  func apply(to project: Project, selection: Int, all: Bool) throws -> Project {
    guard let look, look.valid, project.clips.indices.contains(selection) else {
      throw Failure("Choose a shot and a compatible look.")
    }
    var output = project
    output.ratio = look.ratio
    for i in output.clips.indices where all || i == selection {
      output.clips[i].grade = look.grade
      output.clips[i].motion = look.camera
      output.clips[i].transition = i == 0 ? "Cut" : look.transition
    }
    return try output.checked()
  }
}
struct PromptCatalog: Codable, Equatable {
  var version: Int
  var styles, library: [CommunityStyle]
  var valid: Bool {
    let items = styles + library
    return version == 1 && !items.isEmpty && Set(items.map(\.id)).count == items.count
      && !styles.contains(where: \.isLibrary) && library.allSatisfy(\.isLibrary)
      && items.allSatisfy(\.valid)
  }
  static func parse(_ bytes: Data) throws -> Self {
    guard bytes.count <= 16_000_000,
      let snapshot = try? JSONDecoder().decode(Self.self, from: bytes), snapshot.valid
    else {
      throw Failure(
        "The prompt catalog is invalid or newer than this build. The previous catalog is still available."
      )
    }
    return snapshot
  }
}
struct PromptSnapshot: Codable, Equatable {
  let catalog: PromptCatalog
  let source: PromptOrigin?
  let date: Date
  static let localPath = "Prompts/catalog.json"
  func store(at folder: URL) throws {
    guard source?.valid == true, catalog.valid else {
      throw Failure("Cannot cache an invalid snapshot.")
    }
    try makeDir(folder)
    let target = folder.appendingPathComponent("catalog.json")
    let encoder = JSONEncoder()
    try encoder.encode(self).write(to: target, options: .atomic)
  }
  static func read(from folder: URL) throws -> Self {
    let src = folder.appendingPathComponent("catalog.json")
    guard (try src.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? .max) < 18_000_000 else {
      throw Failure("Oversized catalog.")
    }
    let snapshot = try JSONDecoder().decode(Self.self, from: Data(contentsOf: src))
    guard snapshot.source?.valid == true, snapshot.catalog.valid else {
      throw Failure("Check cached catalog.")
    }
    return snapshot
  }
}
struct PromptDownload {
  var session = Client.secure
  var base = resources
  var cache = support.appendingPathComponent("Community")
  func fetch(_ url: URL, limit: Int) async throws -> Data {
    guard url.scheme == "https",
      ["api.github.com", "raw.githubusercontent.com"].contains(url.host),
      url.user == nil, url.password == nil, url.port == nil
    else { throw Failure("Use a GitHub content URL.") }
    var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
    req.setValue("Argon-Studio/0.2", forHTTPHeaderField: "User-Agent")
    if url.host == "api.github.com" {
      req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
    }
    let (stream, response) = try await session.bytes(for: req)
    guard let http = response as? HTTPURLResponse, response.url == url else {
      throw Failure("Unexpected response from GitHub.")
    }
    switch http.statusCode {
    case 200: break
    case 403, 429:
      throw Failure("GitHub limited this request. Try later or use the saved snapshot.")
    case 404: throw Failure("Check the public repository, branch and Prompts/catalog.json.")
    default: throw Failure("GitHub returned HTTP \(http.statusCode).")
    }
    guard response.expectedContentLength <= Int64(limit) else {
      throw Failure("This download exceeds its advertised size.")
    }
    var bytes = Data()
    bytes.reserveCapacity(min(1_000_000, limit))
    for try await byte in stream {
      guard bytes.count < limit else { throw Failure("Download exceeded the size limit.") }
      bytes.append(byte)
      if bytes.count % 65536 == 0 { try Task.checkCancellation() }
    }
    try Task.checkCancellation()
    return bytes
  }
  func resolve(_ input: String, branch: String) async throws -> PromptOrigin {
    struct Commit: Decodable { let sha: String }
    let (repo, ref) = try PromptOrigin.coordinates(input, ref: branch)
    let sha: String
    if PromptOrigin.matches(ref, "^[0-9a-f]{40}$") {
      sha = ref
    } else {
      var path = URLComponents(string: "https://api.github.com/repos/" + repo + "/commits")!
      path.queryItems = [
        URLQueryItem(name: "sha", value: ref), URLQueryItem(name: "per_page", value: "1"),
      ]
      guard let url = path.url else { throw Failure("Invalid branch name.") }
      let bytes = try await fetch(url, limit: 2_000_000)
      guard let value = try JSONDecoder().decode([Commit].self, from: bytes).first?.sha else {
        throw Failure("No commits found on this branch.")
      }
      sha = value
    }
    let source = PromptOrigin(repository: repo, branch: ref, commit: sha)
    guard source.valid else { throw Failure("GitHub returned an invalid commit ID.") }
    return source
  }
  func sync(_ repo: String, ref: String) async throws -> PromptSnapshot {
    let origin = try await resolve(repo, branch: ref)
    let bytes = try await fetch(origin.raw(PromptSnapshot.localPath), limit: 16_000_000)
    let snapshot = PromptSnapshot(
      catalog: try PromptCatalog.parse(bytes), source: origin, date: Date())
    try Task.checkCancellation()
    try snapshot.store(at: cache)
    return snapshot
  }
  func bundled(_ path: String) -> URL {
    let prefix = "Sources/ArgonStudio/Resources/"
    return base.appendingPathComponent(
      path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path)
  }
  func local() -> PromptSnapshot? {
    guard let data = try? Data(contentsOf: bundled(PromptSnapshot.localPath)),
      let c = try? PromptCatalog.parse(data)
    else { return nil }
    return PromptSnapshot(catalog: c, source: nil, date: Date.distantPast)
  }
  func asset(_ item: CommunityStyle, video: Bool, source: PromptOrigin?, reload: Bool = false)
    async throws -> URL
  {
    guard item.valid else { throw Failure("Unsupported style.") }
    let fingerprint = video ? item.movie : item.poster
    let folder = cache.appendingPathComponent("Media")
    let target = folder.appendingPathComponent(fingerprint.sha256 + (video ? ".mp4" : ".jpg"))
    let path = item.file(video)
    let installed = bundled(path)
    func good(_ file: URL) -> Bool {
      guard
        let props = try? file.resourceValues(forKeys: [
          .isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey,
        ]),
        props.fileSize == fingerprint.bytes, props.isRegularFile == true,
        props.isSymbolicLink != true,
        let bytes = try? Data(contentsOf: file, options: .mappedIfSafe)
      else { return false }
      return fingerprint.accepts(bytes)
    }
    if !reload && good(target) { return target }
    if (source == nil || !reload) && good(installed) { return installed }
    guard let source else {
      throw Failure("Bundled example unavailable. Sync GitHub for a fresh copy.")
    }
    let payload = try await fetch(source.raw(path), limit: fingerprint.bytes)
    guard fingerprint.accepts(payload) else {
      throw Failure("The preview does not match this version. Try syncing again.")
    }
    try makeDir(folder)
    let tmp = folder.appendingPathComponent(UUID().uuidString + (video ? ".mp4" : ".jpg"))
    defer { try? fm.removeItem(at: tmp) }
    try payload.write(to: tmp, options: .atomic)
    if video {
      guard payload.dropFirst(4).prefix(4) == Data("ftyp".utf8) else {
        throw Failure("Expected an MP4 preview.")
      }
      let asset = AVURLAsset(
        url: tmp,
        options: [
          AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue
        ])
      let tracks = try await asset.load(.tracks)
      let duration = try await asset.load(.duration).seconds
      guard tracks.count == 1, let clip = tracks.first, clip.mediaType == .video,
        (0.2...30).contains(duration)
      else { throw Failure("Previews must be silent single-track videos of up to 30 seconds.") }
      let size = try await clip.load(.naturalSize)
      let formats = try await clip.load(.formatDescriptions)
      guard max(size.width, size.height) <= 2048, min(size.width, size.height) >= 24,
        formats.first.map({ CMFormatDescriptionGetMediaSubType($0) == kCMVideoCodecType_H264 })
          == true
      else { throw Failure("Use a small H.264 example.") }
    } else {
      guard payload.starts(with: [0xff, 0xd8, 0xff]),
        let image = CGImageSourceCreateWithData(payload as CFData, nil),
        let props = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
        let w = props[kCGImagePropertyPixelWidth] as? Int,
        let h = props[kCGImagePropertyPixelHeight] as? Int,
        max(w, h) <= 2048, min(w, h) >= 24, CGImageSourceCreateImageAtIndex(image, 0, nil) != nil
      else { throw Failure("Invalid poster.") }
    }
    try Task.checkCancellation()
    try payload.write(to: target, options: .atomic)
    return target
  }
}
