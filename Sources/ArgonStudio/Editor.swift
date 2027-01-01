import AVKit
import SwiftUI

extension Color {
  init(hex: String) {
    let n = Int(hex.replacingOccurrences(of: "#", with: ""), radix: 16) ?? 0
    self.init(
      red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255,
      blue: Double(n & 255) / 255)
  }
  static let ink = Color(hex: "121316"), panel = Color(hex: "1b1c20"), tile = Color(hex: "292b31"),
    minty = Color(hex: "83f0c6"), muted = Color(hex: "a5a8b2")
}
struct ActionStyle: ButtonStyle {
  var active = false, primary = false
  func makeBody(configuration c: Configuration) -> some View {
    c.label.font(.system(size: 13, weight: .medium)).padding(.horizontal, 12).padding(.vertical, 8)
      .foregroundStyle(primary ? Color.black : active ? .minty : .white)
      .background(
        primary ? Color.minty : active ? Color(hex: "2b3c38") : Color.tile,
        in: RoundedRectangle(cornerRadius: 8)
      )
      .opacity(c.isPressed ? 0.6 : 1)
  }
}
extension View {
  func card(_ amount: CGFloat = 16) -> some View {
    padding(amount).background(Color.panel, in: RoundedRectangle(cornerRadius: 13)).overlay(
      RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.10)))
  }
  func kicker() -> some View {
    font(.system(size: 11, weight: .semibold)).tracking(1.1).textCase(.uppercase).foregroundStyle(
      Color.muted)
  }
}
struct Art: View {
  let a: Asset
  @State var frame: NSImage?
  var time = 0.0
  var fitToGrid = false
  var turns = 0
  var flip = false
  var cacheID: String { a.path + (a.kind == "video" ? "@" + number(time) : "") }
  init(
    _ asset: Asset, time: Double = 0, fitToGrid: Bool = false, turns: Int = 0, flip: Bool = false
  ) {
    a = asset
    self.time = time
    self.fitToGrid = fitToGrid
    self.turns = turns
    self.flip = flip
  }
  init(_ n: Int) { a = Asset(path: "sample:\(n)", kind: "image", length: 5) }
  var body: some View {
    GeometryReader { g in
      ZStack {
        Color.black
        if let f = frame {
          if a.drawing?.transparent == true && !fitToGrid {
            Image(nsImage: f).resizable().scaledToFit().frame(
              width: g.size.width, height: g.size.height
            ).background(Color.tile)
          } else if fitToGrid {
            let rotated = turns % 2 != 0
            Image(nsImage: f).resizable().frame(
              width: rotated ? g.size.height : g.size.width,
              height: rotated ? g.size.width : g.size.height
            )
            .rotationEffect(.degrees(Double(turns) * 90)).scaleEffect(x: flip ? -1 : 1, y: 1)
          } else {
            Image(nsImage: f).resizable().scaledToFill().frame(
              width: g.size.width, height: g.size.height)
          }
        } else {
          Image(systemName: a.kind == "audio" ? "waveform" : "photo").foregroundStyle(.secondary)
        }
      }.frame(width: g.size.width, height: g.size.height).clipped()
    }.task(id: cacheID) {
      frame = nil
      if let img = Self.cache.object(forKey: cacheID as NSString) {
        frame = img
        return
      }
      let path = a.url
      if let drawing = a.drawing, drawing.valid,
        let n = drawing.cels.lastIndex(where: { !$0.strokes.isEmpty })
      {
        let size = dimensions(drawing.ratio, 300)
        if let picture = drawing.image(
          time > 0 ? drawing.index(at: Int(min(time, drawing.seconds) * Double(drawing.fps))) : n,
          width: size.0, height: size.1)
        {
          frame = NSImage(cgImage: picture, size: .zero)
        }
      } else if a.kind == "video" {
        let gen = AVAssetImageGenerator(asset: AVURLAsset(url: path))
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 1400, height: 900)
        if time > 0 {
          gen.requestedTimeToleranceBefore = CMTime(seconds: 1.0 / 60, preferredTimescale: 600)
          gen.requestedTimeToleranceAfter = CMTime(seconds: 1.0 / 60, preferredTimescale: 600)
        }
        if let image = try? await gen.image(at: CMTime(seconds: time, preferredTimescale: 60000)),
          !Task.isCancelled
        {
          frame = NSImage(cgImage: image.image, size: .zero)
        }
      } else if a.kind == "image", let src = CGImageSourceCreateWithURL(path as CFURL, nil),
        let img = CGImageSourceCreateThumbnailAtIndex(
          src, 0,
          [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1664,
          ] as CFDictionary)
      {
        frame = NSImage(cgImage: img, size: .zero)
      }
      if let frame {
        Self.cache.countLimit = 40
        Self.cache.setObject(frame, forKey: cacheID as NSString)
      }
    }
  }
  static let cache = NSCache<NSString, NSImage>()
}
struct Root: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 0) {
        if s.page != 5 {
          header
          Divider()
        }
        switch s.page {
        case 1: LibraryView()
        case 2: Connections()
        case 3: SongsView()
        case 4: CreateView()
        case 5: Welcome()
        case 6: WorkspaceView()
        case 7: MotionStudio()
        case 8: LanguageRoom()
        case 9: CommunityRoom(hub: s.community)
        case 10: SoundRoom()
        case 11: ContentRoom()
        case 12: FrameRoom()
        case 13: DrawingRoom(session: s.drawing)
        case 14: ExtensionRoom()
        case 15: ContinuityRoom(state: s.castEdit)
        case 16:
          if let session = s.screenSession {
            ScreenWorkshop(session: session)
          } else {
            CreateView()
          }
        case 17:
          if let state = s.maskSession { MaskRoom(state: state) } else { FrameRoom() }
        default: Editor()
        }
      }.disabled(s.busy)
      if s.page != 5 || s.busy {
        Divider()
        HStack(spacing: 12) {
          if s.busy {
            ProgressView().controlSize(.small)
            Button("Stop") { s.stop() }.buttonStyle(.bordered)
          } else {
            Circle().fill(Color.minty).frame(width: 7, height: 7)
          }
          Text(s.status).lineLimit(1).textSelection(.enabled)
          Spacer()
          if s.page != 5 {
            Text(
              "\(s.p.clips.count) shots   ·   \(s.p.ratio)   ·   \(s.p.fps) fps   ·   \(clock(s.p.duration))"
            ).monospacedDigit()
            Divider().frame(height: 13)
            Button(s.rendering == nil ? "Render queue" : "Queue · " + s.renderState) {
              s.present("Queue")
            }.disabled(s.busy)
            Divider().frame(height: 13)
            Button("Production desk") { s.present("Desk") }.disabled(s.busy)
            Divider().frame(height: 13)
            Button("Project details") { s.present("Project") }.disabled(s.busy)
          }
        }.font(.caption).foregroundStyle(Color.muted).padding(.horizontal, 16).frame(height: 32)
          .background(Color.panel)
      }
    }.background(Color.ink).preferredColorScheme(.dark).tint(Color.minty)
      .frame(minWidth: 1100, minHeight: 720)
      .sheet(isPresented: $s.showing) {
        if s.sheet == "Desk" { Desk().environmentObject(s) } else { Details().environmentObject(s) }
      }
      .alert(
        "Argon Studio",
        isPresented: Binding(get: { s.error != nil }, set: { if !$0 { s.error = nil } })
      ) {
        Button("OK") { s.error = nil }
      } message: {
        Text(s.error ?? "")
      }
      .onChange(of: s.page) { _, _ in
        s.player?.pause()
        if s.page != 16 { s.screenSession = nil }
        if s.page != 17 { s.maskSession = nil }
        s.apiKey = ""
      }
  }
  var header: some View {
    HStack(spacing: 14) {
      Wordmark()
      Text("Argon Studio").font(.system(size: 16, weight: .bold))
      Divider().frame(height: 20)
      Menu {
        Button("Projects and versions…") { s.manage() }
        Button("Project content") { s.openEpisode() }
        Button("Review source frames") { s.openFrames() }
        Button("Next episode…") { s.freshEpisode() }
        Button("Sound studio") { s.openSound() }
        Button("Community Prompts") { s.page = 9 }
        Button("Extensions") { s.page = 14 }
        Button("Assets and fonts") { s.manage("Assets") }
        Button("Versions, workflows and results") { s.manage("Delivery") }
        Button("Translation and dubbing") { s.openLanguages() }
        Button("Motion studio") { s.openMotion() }
        Button("Drawing") { s.openDrawing() }
        Button("Characters and continuity") { s.manage("Characters") }
        Button("Save version…") { s.capture(.version) }
        Divider()
        Button("New project") {
          s.new(Project())
          s.page = 4
        }
        Button("Open project…") { s.open() }
        Button("Save") { s.save() }
        Button("Save as…") { s.save(as: true) }
        Divider()
        Button("Project details") { s.present("Project") }
        Button("Earlier projects…") { s.open(versions: true) }
        Button("Load sample") { s.new(.demo()) }
        TutorialMenu()
        Button("Load Persian caption sample") { s.new(.demo(persian: true)) }
        Divider()
        Button("Welcome and sign-in…") { s.page = 5 }
      } label: {
        Text(s.p.name).lineLimit(1)
      }.menuStyle(.borderlessButton).frame(maxWidth: 150)
      Spacer()
      HStack(spacing: 3) {
        ForEach([4, 0, 1, 10, 3, 2], id: \.self) { n in
          Button {
            if n == 10 { s.openSound() } else { s.page = n }
          } label: {
            Label(
              n == 10 ? "Sound" : ["Editor", "Library", "AI connections", "Songs", "Create"][n],
              systemImage: n == 10
                ? "waveform"
                : [
                  "rectangle.split.3x1", "square.grid.2x2", "cable.connector", "music.note",
                  "sparkles",
                ][n])
          }
          .buttonStyle(
            ActionStyle(
              active: s.page == n || (s.page == 9 && n == 1)
                || ([11, 12].contains(s.page) && n == 4)))
        }
      }.padding(4).background(Color.ink, in: RoundedRectangle(cornerRadius: 11))
      Spacer()
      Button {
        s.undo()
      } label: {
        Image(systemName: "arrow.uturn.backward")
      }.disabled(s.undoStack.isEmpty).help("Undo last edit")
      Button {
        s.redo()
      } label: {
        Image(systemName: "arrow.uturn.forward")
      }.disabled(s.redoStack.isEmpty).help("Redo")
      Button {
        s.present("Export")
      } label: {
        Label("Export", systemImage: "square.and.arrow.up")
      }.buttonStyle(ActionStyle(primary: true)).disabled(s.p.clips.isEmpty)
    }.buttonStyle(.plain).padding(.horizontal, 20).frame(height: 64).background(Color.panel)
  }
}
struct Editor: View {
  @EnvironmentObject var s: Studio
  @ViewBuilder func side(
    _ media: Bool, _ sizes: (media: CGFloat, inspector: CGFloat, track: CGFloat)
  ) -> some View {
    if media {
      Media().frame(width: sizes.media).background(Color.panel)
    } else {
      VStack(spacing: 12) {
        Picker("", selection: $s.inspector) {
          Text("Codex").tag(0)
          Text("Inspector").tag(1)
          Text("Audio").tag(2)
          Text("Layers").tag(3)
        }.labelsHidden().pickerStyle(.segmented)
        if s.inspector == 0 {
          AssistantPanel()
        } else if s.inspector == 1 {
          Inspector()
        } else if s.inspector == 2 {
          Mixer()
        } else {
          LayerPanel()
        }
      }.padding(15).frame(width: sizes.inspector).background(Color.panel)
    }
  }
  var body: some View {
    GeometryReader { g in
      let layout = s.workspaceLayout
      let sizes = layout.sizes(
        g.size.width, height: g.size.height, mediaHidden: s.hideMedia,
        inspectorHidden: s.hideInspector)
      VStack(spacing: 0) {
        if layout.timelineFirst {
          TimelineView().frame(height: sizes.track)
          Divider()
        }
        HStack(spacing: 0) {
          if layout.reverse ? !s.hideInspector : !s.hideMedia {
            side(!layout.reverse, sizes)
            Divider()
          }
          Viewer()
          if layout.reverse ? !s.hideMedia : !s.hideInspector {
            Divider()
            side(layout.reverse, sizes)
          }
        }.frame(maxHeight: .infinity)
        if !layout.timelineFirst {
          Divider()
          TimelineView().frame(height: sizes.track)
        }
      }
    }.dropDestination(for: URL.self) { items, _ in
      s.importFiles(items)
      return true
    }
  }
}
struct Media: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Button("Project media") { s.manage("Assets") }.font(.headline).buttonStyle(.plain).help(
          "Open asset manager")
        Spacer()
        Button {
          s.importFiles()
        } label: {
          Image(systemName: "plus")
        }.help("Import video, images or audio")
      }
      Picker("", selection: $s.mediaTab) {
        Text("Footage").tag(0)
        Text("Audio").tag(1)
      }.labelsHidden().pickerStyle(.segmented)
      ScrollView {
        LazyVGrid(
          columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 14
        ) {
          ForEach(s.p.media.filter { ($0.kind == "audio") == (s.mediaTab == 1) }) { a in
            VStack(alignment: .leading, spacing: 6) {
              Art(a).aspectRatio(1.68, contentMode: .fit)
                .overlay(alignment: .bottomTrailing) {
                  Text(a.length < 1 ? String(format: "%.2fs", a.length) : clock(a.length)).font(
                    .caption2.monospacedDigit()
                  ).padding(3).background(
                    .black.opacity(0.65), in: RoundedRectangle(cornerRadius: 4)
                  ).padding(5)
                }
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .overlay(
                  RoundedRectangle(cornerRadius: 7).stroke(
                    s.current?.asset.id == a.id ? Color.minty : .clear, lineWidth: 2))
              Text(a.name).font(.caption).lineLimit(1).truncationMode(.middle)
            }.contentShape(Rectangle()).onTapGesture(count: 2) { s.add(a) }.onTapGesture {
              if let idx = s.p.clips.firstIndex(where: { $0.asset.id == a.id }) {
                s.choose(idx)
              } else {
                s.add(a)
              }
            }
            .contextMenu {
              Button("Append to timeline") { s.add(a) }
              if a.kind == "audio" { Button("Add as music") { s.add(a, as: "Music") } }
              Button("Remove from media bin") { s.p.media.removeAll { $0.id == a.id } }
            }
          }
        }.padding(3)
      }
      Divider()
      Button {
        s.importFiles()
      } label: {
        Label("Import media", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity)
      }.buttonStyle(ActionStyle())
      Text("Drop files into the editor. Double-click a source to append it.").font(.caption)
        .foregroundStyle(Color.muted)
    }.padding(15)
  }
}
struct Viewer: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Button {
          s.hideMedia.toggle()
        } label: {
          Image(systemName: "sidebar.left")
        }.buttonStyle(.plain).help("Toggle media panel")
        if s.player != nil {
          Label("Program", systemImage: "display")
        } else {
          if !s.live { Label("Source frame", systemImage: "display").lineLimit(1) }
          Toggle("Live", isOn: $s.live).toggleStyle(.button).help(
            "Automatically render a preview as you edit. Choose a shot, a sequence or the whole cut."
          ).onChange(of: s.live) { _, on in if !on { s.liveAudio = false } }
          if s.live {
            Menu {
              Picker("Live preview", selection: $s.liveScope) {
                ForEach(PreviewScope.allCases) { mode in
                  Text(mode.id + " · " + mode.note).tag(mode)
                }
              }.pickerStyle(.inline)
            } label: {
              Text(s.liveScope.id)
            }.fixedSize().help(s.liveScope.note)
            Button {
              s.liveAudio.toggle()
            } label: {
              Image(systemName: s.liveAudio ? "speaker.wave.2.fill" : "speaker.slash")
                .foregroundStyle(s.liveAudio ? Color.minty : Color.muted)
            }.buttonStyle(.plain).help(
              s.liveAudio ? "Mute live preview" : "Preview the mix with picture"
            )
            .accessibilityLabel(s.liveAudio ? "Mute live preview" : "Listen to live preview")
          }
        }
        Spacer()
        Picker("", selection: $s.p.ratio) { ForEach(ratios, id: \.self) { Text($0) } }
          .labelsHidden().frame(width: 86)
        Toggle("Fit", isOn: $s.p.fit).toggleStyle(.checkbox)
        GuideMenu()
        Button {
          s.hideInspector.toggle()
        } label: {
          Image(systemName: "sidebar.right")
        }.buttonStyle(.plain).help("Toggle inspector")
      }.padding(.horizontal, 16).frame(height: 44).foregroundStyle(Color.muted)
      if s.current != nil {
        ViewerImage()
      } else {
        ContentUnavailableView(
          "Create your first scene", systemImage: "film",
          description: Text("Import a video, drop an image here or generate a visual."))
      }
      HStack {
        PlaybackClock()
        Spacer()
        Button {
          s.choose(s.selection - 1)
        } label: {
          Image(systemName: "backward.end.fill")
        }
        Button {
          s.preview()
        } label: {
          Label(s.player == nil ? "Render preview" : "Replay", systemImage: "play.fill")
        }.disabled(s.p.clips.isEmpty)
        Button {
          s.choose(s.selection + 1)
        } label: {
          Image(systemName: "forward.end.fill")
        }
        Spacer()
        Button {
          s.p.burn.toggle()
        } label: {
          Image(systemName: "captions.bubble").foregroundStyle(s.p.burn ? Color.minty : .secondary)
        }.help("Toggle captions")
        if s.player != nil { Button("Source") { s.invalidate() } }
      }.buttonStyle(.plain).padding(.horizontal, 17).frame(height: 52)
    }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(hex: "0e0f11"))
  }
}
struct TimelineView: View {
  @EnvironmentObject var s: Studio
  var zoom: Double { s.workspaceLayout.zoom }
  var body: some View {
    VStack(spacing: 6) {
      HStack(spacing: 17) {
        Text("Timeline").font(.headline)
        EditingLayoutMenu()
        Button {
          s.present("Captions")
        } label: {
          Image(systemName: "captions.bubble")
        }.help("SRT and timed captions")
        Divider().frame(height: 18)
        Button {
          s.hideInspector = false
          s.inspector = 1
        } label: {
          Label("Edit shot", systemImage: "slider.horizontal.3")
        }
        Button {
          s.move(-1)
        } label: {
          Image(systemName: "arrow.left")
        }.help("Move earlier")
        Button {
          s.move(1)
        } label: {
          Image(systemName: "arrow.right")
        }.help("Move later")
        Button {
          s.splitHere()
        } label: {
          Image(systemName: "scissors")
        }.help("Split selected clip at playhead or midpoint")
        Button {
          s.duplicateClip()
        } label: {
          Image(systemName: "plus.square.on.square")
        }.help("Duplicate")
        Button {
          s.removeClip()
        } label: {
          Image(systemName: "trash")
        }.help("Delete selected clip")
        Spacer()
        Text(s.current?.asset.name ?? "").lineLimit(1).foregroundStyle(Color.muted)
        Spacer()
        Image(systemName: "minus")
        Slider(value: $s.workspaceLayout.zoom, in: 1...32).frame(width: 115).help("Timeline zoom")
        Image(systemName: "plus")
      }.buttonStyle(.plain).padding(.horizontal, 18).frame(height: 36)
      Divider()
      GeometryReader { g in
        let scale = max((g.size.width - 140) / max(s.p.duration, 1) * zoom, 0.05)
        let width = max(1, s.p.duration * scale)
        let layers = !s.p.layers.isEmpty
        let rows = layers ? 1 : 0
        let film = max(24, g.size.height - 108 - CGFloat(rows * 26))
        let starts = MediaCore.offsets(s.p.clips.map(\.seconds))
        HStack(spacing: 0) {
          VStack(alignment: .leading, spacing: 4) {
            Label("Time", systemImage: "timer").frame(height: 16)
            Label("Captions", systemImage: "captions.bubble").frame(height: 24)
            Label("Picture", systemImage: "film").frame(height: film)
            if layers {
              Button {
                s.hideInspector = false
                s.inspector = 3
              } label: {
                Label("Layers", systemImage: "square.3.layers.3d")
              }.frame(height: 22)
            }
            Button {
              s.hideInspector = false
              s.inspector = 2
            } label: {
              Label("Voice / FX", systemImage: "mic")
            }.frame(height: 24)
            Button {
              s.hideInspector = false
              s.inspector = 2
            } label: {
              Label("Music", systemImage: "music.note")
            }.frame(height: 24)
          }.buttonStyle(.plain).font(.caption).foregroundStyle(Color.muted).padding(.leading, 17)
            .frame(width: 126, alignment: .leading)
          ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 4) {
              TimelineRuler(scale: scale, width: width)
              captionLane(scale, width)
              HStack(spacing: 0) {
                ForEach(Array(s.p.clips.enumerated()), id: \.element.id) { i, c in
                  let w = c.seconds * scale
                  ClipStrip(clip: c, index: i, scale: scale, begin: starts[i], film: film)
                    .frame(width: w, height: film).clipped()
                }
              }
              if layers { layerLane(scale, width) }
              audioLane(false, scale)
              audioLane(true, scale)
            }.frame(width: width, alignment: .leading)
              .overlay(alignment: .leading) { PlaybackClock(scale: scale).allowsHitTesting(false) }
          }
        }
      }.padding(.bottom, 7)
    }.background(Color.panel)
  }
  func captionLane(_ scale: Double, _ width: Double) -> some View {
    ZStack(alignment: .leading) {
      Color.ink
      ForEach(s.p.visibleCaptions) { item in
        let w = max(0, (item.end - item.start) * scale - 1)
        Text(item.text).lineLimit(1).font(.caption).frame(width: w, height: 24)
          .background(Color(hex: "403955"), in: RoundedRectangle(cornerRadius: 4))
          .clipped().offset(x: item.start * scale).help(item.text)
      }
    }.frame(width: width, height: 24).clipped().onTapGesture { s.present("Captions") }
  }
  func layerLane(_ scale: Double, _ width: Double) -> some View {
    ZStack(alignment: .leading) {
      Color.ink
      ForEach(s.p.layers) { layer in
        TrackBlock(
          id: layer.id, title: layer.asset?.name ?? layer.text, color: Color(hex: "6e4c2d"),
          start: layer.start, length: layer.duration, scale: scale, sound: nil
        )
        .opacity(layer.visible ? 1 : 0.38)
      }
    }.frame(width: width, height: 22).clipped()
  }
  func audioLane(_ music: Bool, _ scale: Double) -> some View {
    let width = max(1, s.p.duration * scale)
    return ZStack(alignment: .leading) {
      Color.ink
      if s.p.sounds.filter({ ($0.role == "Music") == music }).isEmpty {
        Text(music ? "+ Add authorized music" : "+ Add narration or effects").font(.caption)
          .foregroundStyle(.secondary).padding(.leading, 10)
      }
      ForEach(s.p.sounds.filter { ($0.role == "Music") == music }) { sound in
        TrackBlock(
          id: sound.id, title: sound.asset.name,
          color: music ? Color(hex: "24416a") : Color(hex: "194b41"),
          start: sound.offset, length: sound.length, scale: scale, sound: sound)
      }
    }.frame(width: width, height: 24).clipped().onTapGesture {
      if s.p.sounds.filter({ ($0.role == "Music") == music }).isEmpty {
        if music { s.page = 3 } else { s.openSound() }
      } else {
        s.hideInspector = false
        s.inspector = 2
      }
    }
  }
}
