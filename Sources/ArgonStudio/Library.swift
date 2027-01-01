import AVKit
import SwiftUI
import UniformTypeIdentifiers

struct PreviewArt: View {
  let card: Resource
  var body: some View {
    ZStack {
      if let u = card.poster {
        Art(Asset(path: u.path, kind: "image", length: 3.6))
      } else {
        let colors =
          card.colors.isEmpty
          ? [Color(hex: "163947"), Color(hex: "443267")] : card.colors.map { Color(hex: $0) }
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
        Text(card.demo.title).font(.title2.bold()).foregroundStyle(.white).shadow(radius: 6)
          .multilineTextAlignment(.center).padding(12)
      }
    }.aspectRatio(16 / 9, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 9))
  }
}
struct GalleryPlayer: View {
  let card: Resource
  @State var player: AVQueuePlayer?
  @State var loop: AVPlayerLooper?
  func stop() {
    player?.pause()
    loop?.disableLooping()
    player?.removeAllItems()
    loop = nil
    player = nil
  }
  var body: some View {
    VStack(spacing: 9) {
      if let player {
        StudioPlayer(player: player).aspectRatio(16 / 9, contentMode: .fit).clipShape(
          RoundedRectangle(cornerRadius: 11))
        Button("Close preview") { stop() }.buttonStyle(.plain).font(.callout).foregroundStyle(
          Color.minty)
      } else {
        Button {
          if let u = card.movie {
            let q = AVQueuePlayer()
            q.isMuted = true
            loop = AVPlayerLooper(player: q, templateItem: AVPlayerItem(url: u))
            player = q
            q.play()
          }
        } label: {
          PreviewArt(card: card).overlay {
            if card.movie != nil {
              Image(systemName: "play.fill").font(.system(size: 20)).padding(18).background(
                .black.opacity(0.68), in: Circle())
            }
          }
        }.buttonStyle(.plain).accessibilityLabel("Play silent example").disabled(card.movie == nil)
      }
    }.onDisappear { stop() }.onChange(of: card.id) { _, _ in stop() }
  }
}
struct LibraryView: View {
  @EnvironmentObject var s: Studio
  @State var draft: Resource?
  let icons = [
    "film", "paintpalette", "move.3d", "circle.lefthalf.filled", "textformat", "text.quote",
    "waveform", "music.note", "aspectratio", "book", "chart.line.uptrend.xyaxis", "figure.walk",
    "circle.dotted", "person", "mountain.2", "camera", "video", "sun.max", "captions.bubble",
    "rectangle.on.rectangle", "sparkles", "text.book.closed", "square.grid.3x3", "photo", "bolt",
  ]
  var body: some View {
    let found = s.shown
    let current = found.first { $0.id == s.libraryID } ?? found.first
    return GeometryReader { geo in
      HStack(spacing: 0) {
        VStack(alignment: .leading, spacing: 10) {
          HStack {
            Text("Library").font(.title2.bold())
            Spacer()
            Menu {
              Button("New card…") {
                draft = Resource(
                  id: UUID().uuidString, category: s.selectedCategory, title: "", detail: "",
                  prompt: "", url: "", colors: [])
              }
              Button("Duplicate selection…") { if let r = current { duplicate(r) } }.disabled(
                current == nil)
              Button("Import pack…") {
                do { try s.installPack() } catch { s.error = error.localizedDescription }
              }
              Button("Export this collection…") { s.exportCards(found) }.disabled(found.isEmpty)
            } label: {
              Image(systemName: "plus.circle").font(.title2)
            }.menuStyle(.borderlessButton).fixedSize()
          }.padding(.bottom, 4)
          Button {
            s.page = 9
          } label: {
            Label("Community Prompts", systemImage: "person.2").font(
              .system(size: 12, weight: .semibold)
            ).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
          }.buttonStyle(ActionStyle(active: true))
          Button {
            s.page = 14
          } label: {
            Label("Extensions", systemImage: "puzzlepiece.extension")
              .font(.system(size: 12, weight: .semibold)).frame(maxWidth: .infinity)
          }.buttonStyle(ActionStyle())
          Toggle("Saved only", isOn: $s.savedOnly)
          Divider()
          ScrollView {
            VStack(alignment: .leading, spacing: 4) {
              ForEach(Array(s.libraryGroups.enumerated()), id: \.element) { n, cat in
                Button {
                  s.resetGallery(cat)
                } label: {
                  HStack(spacing: 8) {
                    Image(systemName: n < icons.count ? icons[n] : "folder").frame(width: 17)
                    Text(cat).lineLimit(1).minimumScaleFactor(0.78)
                    Spacer(minLength: 0)
                  }
                }.buttonStyle(
                  ActionStyle(
                    active: cat == s.selectedCategory && s.search.isEmpty && s.matches == nil))
              }
            }
          }
          Button {
            s.inspireMore()
          } label: {
            Label("More with Codex", systemImage: "sparkles").frame(maxWidth: .infinity)
          }.buttonStyle(ActionStyle())
        }.padding(16).frame(width: 211).background(Color.panel)
        VStack(spacing: 0) {
          HStack {
            Text(s.matches != nil ? "Related" : s.search.isEmpty ? s.selectedCategory : "Results")
              .font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.71)
            Text("\(found.count)").font(.callout.monospacedDigit()).foregroundStyle(Color.muted)
            Spacer(minLength: 4)
            TextField("Search library", text: $s.search).textFieldStyle(.roundedBorder).frame(
              width: geo.size.width > 1250 ? 169 : 121)
            Button(s.matches == nil ? "Related" : "Reset") {
              if s.matches == nil { s.related() } else { s.resetGallery(s.selectedCategory) }
            }
          }.padding(19)
          Divider()
          ScrollViewReader { reader in
            ScrollView {
              LazyVGrid(
                columns: [
                  GridItem(.adaptive(minimum: geo.size.width > 1280 ? 211 : 163), spacing: 14)
                ], alignment: .leading, spacing: 15
              ) {
                ForEach(found) { r in
                  Button {
                    s.libraryID = r.id
                  } label: {
                    VStack(alignment: .leading, spacing: 9) {
                      PreviewArt(card: r).overlay(alignment: .topTrailing) {
                        if s.p.favorites.contains(r.id) {
                          Image(systemName: "heart.fill").foregroundStyle(Color.minty).padding(7)
                            .background(.black.opacity(0.62), in: Circle()).padding(6)
                        }
                      }
                      Text(r.title).font(.system(size: 14, weight: .semibold))
                        .multilineTextAlignment(.leading).lineLimit(2).frame(
                          maxWidth: .infinity, minHeight: 32, alignment: .topLeading)
                      HStack {
                        Text(r.demo.title).foregroundStyle(Color.muted).font(.caption).lineLimit(1)
                        Spacer(minLength: 3)
                        if r.movie != nil {
                          Image(systemName: "play.rectangle").foregroundStyle(Color.muted)
                        }
                      }
                    }.card(10).overlay(
                      RoundedRectangle(cornerRadius: 13).stroke(
                        current?.id == r.id ? Color.minty : .clear, lineWidth: 1.5))
                  }.buttonStyle(.plain).id(r.id).contextMenu {
                    Button("Use as prompt") { s.useAsDirection(r) }
                    Button("Create example storyboard") { s.makeExample(r) }
                    Button("Duplicate…") { duplicate(r) }
                    Button("Export card…") { s.exportCards([r]) }
                  }
                }
              }.padding(18)
              if found.isEmpty {
                ContentUnavailableView(
                  "No matching cards", systemImage: "square.grid.2x2",
                  description: Text("Try a broader phrase or clear Saved only."))
              }
            }.onChange(of: s.selectedCategory) { _, _ in
              if let id = s.shown.first?.id { reader.scrollTo(id, anchor: .top) }
            }
          }
        }
        ScrollView {
          if let item = current {
            GalleryDetails(r: item).environmentObject(s).id(item.id)
          }
        }.frame(width: min(392, max(311, geo.size.width * 0.263))).background(Color.panel)
      }
    }.onChange(of: s.search) { _, _ in
      s.matches = nil
      s.libraryID = s.shown.first?.id ?? ""
    }
    .onChange(of: s.savedOnly) { _, _ in s.libraryID = s.shown.first?.id ?? "" }
    .sheet(item: $draft) { card in CardEditor(card: card).environmentObject(s) }
  }
  func duplicate(_ r: Resource) {
    var item = r
    item.id = UUID().uuidString
    item.previewID = r.previewID ?? r.id
    item.title = r.title + " · copy"
    draft = item
  }
}
struct GalleryDetails: View {
  @EnvironmentObject var s: Studio
  let r: Resource
  @State var alternate = false
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack {
        Text(r.category).kicker().lineLimit(1)
        Spacer()
        Button {
          if s.p.favorites.contains(r.id) {
            s.p.favorites.removeAll { $0 == r.id }
          } else {
            s.p.favorites.append(r.id)
          }
        } label: {
          Image(systemName: s.p.favorites.contains(r.id) ? "heart.fill" : "heart").foregroundStyle(
            Color.minty)
        }.help("Save to project moodboard")
      }
      Text(r.title).font(.title2.bold()).textSelection(.enabled)
      GalleryPlayer(card: r)
      Text(r.detail).font(.callout).foregroundStyle(Color.muted).textSelection(.enabled)
      if !r.colors.isEmpty {
        HStack(spacing: 3) {
          ForEach(r.colors.indices, id: \.self) { i in
            Button {
              copyText(r.colors[i])
              s.status = "Copied " + r.colors[i]
            } label: {
              Color(hex: r.colors[i]).frame(height: 30)
            }.buttonStyle(.plain).help("Copy " + r.colors[i])
          }
        }.clipShape(RoundedRectangle(cornerRadius: 6))
      }
      if let action = s.cardAction(r) {
        Button {
          s.applyCard(r)
        } label: {
          Label(action, systemImage: "wand.and.stars").frame(maxWidth: .infinity)
        }.buttonStyle(ActionStyle(primary: true))
          .disabled(
            s.current == nil && !["Music", "Caption styles", "Typography"].contains(r.category))
      }
      Button {
        s.useAsDirection(r)
      } label: {
        Label("Use as prompt", systemImage: "arrow.up.right").frame(maxWidth: .infinity)
      }.buttonStyle(ActionStyle(primary: s.cardAction(r) == nil))
      Divider()
      Text("Worked example").kicker()
      Text(r.demo.title).font(.headline).textSelection(.enabled)
      ForEach(Array(r.demo.beats.enumerated()), id: \.offset) { i, beat in
        HStack(alignment: .top, spacing: 11) {
          Text(String(format: "%02d", i + 1)).font(.caption.monospacedDigit().bold())
            .foregroundStyle(Color.minty)
          Text(beat).font(.callout).textSelection(.enabled).frame(
            maxWidth: .infinity, alignment: .leading)
        }
      }
      if !r.demo.fa.isEmpty {
        DisclosureGroup("Persian content example", isExpanded: $alternate) {
          Text(r.demo.fa).font(.body).textSelection(.enabled).multilineTextAlignment(.trailing)
            .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 6)
        }.font(.callout)
      }
      Button("Create example storyboard") { s.makeExample(r) }.buttonStyle(ActionStyle())
      if r.movie != nil { Button("Add silent preview to timeline") { s.appendExample(r) } }
      Divider()
      Text("Direction").kicker()
      Text(r.prompt).textSelection(.enabled)
      if let link = URL(string: r.url), link.scheme == "https", link.user == nil,
        link.password == nil
      {
        Link("View source ↗", destination: link)
      }
      if ["Art styles", "Animation", "Characters", "Environments", "Lighting"].contains(r.category)
      {
        HStack {
          Button("Image prompt") { s.route(.fal, "Generate image", r.prompt) }
          Button("Video prompt") { s.route(.runway, "Generate video", r.prompt) }
        }
      }
    }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
  }
}
struct Connections: View {
  @EnvironmentObject var s: Studio
  @State var confirm = false
  @State private var monitor = false
  var a: Provider { s.providerChoice }
  func config(_ key: WritableKeyPath<Config, String>) -> Binding<String> {
    Binding(
      get: { s.config(a)[keyPath: key] },
      set: { v in
        var next = s.config(a)
        next[keyPath: key] = v
        s.configs[a.id] = next
        if a == .custom { s.refreshKeys() }
      })
  }
  var connected: Bool { s.keys.contains(a.id) }
  var permission: Binding<Bool> {
    Binding(
      get: { s.p.allowed.contains(a.id) },
      set: { v in
        s.p.allowed.removeAll { $0 == a.id }
        if v { s.p.allowed.append(a.id) }
      })
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("AI connections").font(.largeTitle.bold())
      Text(
        "Use your own keys and choose which services can run in \(s.p.name). Every request needs review."
      ).foregroundStyle(Color.muted)
      HStack(alignment: .top, spacing: 18) {
        ScrollView {
          VStack(alignment: .leading, spacing: 7) {
            HStack {
              Text("Providers").font(.headline)
              Spacer()
              Text("\(s.keys.count) ready").font(.caption).foregroundStyle(Color.muted)
            }.padding(.bottom, 6)
            ForEach(Provider.allCases) { item in
              Button {
                s.apiKey = ""
                s.providerChoice = item
              } label: {
                HStack {
                  Badge(a: item)
                  VStack(alignment: .leading) {
                    Text(item.id).font(.headline)
                    Text(item.tasks[0]).font(.caption).foregroundStyle(Color.muted)
                  }
                  Spacer()
                  if s.keys.contains(item.id) {
                    Circle().fill(Color.minty).frame(width: 7, height: 7)
                  } else {
                    Image(systemName: "plus").foregroundStyle(Color.muted)
                  }
                }.padding(9).background(
                  item == a ? Color(hex: "253a34") : .clear, in: RoundedRectangle(cornerRadius: 9))
              }.buttonStyle(.plain)
            }
          }
        }.frame(width: 230).card()
        ScrollViewReader { reader in
          ScrollView {
            VStack(alignment: .leading, spacing: 19) {
              HStack {
                Badge(a: a)
                Text(a.id).font(.title.bold())
                Spacer()
                Text(connected ? (a == .codexCLI ? "CLI found" : "Key saved") : "Setup needed")
                  .foregroundStyle(connected ? Color.minty : .orange)
              }
              Divider()
              if a == .codexCLI {
                Button("Welcome and sign-in…") { s.page = 5 }
                Text("Codex App Server · \(s.session.account) \(s.session.usage)")
                HStack {
                  Button("Refresh models") { s.account(false) }
                  Button("Sign in with ChatGPT") { s.account(true) }
                }
                Picker("Model", selection: config(\.model)) {
                  Text("Account default").tag("")
                  ForEach(s.session.models, id: \.self) { Text($0) }
                }
                Toggle("Delegate to specialist agents", isOn: $s.group)
                Toggle("Allow web research", isOn: $s.research)
                if !s.session.tools.isEmpty {
                  Text("MCP · " + s.session.tools.joined(separator: ", ")).font(.caption)
                    .textSelection(.enabled)
                }
                Text(
                  "App Server uses your installed Codex configuration. Requests for extra approvals are declined."
                ).foregroundStyle(Color.muted)
                Button("Save model") { s.saveKey() }
                MCPPanel().id("mcp-start").task(id: s.mcpExpanded) {
                  if s.mcpExpanded {
                    await Task.yield()
                    if !Task.isCancelled { reader.scrollTo("mcp-start", anchor: .top) }
                  }
                }
                Text(codex ?? "Install the Codex desktop app or CLI to continue.").font(.caption)
                  .textSelection(.enabled)
              } else {
                HStack {
                  Text("API key").bold()
                  Spacer()
                  Label("macOS Keychain", systemImage: "lock").font(.caption).foregroundStyle(
                    Color.muted)
                }
                SecureField(
                  connected ? "Enter a replacement key" : "Paste key here", text: $s.apiKey
                )
                .textFieldStyle(.roundedBorder)
                if a == .custom {
                  TextField("Full HTTPS chat completions URL", text: config(\.endpoint))
                }
                if a != .fal {
                  LabeledContent("Model") { TextField("Model ID", text: config(\.model)) }
                }
                if connected && [.router, .eleven, .open, .google, .claude].contains(a) {
                  Button(a == .eleven ? "Check key and load voices" : "Test saved key") {
                    s.testConnection()
                  }
                }
                if connected && [.router, .open, .claude, .google].contains(a) {
                  ModelBrowser().id(a.id)
                }
                if a == .eleven && !s.voices.isEmpty {
                  Menu("Choose authorized voice") {
                    ForEach(s.voices.keys.sorted(), id: \.self) { id in
                      Button(s.voices[id] ?? id) { config(\.voice).wrappedValue = id }
                    }
                  }
                }
                if a == .eleven || a == .fish {
                  LabeledContent("Voice ID") {
                    TextField("Authorized voice", text: config(\.voice))
                  }
                }
                HStack {
                  Button("Save settings") { s.saveKey() }.buttonStyle(ActionStyle(primary: true))
                  if connected {
                    Spacer()
                    Button("Remove key", role: .destructive) { confirm = true }
                  }
                }
                Text(
                  "Keys stay out of project files and prompts. Argon attaches the key to the provider request after you approve it."
                ).font(.callout).foregroundStyle(Color.muted)
              }
              Divider()
              Toggle("Allow \(a.id) in this project", isOn: permission).toggleStyle(.switch)
                .disabled(
                  !connected)
              Text("Tasks").kicker()
              ForEach(a.tasks, id: \.self) { t in
                Button {
                  if s.task == t && s.provider == a && !s.draft.isEmpty {
                    s.page = 0
                    s.inspector = 0
                  } else {
                    s.route(a, t, t == "Narrate" ? s.p.script : "")
                  }
                } label: {
                  HStack {
                    Text(t)
                    Spacer()
                    Image(systemName: "arrow.right")
                  }
                }.buttonStyle(ActionStyle()).disabled(!permission.wrappedValue || !connected)
              }
              if a == .runway { RunwayLink() }
              if a == .fal {
                Text("Image via FLUX Schnell · Video via Kling 2.5 Turbo Pro").foregroundStyle(
                  Color.muted)
              }
            }.padding(4)
          }
        }.frame(maxWidth: .infinity).card(21)
        ScrollView {
          VStack(alignment: .leading, spacing: 15) {
            HStack {
              Badge(a: .codexCLI, edge: 26)
              Text("Project access").font(.headline)
            }
            if s.p.allowed.isEmpty {
              Text("Select a provider, save a key and enable access here.").foregroundStyle(
                Color.muted)
            }
            ForEach(Provider.allCases.filter { s.p.allowed.contains($0.id) }) { item in
              Button {
                s.providerChoice = item
                s.apiKey = ""
              } label: {
                HStack {
                  Badge(a: item, edge: 22)
                  Text(item.id)
                  Spacer()
                  Image(systemName: "chevron.right")
                }
              }.buttonStyle(.plain)
            }
            Divider()
            Button {
              monitor = true
            } label: {
              Label("Usage & forecast", systemImage: "chart.bar.xaxis")
            }.buttonStyle(ActionStyle()).sheet(isPresented: $monitor) {
              UsageMonitor().environmentObject(s)
            }
            Label("Estimated budget", systemImage: "wallet.pass").font(.headline)
            Text("$" + String(format: "%.2f", s.p.spend)).font(.largeTitle.bold())
            ProgressView(value: max(0, min(1, s.p.spend / max(s.p.budget, 0.01))))
            LabeledContent("Budget $") {
              TextField("", value: $s.p.budget, format: .number).frame(width: 90)
            }
            ForEach(s.p.charges.keys.sorted(), id: \.self) { k in
              LabeledContent(k) {
                TextField(
                  "",
                  value: Binding(
                    get: { s.p.charges[k] ?? 0 }, set: { s.p.charges[k] = max(0, $0) }),
                  format: .number
                ).frame(width: 78)
              }
            }
            Text(
              "Local estimates. Adjust after checking provider invoices. Provider limits still apply."
            ).font(.callout).foregroundStyle(Color.muted)
            if let job = UserDefaults.standard.string(forKey: "lastJob") {
              Text("Last submitted job").kicker()
              Text(job).font(.caption).textSelection(.enabled)
            }
          }
        }.frame(width: 237).card(19)
      }
    }.padding(28).alert("Remove \(a.id) from Keychain?", isPresented: $confirm) {
      Button("Cancel", role: .cancel) {}
      Button("Remove", role: .destructive) { s.saveKey(remove: true) }
    }
  }
}
