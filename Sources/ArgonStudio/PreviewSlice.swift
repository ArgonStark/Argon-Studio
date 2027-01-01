import Foundation

enum PreviewScope: String, CaseIterable, Identifiable {
  case shot = "Shot"
  case sequence = "Sequence"
  case full = "Full cut"
  var id: String { rawValue }
  var note: String {
    switch self {
    case .shot: return "8-second window in this shot"
    case .sequence: return "15 seconds across consecutive shots"
    case .full: return "Entire timeline at preview resolution"
    }
  }
}

extension Project {
  func previewSkip(_ index: Int, scope: PreviewScope, at head: Double?) -> Double {
    guard scope != .full, clips.indices.contains(index), let head, head.isFinite else { return 0 }
    let cap = scope == .shot ? 8.0 : 15.0
    let inside = max(0, head - MediaCore.offsets(clips.map(\.seconds))[index])
    guard inside >= cap else { return 0 }
    let end = max(0, clips[index].seconds - 0.25)
    let chunk = cap * (inside / cap).rounded(.down)
    return min(chunk, max(0, min(end, clips[index].seconds - cap)))
  }
  func shotProxy(_ index: Int, scope: PreviewScope = .shot, audio: Bool = false, skip: Double = 0)
    -> Project
  {
    var out = self
    out.hardware = false
    let first = scope == .full ? 0 : index
    guard clips.indices.contains(first) else {
      out.clips = []
      return out
    }
    let lead = scope == .full ? 0 : min(max(0, clips[first].seconds - 0.05), max(0, skip))
    let start = MediaCore.offsets(clips.map(\.seconds))[first] + lead
    let limit =
      scope == .shot ? min(8, clips[first].seconds - lead) : scope == .sequence ? 15 : duration
    var remaining = limit
    out.clips = []
    for (n, source) in clips[first...].enumerated() {
      if remaining < 0.00001 || n > 0 && scope == .shot { break }
      var clip = source
      let offset = n == 0 ? lead : 0
      let length = min(remaining, source.seconds - offset)
      if source.asset.kind == "video" { clip.start += source.elapsedSource(offset) }
      if let endSpeed = source.endSpeed, length < source.seconds {
        let slope = (endSpeed - source.speed) / source.seconds
        clip.speed = source.speed + slope * offset
        clip.endSpeed = source.speed + slope * (offset + length)
      }
      clip.seconds = length
      if !audio { clip.gain = 0 }
      if n == 0 && scope != .full { clip.transition = "Cut" }
      if !cues.isEmpty { clip.caption = "" }
      out.clips.append(clip)
      remaining -= length
    }
    let span = out.duration
    let end = start + span
    out.cues = cues.filter { $0.start < end && $0.end > start }.map {
      Cue(
        id: $0.id, start: max(0, $0.start - start), end: min(span, $0.end - start),
        text: $0.text)
    }
    out.sounds =
      audio
      ? sounds.compactMap { sound -> Sound? in
        guard sound.gain > 0, sound.offset < end && sound.offset + sound.length > start else {
          return nil
        }
        var updated = sound
        let skip = max(0, start - sound.offset)
        updated.trim += skip
        updated.offset = max(0, sound.offset - start)
        let length = min(sound.length - skip, span - updated.offset)
        guard length >= 0.01 else { return nil }
        updated.playFor = length
        return updated
      } : []
    out.layers = layers.filter { $0.visible && $0.start < end && $0.start + $0.duration > start }
      .map { l in
        var updated = l
        let skip = max(0, start - l.start)
        updated.start = max(0, l.start - start)
        updated.timeOrigin = (l.timeOrigin ?? 0) + skip
        updated.duration = min(span - updated.start, l.duration - skip)
        updated.originalDuration = l.originalDuration ?? l.duration
        return updated
      }
    return out
  }
}

extension Project {
  func shotAt(_ seconds: Double) -> Int {
    let times = MediaCore.offsets(clips.map(\.seconds))
    var low = 0
    var high = clips.count
    while low < high {
      let index = (low + high) / 2
      // Times from decimal cues and the cumulative shot grid can differ by a few ulps.
      if seconds + 1e-9 >= times[index + 1] { low = index + 1 } else { high = index }
    }
    return max(0, min(low, clips.count - 1))
  }
  /// Each entry maps an original shot to the start times and IDs of its
  /// additional segments. The first segment keeps the original ID.
  mutating func transferAnchors(_ splits: [UUID: [(start: Double, id: UUID)]]) {
    guard !splits.isEmpty else { return }
    copyArtwork(splits.mapValues { $0.map(\.id) })
    func destination(_ id: UUID, _ delay: Double) -> (start: Double, id: UUID)? {
      guard let segments = splits[id] else { return nil }
      var low = 0
      var high = segments.count
      while low < high {
        let mid = (low + high) / 2
        if segments[mid].start <= delay + 1e-9 { low = mid + 1 } else { high = mid }
      }
      return low == 0 ? nil : segments[low - 1]
    }
    if var plan = soundDraft {
      for i in plan.indices {
        guard let part = destination(plan[i].shot, plan[i].delay) else { continue }
        plan[i].shot = part.id
        plan[i].delay = max(0, plan[i].delay - part.start)
      }
      soundDraft = plan
    }
    for i in layers.indices {
      guard var pin = layers[i].marker, let part = destination(pin.shot, pin.delay) else {
        continue
      }
      pin.shot = part.id
      pin.delay = max(0, pin.delay - part.start)
      layers[i].marker = pin
    }
  }
  mutating func splitShot(_ index: Int, at t: Double) -> Bool {
    guard clips.indices.contains(index) else { return false }
    let parts = split(clips[index], at: t)
    guard parts.count == 2 else { return false }
    transferAnchors([parts[0].id: [(t, parts[1].id)]])
    clips.replaceSubrange(index...index, with: parts)
    alignGeneratedSound()
    return true
  }
}
