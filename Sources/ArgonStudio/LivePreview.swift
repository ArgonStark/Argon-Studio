import AVKit
import SwiftUI

/// Use AppKit's native player so the AVKit class is linked explicitly even in
/// a directly compiled, dead-stripped command-line build of the Mac app.
struct StudioPlayer: NSViewRepresentable {
  let player: AVPlayer
  func makeNSView(context: Context) -> AVPlayerView {
    let view = AVPlayerView()
    view.controlsStyle = .floating
    view.videoGravity = .resizeAspect
    view.showsFullScreenToggleButton = true
    view.player = player
    return view
  }
  func updateNSView(_ view: AVPlayerView, context: Context) {
    if view.player !== player { view.player = player }
  }
  static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
    view.player = nil
  }
  func sizeThatFits(_ proposal: ProposedViewSize, nsView: AVPlayerView, context: Context) -> CGSize?
  {
    guard let width = proposal.width, let height = proposal.height, width.isFinite, height.isFinite
    else { return nil }
    return CGSize(width: width, height: height)
  }
}

struct PlatformGuide: Identifiable {
  var name: String
  var ratio: String
  var upper: CGFloat
  var lower: CGFloat
  var trailing: CGFloat
  var icons: [String]
  var id: String { name }
  static let all = [
    PlatformGuide(
      name: "Instagram Reels", ratio: "9:16", upper: 0.12, lower: 0.23, trailing: 0.18,
      icons: ["heart", "bubble.right", "paperplane", "ellipsis"]),
    PlatformGuide(
      name: "TikTok", ratio: "9:16", upper: 0.12, lower: 0.25, trailing: 0.17,
      icons: [
        "person.crop.circle", "heart.fill", "bubble.right.fill", "bookmark.fill",
        "arrowshape.turn.up.right.fill",
      ]),
    PlatformGuide(
      name: "YouTube Shorts", ratio: "9:16", upper: 0.11, lower: 0.22, trailing: 0.17,
      icons: [
        "hand.thumbsup.fill", "hand.thumbsdown.fill", "bubble.right.fill",
        "arrowshape.turn.up.right.fill",
      ]),
    PlatformGuide(
      name: "Instagram feed", ratio: "4:5", upper: 0.09, lower: 0.15, trailing: 0.06, icons: []),
    PlatformGuide(
      name: "YouTube", ratio: "16:9", upper: 0.08, lower: 0.15, trailing: 0.07, icons: []),
    PlatformGuide(name: "X", ratio: "16:9", upper: 0.07, lower: 0.17, trailing: 0.08, icons: []),
  ]
}
struct PlatformOverlay: View {
  var guide: PlatformGuide
  var title: String
  var body: some View {
    GeometryReader { g in
      let a = g.size
      let scale = min(a.width, a.height)
      ZStack {
        LinearGradient(
          stops: [
            .init(color: .black.opacity(0.5), location: 0), .init(color: .clear, location: 0.17),
            .init(color: .clear, location: 0.68), .init(color: .black.opacity(0.7), location: 1),
          ], startPoint: .top, endPoint: .bottom)
        RoundedRectangle(cornerRadius: 4).stroke(
          .white.opacity(0.72), style: StrokeStyle(lineWidth: 1, dash: [5, 4])
        )
        .padding(.top, a.height * guide.upper).padding(.bottom, a.height * guide.lower)
        .padding(.trailing, a.width * guide.trailing).padding(.leading, a.width * 0.06)
        HStack {
          Text(guide.name).font(.system(size: max(10, scale * 0.055), weight: .bold))
          Spacer()
          Image(systemName: "ellipsis")
        }.padding(.horizontal, a.width * 0.06).position(x: a.width / 2, y: a.height * 0.061)
        if !guide.icons.isEmpty {
          VStack(spacing: a.height * 0.027) {
            ForEach(guide.icons, id: \.self) {
              Image(systemName: $0).font(.system(size: scale * 0.072, weight: .semibold))
            }
          }.shadow(radius: 2).position(x: a.width * 0.915, y: a.height * 0.63)
        }
        VStack(alignment: .leading, spacing: 3) {
          Text(title.isEmpty ? "Your project" : title).lineLimit(1).font(
            .system(size: max(10, scale * 0.045), weight: .bold))
          Text("Layout simulation").font(.system(size: max(9, scale * 0.038)))
        }.frame(width: a.width * 0.74, alignment: .leading).position(
          x: a.width * 0.43, y: a.height * 0.91)
      }.foregroundStyle(.white)
    }.allowsHitTesting(false)
  }
}

struct LiveShotKey: Equatable {
  var selection: Int
  var revision: UInt64
  var scope: PreviewScope
  var skip: Double
  var audio: Bool
}
@MainActor final class QuickPlayer: ObservableObject {
  @Published var view: AVQueuePlayer?
  @Published var updating = false
  @Published var issue = ""
  private var looper: AVPlayerLooper?
  private var asset: URL?
  private var runner: Runner?
  private var ticket = UUID()
  func clear() {
    ticket = UUID()
    runner?.cancel()
    runner = nil
    view?.pause()
    looper?.disableLooping()
    view?.removeAllItems()
    view = nil
    looper = nil
    if let u = asset { try? fm.removeItem(at: u) }
    asset = nil
    updating = false
  }
  func refresh(
    project: Project, shot: Int, scope: PreviewScope = .shot, audio: Bool = false, skip: Double = 0
  ) async {
    clear()
    issue = ""
    guard project.clips.indices.contains(shot) else { return }
    let current = ticket
    updating = true
    let process = Runner()
    runner = process
    let url = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
    do {
      try await Task.sleep(nanoseconds: 300_000_000)
      try Task.checkCancellation()
      let proxy = project.shotProxy(shot, scope: scope, audio: audio, skip: skip)
      try await withTaskCancellationHandler {
        try await Task.detached(priority: .userInitiated) {
          try process.render(proxy, to: url, edge: 270, previewSource: project, previewSkip: skip)
        }.value
      } onCancel: {
        process.cancel()
      }
      try Task.checkCancellation()
      guard ticket == current else { throw CancellationError() }
      let video = AVURLAsset(url: url)
      let usable = try await video.load(.isPlayable)
      guard usable else { throw Failure("This shot preview cannot be played on this Mac.") }
      try Task.checkCancellation()
      guard ticket == current else { throw CancellationError() }
      let queue = AVQueuePlayer()
      queue.isMuted = !audio
      looper = AVPlayerLooper(player: queue, templateItem: AVPlayerItem(asset: video))
      asset = url
      view = queue
      queue.play()
    } catch {
      try? fm.removeItem(at: url)
      if current == ticket && !Task.isCancelled { issue = error.localizedDescription }
    }
    if ticket == current {
      updating = false
      runner = nil
    }
  }
}
struct LiveShot: View {
  @EnvironmentObject var s: Studio
  @StateObject private var local = QuickPlayer()
  var lead: Double { s.p.previewSkip(s.selection, scope: s.liveScope, at: s.playhead) }
  var body: some View {
    ZStack {
      if let preview = local.view {
        StudioPlayer(player: preview)
      } else if let c = s.current {
        Art(c.asset)
        if local.updating {
          ProgressView().padding(14).background(
            .black.opacity(0.5), in: RoundedRectangle(cornerRadius: 13))
        }
        if !local.issue.isEmpty {
          Text(local.issue).font(.caption).lineLimit(4).padding(12).background(
            .black.opacity(0.8), in: RoundedRectangle(cornerRadius: 10))
        }
      }
    }.task(
      id: LiveShotKey(
        selection: s.liveScope == .full ? 0 : s.selection, revision: s.previewRevision,
        scope: s.liveScope, skip: lead, audio: s.liveAudio)
    ) {
      let skip = lead
      await local.refresh(
        project: s.p, shot: s.selection, scope: s.liveScope, audio: s.liveAudio, skip: skip)
      if !Task.isCancelled, let queue = local.view {
        s.liveStart = s.liveScope == .full ? 0 : s.start + skip
        s.livePlayer = queue
        if let head = s.playhead { s.jump(queue, to: head - s.liveStart) }
      }
    }.onDisappear {
      if s.livePlayer === local.view { s.livePlayer = nil }
      local.clear()
    }
  }
}
struct ViewerImage: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    let size = dimensions(s.p.ratio, 360)
    let ratio = CGFloat(size.0) / CGFloat(size.1)
    Color.clear.overlay {
      ZStack {
        if let player = s.player {
          StudioPlayer(player: player)
        } else if s.live {
          LiveShot()
        } else if let c = s.current {
          Art(c.asset, time: s.sourceFrameTime).overlay {
            GeometryReader { g in
              if s.p.burn && s.p.cues.isEmpty && !c.caption.isEmpty {
                Text(c.caption).font(
                  .system(
                    size: min(g.size.height, g.size.width) * 0.055 * s.p.subtitleSize, weight: .bold
                  )
                ).multilineTextAlignment(.center)
                  .shadow(color: .black, radius: 4).padding(4).background(
                    .black.opacity(s.p.backdrop ? 0.62 : 0), in: RoundedRectangle(cornerRadius: 6)
                  )
                  .frame(width: g.size.width * s.p.textWidth).position(
                    x: g.size.width * s.p.textCenter, y: g.size.height * s.p.position)
              }
            }
          }.onTapGesture { s.inspector = 1 }
        }
        if s.overlayGuide { PlatformOverlay(guide: s.guide, title: s.p.name) }
      }.aspectRatio(ratio, contentMode: .fit)
    }.padding(.horizontal, 14)
  }
}
struct GuideMenu: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    Menu {
      Toggle("Show approximate layout", isOn: $s.overlayGuide)
      Divider()
      Text("Match frame and preview controls")
      ForEach(PlatformGuide.all) { guide in
        Button(guide.name + " · " + guide.ratio) {
          s.guide = guide
          s.overlayGuide = true
          s.p.ratio = guide.ratio
        }
      }
      Divider()
      Button("Fit captions inside guide") { s.fitCaptions() }
    } label: {
      Image(systemName: "viewfinder").foregroundStyle(s.overlayGuide ? Color.minty : Color.muted)
    }.menuStyle(.borderlessButton).fixedSize().help(
      "Simulate platform layouts. Guides do not appear in exports.")
  }
}

extension Studio {
  func fitCaptions() {
    var q = p
    q.position = min(q.position, Double(1 - guide.lower) - 0.075)
    q.textWidth = Double(1 - guide.trailing) - 0.12
    q.textCenter = Double(1 - guide.trailing + 0.06) / 2
    p = q
    status = "Caption area adjusted for " + guide.name
  }
}
