import SwiftUI
import UniformTypeIdentifiers

struct CreateView: View {
  @EnvironmentObject var s: Studio
  @State var replace = false
  @State var previewRequest = false
  var board: Storyboard? { s.p.storyboard }
  var body: some View {
    GeometryReader { g in
      HStack(spacing: 0) {
        ScrollView {
          VStack(alignment: .leading, spacing: 18) {
            HStack {
              Image(systemName: "sparkles").foregroundStyle(Color.minty).font(.title2)
              Text("Director").font(.title2.bold())
              Spacer()
              Button {
                s.page = 14
              } label: {
                Image(systemName: "puzzlepiece.extension")
              }.help("Extensions · reusable project forms")
              Button {
                s.present("History")
              } label: {
                Image(systemName: "clock.arrow.circlepath")
              }
              .help("History and activity")
            }
            Button {
              s.openEpisode()
            } label: {
              HStack {
                Label("Project content", systemImage: "rectangle.stack")
                Spacer()
                Image(systemName: "chevron.right")
              }
            }.buttonStyle(ActionStyle(active: s.p.episode != nil))
            Text("Describe your video").kicker()
            ZStack(alignment: .topLeading) {
              if s.creativePrompt.isEmpty {
                Text(
                  "A 15-second reel with a surprising hook…\n\nDescribe an idea, or put each shot on a new line."
                )
                .foregroundStyle(Color.muted).padding(.horizontal, 6).padding(.top, 1)
              }
              TextEditor(text: $s.creativePrompt).scrollContentBackground(.hidden).font(
                .system(size: 15)
              )
              .frame(minHeight: 137, maxHeight: 210).accessibilityLabel("Video prompt")
            }.padding(12).background(Color.tile, in: RoundedRectangle(cornerRadius: 13))
            if board != nil && s.selectedDirector != nil {
              Toggle("Revise this storyboard", isOn: $s.reviseMode)
            }
            VStack(alignment: .leading, spacing: 11) {
              HStack {
                if let a = s.selectedDirector {
                  Badge(a: a, edge: 28)
                } else {
                  Image(systemName: "desktopcomputer").frame(width: 28, height: 28).foregroundStyle(
                    Color.minty)
                }
                Picker("Director", selection: $s.creativeModel) {
                  Text("On device").tag("On device")
                  ForEach(s.directorModels) { Text($0.id).tag($0.id) }
                }.labelsHidden().frame(maxWidth: .infinity)
                if let a = s.selectedDirector {
                  Button {
                    s.providerChoice = a
                    s.page = 2
                  } label: {
                    Image(systemName: "slider.horizontal.3")
                  }.help("Model and access")
                }
              }
              if let a = s.selectedDirector {
                Button {
                  previewRequest = true
                } label: {
                  Label("Review director request", systemImage: "text.magnifyingglass")
                }
                if a == .codexCLI && s.requestFrames.items.isEmpty {
                  Toggle("Use specialist agents", isOn: $s.group)
                } else {
                  if a != .codexCLI {
                    if s.requestFrames.items.isEmpty {
                      PriceSuggestion(provider: a, input: s.directorRequest)
                    } else {
                      Text("Include image charges in your estimate.").font(.caption)
                        .foregroundStyle(Color.muted)
                    }
                    LabeledContent("Estimate $") {
                      TextField("", value: $s.estimate, format: .number).frame(width: 91)
                    }
                  } else {
                    Text("Single director for frame review.").font(.caption)
                  }
                }
                if !s.p.allowed.contains(a.id) {
                  Text("Enable \(a.id) for this project in AI connections.").font(.caption)
                    .foregroundStyle(.orange)
                }
              } else {
                Text(
                  "Local templates for common subjects. Use one line per shot for full control, or connect an AI director."
                ).font(.callout).foregroundStyle(Color.muted)
              }
            }
            Divider()
            VStack(alignment: .leading, spacing: 11) {
              HStack {
                Text("Footage").kicker()
                Spacer()
                Button {
                  s.openFrames()
                } label: {
                  Label(
                    s.requestFrames.items.isEmpty
                      ? "Review frames" : "\(s.requestFrames.items.count) frames attached",
                    systemImage: "photo.stack")
                }.foregroundStyle(s.requestFrames.items.isEmpty ? Color.muted : Color.minty).help(
                  "Select exact moments from a recording or compare source pictures")
              }
              if !s.requestFrames.items.isEmpty {
                FrameStrip(items: s.requestFrames.items)
                Button("Remove attachments") { s.stagedFrames = nil }
              }
              Picker("Source", selection: $s.sourceMode) {
                ForEach(ProductionChoice.allCases, id: \.rawValue) { option in
                  Text(option.label).tag(option.rawValue)
                }
              }.labelsHidden().frame(maxWidth: .infinity)
              Text(s.production.note).font(.callout).foregroundStyle(Color.muted)
              if s.production != .local {
                Picker("Rights", selection: $s.stockPolicy) {
                  ForEach(StockPolicy.allCases) { Text($0.rawValue).tag($0) }
                }
                if s.stockPolicy == .shareAlike {
                  Text("Check ShareAlike obligations before publishing.").font(.caption)
                    .foregroundStyle(.orange)
                }
              }
            }
            Button {
              s.direct()
            } label: {
              HStack {
                Text(
                  s.reviseMode && s.selectedDirector != nil ? "Revise draft" : "Create storyboard")
                Spacer()
                Image(systemName: "arrow.up.right")
              }.padding(.vertical, 4)
            }.disabled(s.creativePrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
              .buttonStyle(ActionStyle(primary: true)).keyboardShortcut(
                .return, modifiers: .command)
            if !s.referenceCards.isEmpty {
              Text("\(s.referenceCards.count) saved directions").kicker()
              Text(s.referenceCards.prefix(5).map(\.title).joined(separator: " · ")).font(.callout)
                .foregroundStyle(Color.muted)
            }
            Button("Create a motion graphic") { s.openMotion() }
            Button("Projects, templates and calendar") { s.manage() }
            Button("Choose styles and hooks") { s.page = 1 }
            Button("Voice and effects") { s.openSound() }
          }.padding(23)
        }.frame(width: min(376, max(318, g.size.width * 0.26))).background(Color.panel)
        if let board {
          VStack(alignment: .leading, spacing: 0) {
            boardHeader(board)
            Divider()
            ScrollView {
              LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(Array(board.shots.enumerated()), id: \.element.id) { n, shot in
                  ShotRow(shot: shot, index: n, compact: g.size.width < 1240).environmentObject(s)
                }
                Button {
                  let idea = ShotIdea(title: "New shot", caption: "", keywords: "", seconds: 3)
                  s.p.storyboard?.shots.append(idea)
                  s.focusedShot = idea.id
                } label: {
                  Label("Add shot", systemImage: "plus.circle")
                }.buttonStyle(ActionStyle())
              }.padding(21)
            }
            Divider()
            boardFooter(board)
          }
        } else {
          StartInspiration().environmentObject(s)
        }
      }
    }.sheet(isPresented: $previewRequest) {
      VStack(alignment: .leading, spacing: 14) {
        Text("Director request").font(.title2.bold())
        Text(
          "Review the full storyboard prompt, including project context, source details and any previous draft. No request has been sent."
        ).foregroundStyle(Color.muted)
        if !s.requestFrames.items.isEmpty { FrameStrip(items: s.requestFrames.items) }
        ScrollView {
          Text(s.directorRequest).font(.system(.body, design: .monospaced))
            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }.padding(14).background(Color.tile, in: RoundedRectangle(cornerRadius: 9))
        HStack {
          Button("Copy prompt") { copyText(s.directorRequest) }
          Spacer()
          Button("Done") { previewRequest = false }.keyboardShortcut(.cancelAction)
        }
      }.padding(22).frame(width: 690, height: 570)
    }.alert("Replace the current picture edit?", isPresented: $replace) {
      Button("Cancel", role: .cancel) {}
      Button("Build timeline") { s.boardTimeline(append: false) }
    } message: {
      Text(
        "The new storyboard replaces shots, subtitles, graphics and generated sound. Imported music and manual tracks stay in place. You can undo this edit."
      )
    }
  }
  func boardHeader(_ board: Storyboard) -> some View {
    HStack(spacing: 14) {
      VStack(alignment: .leading, spacing: 5) {
        TextField(
          "Film name",
          text: Binding(get: { s.p.storyboard?.title ?? "" }, set: { s.p.storyboard?.title = $0 })
        ).textFieldStyle(.plain).font(.title2.bold()).lineLimit(1)
        Text(
          "\(board.shots.count) shots   ·   \(clock(board.length))   ·   \(board.shots.filter{s.boardAsset($0) != nil}.count) sources linked"
        ).foregroundStyle(Color.muted).font(.callout)
      }
      Spacer()
      Picker("", selection: Binding(get: { board.ratio }, set: { s.p.storyboard?.ratio = $0 })) {
        ForEach(ratios, id: \.self) { Text($0) }
      }.labelsHidden().frame(width: 87)
      Menu {
        Button("Copy shot list") {
          copyText(board.text)
          s.status = "Copied shot list"
        }
        Button("Export storyboard…") {
          let panel = NSSavePanel()
          panel.allowedContentTypes = [.json]
          panel.nameFieldStringValue = "Storyboard.json"
          if panel.runModal() == .OK, let url = panel.url {
            do { try write(board, to: url) } catch { s.error = error.localizedDescription }
          }
        }
        Button("Search for missing footage…") {
          s.find(board.shots.filter { s.boardAsset($0) == nil }, auto: false)
        }
        Button("Find and import missing footage…") {
          s.find(board.shots.filter { s.boardAsset($0) == nil }, auto: true)
        }
        Divider()
        Button("New draft") {
          s.p.storyboard = nil
          s.creativePrompt = ""
          s.choices = [:]
          s.reviseMode = false
        }
      } label: {
        Image(systemName: "ellipsis.circle").font(.title2)
      }.menuStyle(.borderlessButton).fixedSize()
    }.padding(21)
  }
  func boardFooter(_ b: Storyboard) -> some View {
    let drafts = b.shots.filter { s.boardAsset($0) == nil }.count
    return HStack(spacing: 11) {
      if drafts > 0 {
        Text("\(drafts) draft stills will be used.").foregroundStyle(Color.muted).font(.callout)
      } else {
        Label("All shots linked", systemImage: "checkmark.circle.fill").foregroundStyle(Color.minty)
      }
      Spacer()
      if b.shots.contains(where: { !($0.voiceover ?? "").isEmpty || !($0.effect ?? "").isEmpty }) {
        Label("Sound planned", systemImage: "waveform").font(.caption).foregroundStyle(Color.minty)
      }
      if drafts == 0 {
        Button {
          s.openScreenCut()
        } label: {
          Label("Screen cut…", systemImage: "cursorarrow.rays")
        }.buttonStyle(ActionStyle()).help("Find controls and assemble a tutorial as a new project")
      }
      if !s.p.clips.isEmpty {
        Button("Append") { s.boardTimeline(append: true) }.buttonStyle(ActionStyle())
      }
      Button {
        if s.p.clips.isEmpty { s.boardTimeline(append: false) } else { replace = true }
      } label: {
        Label("Build timeline", systemImage: "rectangle.split.3x1")
      }.buttonStyle(ActionStyle(primary: true))
    }.padding(.horizontal, 21).frame(height: 65).background(Color.panel)
  }
}

struct StartInspiration: View {
  @EnvironmentObject var s: Studio
  let prompts = [
    (
      "01", "Vertical reel", "Create a warm 15-second sunset reel with a quiet ending.",
      "art-06", 6
    ),
    (
      "02", "Coffee ritual",
      "A 12-second vertical reel about the first coffee of the day. Warm tones.", "story-01", 0
    ),
    (
      "03", "Mini documentary",
      "A 30-second horizontal film about Earth through an astronaut’s eyes.",
      "sample:6", 6
    ),
    (
      "04", "Ocean diary", "Make a 20-second cinematic ocean documentary, no text, 16:9.",
      "story-10", 2
    ),
  ]
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 26) {
        ZStack(alignment: .bottomLeading) {
          Art(6)
          LinearGradient(
            colors: [.black.opacity(0.8), .clear], startPoint: .leading, endPoint: .trailing)
          LinearGradient(
            colors: [.black.opacity(0.75), .clear], startPoint: .bottom, endPoint: .top)
          VStack(alignment: .leading, spacing: 13) {
            HStack {
              Circle().fill(Color.minty).frame(width: 7, height: 7)
              Text("CREATE").font(.system(size: 12, weight: .semibold)).tracking(1.7)
            }.foregroundStyle(Color.minty)
            Text("What are you building?").font(.system(size: 36, weight: .bold)).lineLimit(2)
            Text(
              "Share a launch, teach a workflow or turn a screen recording into a product story."
            ).font(.title3).foregroundStyle(.white.opacity(0.9)).frame(
              maxWidth: 430, alignment: .leading)
            HStack(spacing: 10) {
              Button("Project content") { s.openEpisode() }.buttonStyle(ActionStyle(primary: true))
              Button("New project") {
                s.new(Project())
                s.page = 4
              }.buttonStyle(ActionStyle())
              Button("My projects") { s.manage() }.buttonStyle(ActionStyle())
              Button("Open…") { s.open() }.buttonStyle(ActionStyle())
              Button("Import storyboard…") { s.importBoard() }.buttonStyle(ActionStyle())
            }.padding(.top, 7)
          }.padding(32)
        }.frame(height: 287).clipShape(RoundedRectangle(cornerRadius: 18))
        VStack(alignment: .leading, spacing: 12) {
          HStack {
            Text("Start with your project").font(.title2.bold())
            Spacer()
            TutorialMenu().fixedSize()
          }
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 11)], spacing: 11) {
            ForEach([ContentKind.launch, .demo, .lesson, .journal, .release, .documentary]) {
              item in
              Button {
                s.openEpisode(item)
              } label: {
                HStack(spacing: 10) {
                  Image(systemName: item.symbol).foregroundStyle(Color.minty).frame(width: 22)
                  Text(item.id).font(.headline)
                  Spacer()
                  Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(Color.muted)
                }.card(13)
              }.buttonStyle(.plain)
            }
          }
        }
        HStack {
          Text("Try a prompt").font(.title2.bold())
          Spacer()
          Button("Browse library") { s.page = 1 }
        }
        LazyVGrid(
          columns: [GridItem(.flexible(), spacing: 17), GridItem(.flexible())], spacing: 17
        ) {
          ForEach(prompts, id: \.0) { item in
            Button {
              s.creativePrompt = item.2
            } label: {
              HStack(alignment: .top, spacing: 14) {
                let shot = ShotIdea(title: "", caption: "", keywords: "", seconds: 3, plate: item.3)
                Art(s.plateAsset(shot, index: item.4)).frame(width: 104, height: 111).clipShape(
                  RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 8) {
                  HStack {
                    Text(item.1).font(.headline)
                    Spacer()
                    Image(systemName: "arrow.up.left").foregroundStyle(Color.minty)
                  }
                  Text(item.2).foregroundStyle(Color.muted).font(.system(size: 14))
                    .multilineTextAlignment(.leading).lineLimit(4).fixedSize(
                      horizontal: false, vertical: true)
                }.padding(.top, 5)
              }.frame(maxWidth: .infinity, alignment: .leading).card(13)
            }.buttonStyle(.plain)
          }
        }
        Button {
          s.page = 3
        } label: {
          Label("Find trending song names for your video", systemImage: "music.note.list")
        }.buttonStyle(.plain).foregroundStyle(Color.minty)
      }.padding(26)
    }
  }
}

extension Studio {
  func importBoard() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.json]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      var board = try JSONDecoder().decode(Storyboard.self, from: Data(contentsOf: url))
      guard board.valid else { throw Failure("Invalid storyboard settings.") }
      for n in board.shots.indices where boardAsset(board.shots[n]) == nil {
        board.shots[n].assetID = nil
      }
      creativePrompt = board.brief
      setBoard(board)
    } catch { self.error = error.localizedDescription }
  }
}
