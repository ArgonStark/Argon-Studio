import Foundation
import NaturalLanguage

struct IndexMatch {
  static func find(_ query: String, in entries: [Resource]) -> [String] {
    let query = query.lowercased()
    let english = NLEmbedding.sentenceEmbedding(for: .english)
    let key = english?.vector(for: query)
    let terms = Set(query.split(whereSeparator: { $0.isWhitespace }).filter { $0.count > 2 })
    let phrases = [
      ["dark", "cinematic", "shadow", "night", "low key", "تاریک", "سینمایی"],
      ["slow", "calm", "peaceful", "quiet", "ambient", "آرام", "آروم"],
      ["persian", "farsi", "فارسی", "ایرانی"],
      ["hook", "opening", "attention", "question", "هوک", "شروع"],
      ["viral", "short", "vertical", "social", "reels", "ریلز"],
      ["motion", "animate", "animation", "movement", "حرکت", "انیمیشن"],
      ["song", "sound", "music", "beat", "آهنگ", "صدا", "موسیقی"],
    ].filter { a in a.contains { query.contains($0) } }.flatMap { $0 }
    return entries.map { r in
      let line = (r.category + " " + r.title + " " + r.detail + " " + r.prompt).lowercased()
      var score = line.contains(query) ? 2.0 : 0
      for t in terms where line.contains(t) { score += 0.23 }
      for term in phrases where line.contains(term) { score += 0.12 }
      if let key, let other = english?.vector(for: r.title + ". " + r.detail),
        key.count == other.count
      {
        var dot = 0.0
        var x = 0.0
        var y = 0.0
        for j in key.indices {
          dot += key[j] * other[j]
          x += key[j] * key[j]
          y += other[j] * other[j]
        }
        score += dot / max(0.00001, sqrt(x * y))
      }
      return (r.id, score)
    }.filter { $0.1 > 0.1 }.sorted { $0.1 > $1.1 }.map { $0.0 }
  }
}
extension Studio {
  func related() {
    let q = search.isEmpty ? p.brief + " " + p.direction : search
    guard !q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      status = "Enter a search or project brief first."
      return
    }
    let index = library
    startJob("Finding related directions") { _ in
      let ids = await Task.detached { IndexMatch.find(q, in: index) }.value
      self.matches = ids
      self.libraryID = ids.first ?? ""
      self.status = "Related directions · \(ids.count) results"
    }
  }
}
