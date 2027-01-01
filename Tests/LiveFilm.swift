import Foundation

// An isolated opt-in exercise of the same director, Commons importer and timeline
// used in the app. This target is excluded from the release application.
@main struct LiveFilm {
  @MainActor static func main() async {
    guard CommandLine.arguments.contains("--live") else {
      print("Pass --live to use a ChatGPT session and search public-domain footage.")
      exit(2)
    }
    setbuf(__stdoutp, nil)
    do {
      let s = Studio(test: true)
      let worker = Runner()
      let dir = resources
      var q = Project()
      q.name = "Daylight from orbit"
      q.ratio = "9:16"
      q.position = 0.66
      q.textWidth = 0.77
      q.backdrop = true
      q.captionDesign = "cap-fa"
      q.fps = 30
      s.p = q
      let saved = dir.appendingPathComponent("Storyboard.json")
      let board: Storyboard
      if CommandLine.arguments.contains("--reuse") {
        board = try JSONDecoder().decode(Storyboard.self, from: Data(contentsOf: saved))
      } else {
        let auth = try await Task.detached { try worker.appServer(.probe) }.value
        guard auth.account.lowercased() == "chatgpt" else {
          throw Failure("Sign into Codex with ChatGPT first.")
        }
        print("Signed-in ChatGPT account confirmed")
        let ask =
          "Create a 12-second vertical mini-documentary for a Persian-speaking audience showing how a hurricane looks from a satellite at sunset. Exactly three 4-second shots using real public-domain satellite time-lapses. Write three connected, short, natural Persian captions (at most six words each). Begin with a question that draws attention to a visual detail. Avoid numbers, labels, names, dates and invented facts. Source all three shots via Wikimedia Commons. Use the simple English search words 'hurricane sunset' or 'sunset hurricane' in each shot, different available footage for each. No sound. Keep the original colors and a steady camera."
        let input = Storyboard.prompt(ask, q, requestFootage: true)
        let response = try await Task.detached {
          try worker.appServer(.turn, prompt: input, notify: { print($0) })
        }.value
        board = try Storyboard.parse(response.reply, brief: ask, project: q)
        try write(board, to: saved)
      }
      guard board.valid, board.ratio == "9:16", board.shots.count == 3 else {
        throw Failure("Check generated board.")
      }
      print("Codex shot list", board.text)
      s.setBoard(board)
      try await s.sourceShots(board.shots, auto: true, policy: .open, runner: worker)
      print(s.status)
      for msg in s.stockNotes.values { print(msg) }
      s.boardTimeline(append: false)
      let timeline = s.p
      guard timeline.clips.count == 3,
        timeline.clips.allSatisfy({
          $0.asset.kind == "video" && !$0.asset.audio && $0.asset.credit != nil
        })
      else {
        throw Failure(
          "Review missing remote clips. Use --reuse to retry without another generation.")
      }
      guard Set(timeline.clips.compactMap { $0.asset.credit?.footageFamily }).count == 3 else {
        throw Failure("Repeated source family")
      }
      let url = dir.appendingPathComponent("Daylight.mp4")
      try await Task.detached {
        try worker.render(timeline, to: url, edge: 1080)
        let media = try worker.probe(url)
        guard !media.audio, abs(media.length - timeline.duration) < 0.1 else {
          throw Failure("Output mismatch")
        }
        let report = try worker.review(media, project: timeline)
        print(report, timeline.credits)
        try report.write(
          to: dir.appendingPathComponent("Review.txt"), atomically: true, encoding: .utf8)
        try timeline.srt().write(
          to: dir.appendingPathComponent("Captions.srt"), atomically: true, encoding: .utf8)
        try timeline.package(at: dir.appendingPathComponent("Daylight"))
      }.value
      print("LIVE FILM OK")
    } catch {
      print(error.localizedDescription)
      exit(1)
    }
  }
}
