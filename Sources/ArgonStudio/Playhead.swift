import AVFoundation
import SwiftUI

extension Studio {
  var currentTime: Double? {
    let active = player ?? (live ? livePlayer : nil)
    if let active {
      let relative = active.currentTime().seconds
      if relative.isFinite {
        if let playhead, pendingSeek != nil || active.currentItem?.status != .readyToPlay {
          return playhead
        }
        return max(0, min(p.duration, relative + (player != nil ? 0 : liveStart)))
      }
    }
    return playhead
  }
  var sourceFrameTime: Double {
    guard let shot = current, shot.asset.kind == "video" else { return 0 }
    let within = min(shot.seconds, max(0, (playhead ?? start) - start))
    let seconds = min(shot.asset.length - 0.001, shot.start + shot.elapsedSource(within))
    return max(0, seconds)
  }
  func seek(_ requested: Double) {
    guard requested.isFinite, !p.clips.isEmpty else { return }
    let fps = Double(p.fps)
    let finalFrame = max(0, (p.duration * fps).rounded() - 1)
    let time = min(finalFrame, max(0, (requested * fps).rounded())) / fps
    let next = p.shotAt(time)
    player?.pause()
    livePlayer?.pause()
    selection = next
    playhead = time
    if let player {
      jump(player, to: time)
    } else if live, let active = livePlayer {
      jump(active, to: time - liveStart)
    }
  }
  func jump(_ player: AVPlayer, to time: Double) {
    let ticket = UUID()
    pendingSeek = ticket
    player.pause()
    player.seek(
      to: CMTime(seconds: max(0, time), preferredTimescale: 60000), toleranceBefore: .zero,
      toleranceAfter: .zero
    ) { [weak self] _ in
      Task { @MainActor in
        if self?.pendingSeek == ticket { self?.pendingSeek = nil }
      }
    }
  }
}

struct PlaybackClock: View {
  @EnvironmentObject var s: Studio
  var scale: Double?
  var body: some View {
    SwiftUI.TimelineView(
      .animation(minimumInterval: 1.0 / 15.0, paused: s.player == nil && !s.live)
    ) { _ in
      let time = s.currentTime ?? s.start
      if let scale {
        Rectangle().fill(Color.minty).frame(width: 1.5)
          .overlay(alignment: .top) {
            RoundedRectangle(cornerRadius: 2).fill(Color.minty).frame(width: 9, height: 8)
          }.offset(x: time * scale).allowsHitTesting(false)
      } else {
        Text(
          clock(time)
            + String(
              format: ".%02d",
              Int((time * Double(s.p.fps) + 1e-6).rounded(.down)) % s.p.fps)
            + " / " + clock(s.p.duration)
        ).font(.caption.monospacedDigit()).foregroundStyle(Color.muted)
      }
    }
  }
}

struct TimelineRuler: View {
  @EnvironmentObject var s: Studio
  let scale: Double
  let width: Double
  var body: some View {
    Canvas { context, size in
      let steps: [Double] = [
        0.1, 0.25, 0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600, 7200, 18000,
      ]
      let major = steps.first(where: { $0 * scale >= 65 }) ?? 3600
      let minor = major / 5
      for i in 0...max(0, Int(width / scale / minor)) {
        let time = Double(i) * minor
        let x = time * scale
        let label = i % 5 == 0
        context.fill(
          Path(CGRect(x: x, y: label ? 2 : 12, width: 1, height: label ? 14 : 4)),
          with: .color(.white.opacity(label ? 0.42 : 0.25)))
        if label {
          let caption = major >= 1 ? clock(time) : String(format: "%.2f s", time)
          context.draw(
            Text(caption).font(.caption2.monospacedDigit()).foregroundColor(Color.muted),
            at: CGPoint(x: x + 5, y: 6), anchor: .leading)
        }
      }
    }.contentShape(Rectangle()).frame(width: width, height: 16)
      .gesture(
        DragGesture(minimumDistance: 0).onChanged { value in
          s.seek(value.location.x / scale)
        }
      ).help("Drag to seek. Split at the marker with the scissors.")
  }
}

struct ClipStrip: View {
  @EnvironmentObject var s: Studio
  let clip: Clip
  let index: Int
  let scale, begin: Double
  let film: CGFloat
  @State private var resized: Double?
  var body: some View {
    let width = max(0, clip.seconds * scale - 2)
    ZStack(alignment: .bottomLeading) {
      if width > 6 {
        Art(clip.asset, time: clip.start)
      } else {
        Color.tile
      }
      if width > 34 {
        Text(clip.asset.name).font(.caption2).lineLimit(1).padding(3)
          .background(.black.opacity(0.66))
      }
      if let resized {
        Text(number(resized) + " s").font(.caption.monospacedDigit()).padding(5)
          .background(Color.ink, in: Capsule()).frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }.frame(width: width, height: film).clipShape(RoundedRectangle(cornerRadius: 5))
      .overlay(
        RoundedRectangle(cornerRadius: 5).strokeBorder(
          index == s.selection ? Color.minty : .clear, lineWidth: 2)
      )
      .contentShape(Rectangle()).onTapGesture { whereAt in
        s.seek(begin + whereAt.x / scale)
        s.inspector = 1
      }.help("Select a frame. Drag the right handle on the selected clip to change duration.")
      .overlay(alignment: .trailing) {
        if index == s.selection && width > 22 {
          Capsule().fill(Color.minty).frame(width: 4, height: max(12, film * 0.46))
            .padding(.horizontal, 4).contentShape(Rectangle())
            .gesture(
              DragGesture(minimumDistance: 2).onChanged { event in
                let fps = Double(s.p.fps)
                let target =
                  ((clip.seconds + event.translation.width / scale) * fps).rounded() / fps
                resized = max(
                  0.05, min(target, min(clip.maxDuration, clip.seconds + 86399 - s.p.duration)))
              }.onEnded { _ in
                if let resized, s.current?.id == clip.id {
                  s.edit { $0.seconds = resized }
                  s.status = "Shot duration · " + number(resized) + " s"
                }
                resized = nil
              }
            ).help("Drag to trim to the nearest frame")
        }
      }
  }
}

struct TrackBlock: View {
  @EnvironmentObject var s: Studio
  let id: UUID
  let title: String
  let color: Color
  let start, length, scale: Double
  let sound: Sound?
  @State private var shift: Double?
  var body: some View {
    let time = shift ?? start
    let width = max(0.5, min(length, max(0, s.p.duration - time)) * scale - 1)
    Text(shift == nil ? title : clock(time, true)).lineLimit(1).font(.caption)
      .frame(width: width, height: sound == nil ? 22 : 24)
      .background(color, in: RoundedRectangle(cornerRadius: 4))
      .overlay {
        if let sound, !sound.peaks.isEmpty {
          Wave(sound: sound, visible: min(length, s.p.duration - time)).opacity(0.4)
        }
      }.clipped()
      .contentShape(Rectangle())
      .onTapGesture {
        s.hideInspector = false
        s.inspector = sound == nil ? 3 : 2
      }
      .gesture(
        DragGesture(minimumDistance: 4, coordinateSpace: .global).onChanged { value in
          let rate = Double(s.p.fps)
          let n = ((start + value.translation.width / scale) * rate).rounded() / rate
          shift = max(0, min(s.p.duration - 1 / rate, n))
        }.onEnded { _ in
          if let shift {
            if sound == nil, let index = s.p.layers.firstIndex(where: { $0.id == id }) {
              if s.p.layers[index].artwork != nil {
                self.shift = nil
                s.status =
                  "Linked to a shot · detach the artwork in Layers to move it independently"
                return
              }
              var q = s.p
              if var pin = q.layers[index].marker {
                let n = q.shotAt(shift)
                guard q.clips.indices.contains(n), q.clips[n].detail != nil else {
                  self.shift = nil
                  s.status = "Move a click marker inside a shot with screen detail"
                  return
                }
                pin.shot = q.clips[n].id
                pin.delay = max(0, shift - q.clips.prefix(n).reduce(0) { $0 + $1.seconds })
                q.layers[index].marker = pin
                q.alignGeneratedSound()
              } else {
                q.layers[index].start = shift
              }
              s.p = q
            } else if let index = s.p.sounds.firstIndex(where: { $0.id == id }) {
              var q = s.p
              q.sounds[index].offset = shift
              if let cue = q.sounds[index].generatedCue, var draft = q.soundDraft,
                let line = draft.firstIndex(where: { $0.id == cue }), !q.clips.isEmpty
              {
                let n = q.shotAt(shift)
                draft[line].shot = q.clips[n].id
                draft[line].delay = max(0, shift - q.clips.prefix(n).reduce(0) { $0 + $1.seconds })
                q.soundDraft = draft
              }
              s.p = q
            }
            s.status = title + " · " + clock(shift, true)
          }
          shift = nil
        }
      ).offset(x: time * scale).help(title + " · Drag to adjust timing")
  }
}
