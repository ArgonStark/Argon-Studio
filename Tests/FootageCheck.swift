import Foundation

@main struct FootageCheck {
  /// Explicitly opt in with --live. Default checks need no network access.
  static func main() async {
    do { try await run() } catch {
      print("Footage test failed", error.localizedDescription)
      exit(1)
    }
  }
  static func run() async throws {
    let source = FootageSearch()
    let inputs = CommandLine.arguments
    let out = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(
      "work/footage-test")
    try makeDir(out)
    guard inputs.contains("--live") else {
      let mock: [String: Any] = [
        "pageid": 101, "title": "File:Night sky.webm",
        "videoinfo": [
          [
            "descriptionurl": "https://commons.wikimedia.org/wiki/File:Night_sky.webm",
            "url": "https://upload.wikimedia.org/wikipedia/commons/a/a9/Night_sky.webm",
            "duration": 4.0, "size": 40000, "width": 1280, "height": 720,
            "metadata": [["name": "video"]],
            "extmetadata": [
              "Artist": ["value": "<span>A. Camera</span>"],
              "LicenseShortName": ["value": "CC BY 4.0"],
              "LicenseUrl": ["value": "https://creativecommons.org/licenses/by/4.0/"],
            ],
          ]
        ],
      ]
      func parse(_ row: [String: Any], _ p: StockPolicy = .attribution) -> StockShot? {
        FootageSearch.parse(row, rank: 0, query: "sky", seconds: 3, portrait: false, policy: p)
      }
      guard let first = parse(mock) else { throw Failure("Expected silent test footage") }
      precondition(first.credit.author == "A. Camera")
      var clean = first.credit
      clean.title = "Sunset (CIRA 2023-10-19 - nolabels)"
      var annotated = clean
      annotated.title = "Sunset (CIRA 2023-10-19 - labels)"
      precondition(clean.footageFamily == annotated.footageFamily)
      annotated.title = "Sunset (CIRA 2023-10-19 portrait)"
      precondition(clean.footageFamily == annotated.footageFamily)
      annotated.title = "Sunset (CIRA 2023-10-20 - labels)"
      precondition(clean.footageFamily != annotated.footageFamily)
      precondition(parse(mock, .open) == nil)
      precondition(!StockPolicy.attribution.permits("CC BY-SA 4.0"))
      precondition(!StockPolicy.shareAlike.permits("CC BY-NC 4.0"))
      precondition(StockPolicy.shareAlike.permits("CC BY-SA 4.0"))
      var altered = mock
      var value = (mock["videoinfo"] as! [[String: Any]])[0]
      value["metadata"] = [["name": "audio"], ["name": "video"]]
      altered["videoinfo"] = [value]
      precondition(parse(altered) == nil)
      precondition(
        FootageSearch.sourceURL(
          "https://upload.wikimedia.org@other.com/wikipedia/commons/something.webm") == nil)
      precondition((try? FootageSearch.queryText("https://other.example")) == nil)
      precondition((try? FootageSearch.queryText("music video")) == nil)
      print("Footage host, silent-stream, license and credit checks OK")
      return
    }
    let chosen = inputs.contains("--download")
    let query = inputs.last!
    let hits = try await source.search(query, seconds: 3, portrait: false, policy: .open)
    guard !hits.isEmpty else { throw Failure("No eligible clips") }
    for hit in hits.prefix(5) {
      print(
        hit.id, hit.credit.title, hit.credit.license, hit.width, hit.height, hit.approxBytes,
        hit.media.lastPathComponent)
    }
    if chosen {
      let r = Runner()
      guard
        let item = hits.filter({ $0.approxBytes < 18_000_000 }).min(by: {
          $0.approxBytes < $1.approxBytes
        })
      else { throw Failure("No small public-domain clip found") }
      let (a, size) = try await r.importStock(item, to: out, remaining: 18_000_000)
      precondition(!a.audio && a.credit != nil)
      var p = Project()
      p.media = [a]
      p.clips = [Clip(asset: a, seconds: min(4, a.length), caption: "غروب، آخرِ ماجرا نیست.")]
      let file = out.appendingPathComponent("Review-\(UUID()).mp4")
      try r.render(p, to: file, edge: 360)
      let observed = try r.probe(file)
      precondition(abs(observed.length - p.duration) < 0.1)
      try p.credits.write(
        to: file.deletingPathExtension().appendingPathExtension("txt"), atomically: true,
        encoding: .utf8)
      print("Live search and video edit OK", size, file.lastPathComponent, p.credits)
    }
  }
}
