import Foundation

final class GitHubFixture: URLProtocol {
  static let commit = String(repeating: "f", count: 40)
  static var mock = "catalog"
  static var requests = 0
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() {
    Self.requests += 1
    let url = request.url!
    precondition(
      request.value(forHTTPHeaderField: "Authorization") == nil
        && request.value(forHTTPHeaderField: "Cookie") == nil)
    var code = 200
    var data = Data()
    switch url.host {
    case "api.github.com":
      precondition(url.path == "/repos/Studio/Prompts/commits")
      data = Data("[{\"sha\":\"\(Self.commit)\"}]".utf8)
    case "raw.githubusercontent.com":
      let prefix = "/Studio/Prompts/\(Self.commit)/"
      precondition(url.path.hasPrefix(prefix))
      let file = String(url.path.dropFirst(prefix.count))
      let local = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent(file)
      if Self.mock == "broken" {
        data = Data("wrong".utf8)
      } else if Self.mock == "limited" {
        code = 429
      } else if Self.mock == "large" {
        data = Data(repeating: 0, count: 65538)
      } else if let d = try? Data(contentsOf: local) {
        data = d
      } else {
        code = 404
      }
    default: preconditionFailure()
    }
    client?.urlProtocol(
      self,
      didReceive: HTTPURLResponse(url: url, statusCode: code, httpVersion: nil, headerFields: nil)!,
      cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: data)
    client?.urlProtocolDidFinishLoading(self)
  }
  override func stopLoading() {}
}

@main struct CommunityTests {
  static func main() async throws {
    let directory = try tempDir()
    defer { try? fm.removeItem(at: directory) }
    let live = CommandLine.arguments.contains("--live")
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [GitHubFixture.self]
    let session = live ? Client.secure : URLSession(configuration: config)
    let reader = PromptDownload(session: session, base: directory, cache: directory)
    if CommandLine.arguments.contains("--resolve") {
      let source = try await reader.resolve("octocat/Hello-World", branch: "master")
      guard source.valid else { throw Failure("No repository SHA.") }
      print("Public GitHub branch resolved", source.commit)
      return
    }
    for path in [
      "../outside", "evil@github.com/user", "https://example.org/path/Repo",
      "https://github.com/exploit/org/something", "name/repo?secret", "Org/repo#id", "a/b../a",
    ] {
      precondition((try? PromptOrigin.coordinates(path, ref: "main")) == nil)
    }
    let names = try PromptOrigin.coordinates(
      "https://github.com/Org/App.git", ref: "feature/prompts")
    precondition(names.0 == "Org/App" && names.1 == "feature/prompts")
    let snapshot = try await reader.sync(
      live ? PromptOrigin.upstream : "Studio/Prompts", ref: "main")
    let origin = snapshot.source!
    let c = snapshot.catalog
    precondition(c.library.count >= 419 && c.styles.count >= 40)
    let recipe = c.styles.first { $0.id == "recipe-reveal" }!
    let copy = recipe.fill([
      "subject": "a new bike", "seconds": "20", "platform": "Reels", "audience": "visitors",
    ])
    precondition(!copy.contains("{{") && copy.contains("bike"))
    let study = try recipe.apply(to: .demo(), selection: 2, all: false)
    precondition(study.ratio == "9:16" && study.clips[2].motion == "Push in")
    let other = c.styles.first { $0.id == "persian-workflow" }!
    precondition(other.fill(["subject": "مرتب کردن"]).contains("مرتب کردن"))
    for style in [c.styles.first { $0.id == "orbit-identity" }!, recipe] {
      for movie in [false, true] {
        let url = try await reader.asset(style, video: movie, source: origin, reload: true)
        let n = GitHubFixture.requests
        let cached = try await reader.asset(style, video: movie, source: origin)
        precondition(url == cached && GitHubFixture.requests == n)
      }
    }
    let cached = try PromptSnapshot.read(from: directory)
    precondition(cached.catalog == c && cached.source == origin)
    print(
      live ? "GitHub LIVE" : "GitHub fixture", origin.commit, c.styles.count, c.library.count,
      "catalog, poster, silent movie, looks and offline replay OK")
    if live { return }
    for mode in ["limited", "broken"] {
      GitHubFixture.mock = mode
      let bad = try? await reader.sync("Studio/Prompts", ref: "main")
      let previous = try PromptSnapshot.read(from: directory)
      precondition(bad == nil && previous.catalog == c)
      let wrong = try? await reader.asset(recipe, video: true, source: origin, reload: true)
      precondition(wrong == nil)
    }
    GitHubFixture.mock = "large"
    let overflow = try? await reader.fetch(origin.raw(recipe.file(false)), limit: 1024)
    precondition(overflow == nil)
    let bad = try? origin.raw("Prompts/media/../../private.txt")
    precondition(bad == nil)
    var duplicate = c
    duplicate.styles.append(recipe)
    precondition(!duplicate.valid)
    print(
      "Rejected traversal, duplicates, invalid digest, oversize data, HTTP 429. Last good revision retained."
    )
  }
}
