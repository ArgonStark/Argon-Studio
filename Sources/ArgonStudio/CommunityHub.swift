import AVKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor final class CommunityHub: ObservableObject {
  @Published var snapshot: PromptSnapshot?
  @Published var notice = ""
  @Published var syncing = false
  @Published var search = ""
  @Published var group = "All"
  @Published var kind = "Prompts"
  @Published var chosen = ""
  @Published var repo = PromptOrigin.upstream
  @Published var ref = "main"
  let io: PromptDownload
  let demo: Bool
  private var worker: Task<Void, Never>?
  init(test: Bool) {
    demo = test
    io = PromptDownload()
  }
  var entries: [CommunityStyle] {
    guard let c = snapshot?.catalog else { return [] }
    return kind == "Prompts" ? c.styles : c.library
  }
  var filtered: [CommunityStyle] {
    entries.filter {
      (group == "All" || $0.category == group) && (search.isEmpty || $0.matches(search))
    }
  }
  func load() {
    guard !syncing, snapshot == nil else { return }
    syncing = true
    let worker = io
    let preferBundle = demo || UserDefaults.standard.bool(forKey: "community.preferBundle")
    Task {
      let stored = await Task.detached { () -> PromptSnapshot? in
        if !preferBundle, let copy = try? PromptSnapshot.read(from: worker.cache) { return copy }
        return worker.local()
      }.value
      syncing = false
      guard let stored else {
        notice = "No catalog installed. Connect to GitHub."
        return
      }
      snapshot = stored
      if let s = stored.source {
        repo = s.repository
        ref = s.branch
      }
      if !demo && UserDefaults.standard.bool(forKey: "community.check")
        && Date().timeIntervalSince(stored.date) > 1800
      {
        sync()
      }
    }
  }
  func sync() {
    guard !syncing, !demo else { return }
    let source = repo
    let revision = ref
    syncing = true
    notice = "Reading public catalog…"
    worker = Task {
      defer {
        syncing = false
        worker = nil
      }
      do {
        let current = try await io.sync(source, ref: revision)
        let same = snapshot?.source?.commit == current.source?.commit
        snapshot = current
        UserDefaults.standard.set(false, forKey: "community.preferBundle")
        reset()
        notice =
          same ? "Already up to date." : "GitHub catalog loaded. Review content before using it."
      } catch is CancellationError { notice = "Update cancelled." } catch {
        notice = error.localizedDescription
      }
    }
  }
  func reset() {
    search = ""
    group = "All"
    chosen = ""
  }
  func shipped() {
    guard !syncing else { return }
    snapshot = io.local()
    reset()
    repo = PromptOrigin.upstream
    ref = "main"
    if !demo {
      UserDefaults.standard.set(false, forKey: "community.check")
      UserDefaults.standard.set(true, forKey: "community.preferBundle")
    }
    notice = "Using the bundled edition."
  }
  func stop() { worker?.cancel() }
  func open(_ page: String) {
    let repository = snapshot?.source?.repository ?? PromptOrigin.upstream
    if let u = URL(string: "https://github.com/" + repository + "/" + page) {
      NSWorkspace.shared.open(u)
    }
  }
  var revision: String { snapshot?.source?.commit ?? "main" }
  func cacheExamples() {
    guard let source = snapshot?.source, !filtered.isEmpty, !syncing else { return }
    let list = filtered
    let bytes = Int64(list.reduce(0) { $0 + $1.poster.bytes + $1.movie.bytes })
    let ask = NSAlert()
    ask.messageText = "Save \(list.count) examples for offline use?"
    ask.informativeText =
      "Downloads only missing posters and silent videos from \(source.repository). At most "
      + ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) + "."
    ask.addButton(withTitle: "Save examples")
    ask.addButton(withTitle: "Cancel")
    guard ask.runModal() == .alertFirstButtonReturn else { return }
    syncing = true
    worker = Task {
      defer {
        syncing = false
        worker = nil
      }
      do {
        for (n, item) in list.enumerated() {
          try Task.checkCancellation()
          notice = "Checking example \(n+1) of \(list.count)"
          _ = try await io.asset(item, video: false, source: source)
          _ = try await io.asset(item, video: true, source: source)
        }
        notice = "\(list.count) examples ready offline."
      } catch { notice = error.localizedDescription }
    }
  }
}
struct CommunityRoom: View {
  @EnvironmentObject var s: Studio
  @ObservedObject var hub: CommunityHub
  @State var configure = false
  @State var contribute = false
  var body: some View {
    let cards = hub.filtered
    let selected = cards.first { $0.id == hub.chosen } ?? cards.first
    return VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 14) {
        Button {
          s.page = 1
        } label: {
          Label("Library", systemImage: "chevron.left")
        }.buttonStyle(ActionStyle())
        Text("Community Prompts").font(.title2.bold())
        Text("\(cards.count)").foregroundStyle(Color.muted)
        Spacer()
        if hub.syncing {
          ProgressView().controlSize(.small)
          Button("Stop") { hub.stop() }
        } else {
          Button("Repository…") { configure.toggle() }.popover(isPresented: $configure) {
            RepositorySettings(hub: hub)
          }
          Button {
            hub.sync()
          } label: {
            Label("Sync GitHub", systemImage: "arrow.triangle.2.circlepath")
          }.buttonStyle(ActionStyle())
          Button("Contribute") { contribute = true }.buttonStyle(ActionStyle(primary: true))
        }
      }.padding(.horizontal, 21).padding(.vertical, 14)
      Divider()
      HStack(spacing: 0) {
        VStack(alignment: .leading, spacing: 14) {
          TextField("Search prompts", text: $hub.search).textFieldStyle(.roundedBorder)
          Picker("", selection: $hub.kind) {
            Text("Prompts").tag("Prompts")
            Text("Studies").tag("Studies")
          }.labelsHidden().pickerStyle(.segmented)
            .onChange(of: hub.kind) { _, _ in hub.reset() }
          ScrollView {
            VStack(alignment: .leading, spacing: 6) {
              ForEach(["All"] + Set(hub.entries.map(\.category)).sorted(), id: \.self) { group in
                Button {
                  hub.group = group
                  hub.chosen = ""
                } label: {
                  HStack {
                    Text(group).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer()
                    Text(
                      String(
                        group == "All"
                          ? hub.entries.count : hub.entries.filter { $0.category == group }.count)
                    ).foregroundStyle(Color.muted).font(.caption)
                  }
                }.buttonStyle(ActionStyle(active: group == hub.group))
              }
            }
          }
          Divider()
          if let source = hub.snapshot?.source {
            Text(source.repository).font(.headline).lineLimit(2)
            Button {
              hub.open("tree/" + source.commit + "/Prompts")
            } label: {
              Label(
                String(source.commit.prefix(9)),
                systemImage: "point.3.connected.trianglepath.dotted")
            }.font(.caption.monospaced()).buttonStyle(.plain).foregroundStyle(Color.minty)
            Button("Save filtered examples") { hub.cacheExamples() }.disabled(
              hub.syncing || cards.isEmpty)
          } else {
            Label("Bundled edition", systemImage: "internaldrive").font(.headline)
            Text("Sync to check GitHub for new work. Public catalogs need no API key.").font(
              .caption
            ).foregroundStyle(Color.muted)
          }
        }.padding(17).frame(width: 223).background(Color.panel)
        ScrollView {
          if cards.isEmpty {
            ContentUnavailableView(
              "No matching prompts", systemImage: "text.magnifyingglass",
              description: Text("Clear the filter or choose another category."))
          }
          LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 195, maximum: 350), spacing: 14)],
            alignment: .leading, spacing: 14
          ) {
            ForEach(cards) { card in
              Button {
                hub.chosen = card.id
              } label: {
                VStack(alignment: .leading, spacing: 8) {
                  CommunityPoster(io: hub.io, item: card, source: hub.snapshot?.source).frame(
                    height: 121)
                  Text(card.category).kicker().lineLimit(1)
                  Text(card.title).font(.system(size: 15, weight: .semibold)).lineLimit(2).frame(
                    maxWidth: .infinity, minHeight: 35, alignment: .topLeading)
                  Text(card.summary).lineLimit(3).font(.callout).foregroundStyle(Color.muted).frame(
                    maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
                }.multilineTextAlignment(.leading).card(12).overlay(
                  RoundedRectangle(cornerRadius: 13).stroke(
                    selected?.id == card.id ? Color.minty : Color.clear, lineWidth: 1.5))
              }.buttonStyle(.plain)
            }
          }.padding(18)
        }.frame(maxWidth: .infinity).id(hub.group + hub.kind)
        if let card = selected {
          ScrollView {
            PromptDetail(hub: hub, item: card).id(hub.revision + "/" + card.id)
          }.frame(width: 370).background(Color.panel)
        }
      }
      if !hub.notice.isEmpty {
        HStack {
          Image(systemName: "info.circle")
          Text(hub.notice).textSelection(.enabled).lineLimit(2)
          Spacer()
          Button("Dismiss") { hub.notice = "" }.buttonStyle(.plain)
        }.font(.callout).padding(10).background(Color.tile)
      }
    }.onAppear { hub.load() }.sheet(isPresented: $contribute) {
      ContributePrompt(hub: hub, item: selected).environmentObject(s)
    }
  }
}
struct RepositorySettings: View {
  @ObservedObject var hub: CommunityHub
  @Environment(\.dismiss) var dismiss
  @AppStorage("community.check") var check = false
  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      Text("Public GitHub repository").font(.title2.bold())
      TextField("Owner/Repository", text: $hub.repo)
      TextField("Branch, tag or commit", text: $hub.ref)
      Text(
        "Use the official project or an Argon-compatible fork. Only the catalog and silent examples are read. Files must match the hashes in that revision. A fork’s contents can differ from the official project."
      ).foregroundStyle(Color.muted)
      Toggle("Check on opening Community Prompts", isOn: $check)
      HStack {
        Button("Official") {
          hub.repo = PromptOrigin.upstream
          hub.ref = "main"
        }
        Button("Use bundled") {
          check = false
          hub.shipped()
          dismiss()
        }
        Spacer()
        Button("Sync") {
          hub.sync()
          dismiss()
        }.buttonStyle(ActionStyle(primary: true))
      }
    }.padding(20).frame(width: 371)
  }
}
struct CommunityPoster: View {
  let io: PromptDownload
  let item: CommunityStyle
  let source: PromptOrigin?
  @State var frame: NSImage?
  @State var missing = false
  var body: some View {
    GeometryReader { geometry in
      ZStack {
        Color.black.opacity(0.58)
        if let frame {
          Image(nsImage: frame).resizable().scaledToFill().frame(
            width: geometry.size.width, height: geometry.size.height
          ).clipped().opacity(0.18)
          Image(nsImage: frame).resizable().scaledToFit().frame(
            width: geometry.size.width, height: geometry.size.height)
        } else if missing {
          Label("Preview unavailable", systemImage: "icloud.slash").font(.caption)
        } else {
          ProgressView().controlSize(.small)
        }
      }.clipShape(RoundedRectangle(cornerRadius: 8))
    }.task(id: item.poster.sha256) {
      do {
        frame = nil
        missing = false
        let file = try await io.asset(item, video: false, source: source)
        try Task.checkCancellation()
        frame = NSImage(contentsOf: file)
        missing = frame == nil
      } catch { missing = true }
    }
  }
}

struct PromptDetail: View {
  @EnvironmentObject var s: Studio
  @ObservedObject var hub: CommunityHub
  let item: CommunityStyle
  @State var fields = [String: String]()
  @State var player: AVQueuePlayer?
  @State var looping: AVPlayerLooper?
  @State var loading = false
  @State var issue = ""
  @State var delivery: Task<Void, Never>?
  var prompt: String { item.fill(fields) }
  var source: PromptOrigin? { hub.snapshot?.source }
  func stop() {
    delivery?.cancel()
    delivery = nil
    player?.pause()
    looping?.disableLooping()
    player?.removeAllItems()
    player = nil
    looping = nil
    loading = false
  }
  func play(reload: Bool = false) {
    stop()
    let revision = source
    loading = true
    issue = ""
    delivery = Task {
      do {
        let url = try await hub.io.asset(item, video: true, source: revision, reload: reload)
        try Task.checkCancellation()
        let q = AVQueuePlayer()
        q.isMuted = true
        looping = AVPlayerLooper(player: q, templateItem: AVPlayerItem(url: url))
        player = q
        loading = false
        q.play()
      } catch {
        if !Task.isCancelled {
          loading = false
          issue = error.localizedDescription
        }
      }
    }
  }
  func direct(edit: Bool) {
    if edit {
      let agent = s.selectedDirector ?? .codexCLI
      s.route(agent, "Plan edit", prompt)
      s.hideInspector = false
    } else {
      s.creativePrompt = prompt
      s.reviseMode = false
      s.sourceMode = 0
      s.page = 4
    }
    s.status = "Review the community prompt before sending · " + item.author
  }
  func apply(_ all: Bool) {
    do {
      s.p = try item.apply(to: s.p, selection: s.selection, all: all)
      s.page = 0
      s.inspector = 1
      s.hideInspector = false
      s.status = "Look applied · " + item.title + " · Undo to restore"
    } catch { s.error = error.localizedDescription }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack {
        Text(item.category).kicker().lineLimit(1)
        Spacer()
        Button {
          copyText(prompt)
          s.status = "Copied prompt"
        } label: {
          Label("Copy", systemImage: "doc.on.doc")
        }
      }
      Text(item.title).font(.title2.bold()).textSelection(.enabled)
      Text(item.author).font(.callout).foregroundStyle(Color.muted)
      if let player {
        StudioPlayer(player: player).frame(height: 208).clipShape(
          RoundedRectangle(cornerRadius: 10))
        Button("Close preview") { stop() }.font(.callout)
      } else {
        Button {
          play()
        } label: {
          ZStack {
            CommunityPoster(io: hub.io, item: item, source: source).frame(height: 181)
            if loading {
              ProgressView().controlSize(.small)
            } else {
              Image(systemName: "play.fill").font(.title3).padding(16).background(
                .black.opacity(0.65), in: Circle())
            }
          }
        }.buttonStyle(.plain).disabled(loading).accessibilityLabel("Play example")
      }
      HStack {
        Text(item.example == "custom" ? "Rendered example" : "Technique study").foregroundStyle(
          Color.muted)
        Spacer()
        if source != nil {
          Button("Load from GitHub") { play(reload: true) }.disabled(loading)
        }
      }.font(.caption)
      if let credit = item.mediaCredit {
        Text(credit + " · " + (item.mediaLicense ?? "")).font(.caption).foregroundStyle(Color.muted)
      }
      if !issue.isEmpty { Text(issue).foregroundStyle(.orange).font(.caption) }
      Text("Personalize").kicker()
      ForEach(CommunityStyle.fields.filter { item.template.contains("{{" + $0 + "}}") }, id: \.self)
      { name in
        HStack {
          Text(name.capitalized).font(.callout).frame(width: 61, alignment: .leading)
          TextField(name, text: Binding(get: { fields[name] ?? "" }, set: { fields[name] = $0 }))
            .textFieldStyle(.roundedBorder)
        }
      }
      HStack {
        Button("Use in Create") { direct(edit: false) }.buttonStyle(ActionStyle(primary: true))
        Button("Edit timeline") { direct(edit: true) }.buttonStyle(ActionStyle()).disabled(
          s.p.clips.isEmpty)
      }
      Text(prompt).lineSpacing(3).textSelection(.enabled).frame(
        maxWidth: .infinity, alignment: .leading
      ).padding(12).background(Color.tile, in: RoundedRectangle(cornerRadius: 9))
      if let look = item.look {
        Text("Starting settings").kicker()
        Text([look.ratio, look.grade, look.camera, look.transition].joined(separator: " · ")).font(
          .callout)
        HStack {
          Button("Apply to shot") { apply(false) }
          Button("All shots") { apply(true) }
        }.disabled(s.current == nil)
        Text(
          "Updates project framing, grade, camera and transition. Review the prompt for additional steps."
        ).foregroundStyle(Color.muted).font(.caption)
      } else if let card = s.library.first(where: { $0.id == item.example }),
        let action = s.cardAction(card)
      {
        Button(action) { s.applyCard(card) }.disabled(s.current == nil && card.category != "Music")
      }
      Text("Check the edit").kicker()
      Text(item.check).foregroundStyle(Color.muted).textSelection(.enabled)
      Divider()
      Button("Open source on GitHub") {
        let path =
          item.isLibrary
          ? "Sources/ArgonStudio/Resources/Library.json" : "Prompts/styles/" + item.id + ".json"
        hub.open("blob/" + hub.revision + "/" + path)
      }
      Text(item.tags.joined(separator: "  ·  ")).font(.caption).foregroundStyle(Color.muted)
    }.padding(18)
      .onAppear {
        fields = [
          "subject": item.subject, "audience": s.p.audience.isEmpty ? "new viewers" : s.p.audience,
          "platform": s.p.destination.isEmpty ? "Instagram Reels" : s.p.destination,
          "language": item.tags.contains("persian") ? "Persian" : "English",
          "seconds": String(max(1, Int(s.p.duration > 0 ? s.p.duration.rounded() : 15))),
        ]
      }.onDisappear { stop() }
  }
}

struct ContributePrompt: View {
  @ObservedObject var hub: CommunityHub
  let item: CommunityStyle?
  @EnvironmentObject var s: Studio
  @Environment(\.dismiss) var dismiss
  @State var name = ""
  @State var slug = ""
  @State var user = ""
  @State var topic = ""
  @State var comment = ""
  @State var tags = "editing, social"
  @State var prompt = ""
  @State var example = "product"
  @State var group = "Product"
  @State var check = ""
  @State var notice = ""
  var valid: Bool {
    PromptOrigin.matches(slug, "^[a-z0-9]+(-[a-z0-9]+)*$") && (3...80).contains(slug.count)
      && !slug.hasPrefix("library-")
      && !((hub.snapshot?.catalog.styles ?? []).contains { $0.id == slug })
      && prompt.contains("{{subject}}")
      && [name, user, topic, comment, group, tags, check].allSatisfy {
        !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      }
  }
  func save() {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.json]
    panel.nameFieldStringValue = slug + ".json"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      let object: [String: Any] = [
        "id": slug, "author": user, "subject": topic, "summary": comment, "title": name,
        "tags": tags.split(separator: ",").map {
          $0.trimmingCharacters(in: .whitespacesAndNewlines)
        },
        "category": group, "example": example, "template": prompt, "check": check,
      ]
      let data = try JSONSerialization.data(
        withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
      try data.write(to: url, options: .atomic)
      notice =
        "Draft saved. Place it in Prompts/styles and run the checks before opening a pull request."
    } catch { notice = error.localizedDescription }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack {
        Text("Contribute a prompt").font(.title.bold())
        Spacer()
        Button("Done") { dismiss() }
      }
      Text(
        "Write an original, reusable edit. Use a generic subject. Keep client details, secrets and private filenames out. Saving creates a local JSON file."
      ).foregroundStyle(Color.muted)
      HStack {
        TextField("Title", text: $name)
        TextField("id-in-lowercase", text: $slug)
      }
      HStack {
        TextField("Author or public handle", text: $user)
        TextField("Category", text: $group)
      }
      TextField("What is this useful for?", text: $comment)
      HStack {
        TextField("Tags separated by commas", text: $tags)
        TextField("Example subject", text: $topic)
      }
      Text(
        "Include {{subject}} in the prompt. Optional fields are {{seconds}}, {{audience}}, {{platform}} and {{language}}."
      ).font(.callout).textSelection(.enabled)
      TextEditor(text: $prompt).font(.body).frame(height: 111)
      TextField("One concrete thing to check in the result", text: $check)
      HStack {
        Picker("Silent example", selection: $example) {
          ForEach(hub.snapshot?.catalog.library ?? []) { style in
            Text(style.category + " · " + style.title).tag(style.example)
          }
        }.frame(maxWidth: 380)
        if let item {
          Button("Adapt selection") {
            prompt = item.template
            topic = item.subject
            group = item.category
            tags = item.tags.joined(separator: ", ")
            check = item.check
            comment = item.summary
            if item.example != "custom" { example = item.example }
          }
        }
      }
      if !notice.isEmpty { Text(notice).font(.caption).foregroundStyle(Color.minty) }
      HStack {
        Button("Contribution guide") {
          hub.open("blob/" + hub.revision + "/Prompts/CONTRIBUTING.md")
        }
        Button("Pull requests") { hub.open("pulls") }
        Spacer()
        Button("Save contribution…") { save() }.buttonStyle(ActionStyle(primary: true)).disabled(
          !valid)
      }
    }.padding(23).frame(width: 635)
  }
}
