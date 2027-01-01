import Foundation

extension Project {
  func shotProxy(_ index: Int) -> Project {
    var out = self
    let cut = clips[index]
    let start = MediaCore.offsets(clips.map(\.seconds))[index]
    let duration = min(8, cut.seconds)
    let end = start + duration
    var clip = cut
    if let endSpeed = clip.endSpeed {
      clip.endSpeed = clip.speed + (endSpeed - clip.speed) * duration / clip.seconds
    }
    clip.seconds = duration
    clip.gain = 0
    clip.transition = "Cut"
    if !cues.isEmpty { clip.caption = "" }
    out.clips = [clip]
    out.sounds = []
    out.hardware = false
    out.cues = cues.filter { $0.start < end && $0.end > start }.map {
      Cue(
        id: $0.id, start: max(0, $0.start - start), end: min(duration, $0.end - start),
        text: $0.text)
    }
    out.layers = layers.filter { $0.visible && $0.start < end && $0.start + $0.duration > start }
      .map { l in
        var updated = l
        let skip = max(0, start - l.start)
        updated.start = max(0, l.start - start)
        updated.timeOrigin = (l.timeOrigin ?? 0) + skip
        updated.duration = min(duration - updated.start, l.duration - skip)
        updated.originalDuration = l.originalDuration ?? l.duration
        return updated
      }
    return out
  }
}
