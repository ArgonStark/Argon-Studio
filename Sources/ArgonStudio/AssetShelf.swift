import SwiftUI
import UniformTypeIdentifiers

extension Studio {
  func importToBin() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image, .movie, .audio, .audiovisualContent]
    panel.allowsMultipleSelection = true
    guard panel.runModal() == .OK else { return }
    let urls = panel.urls
    startJob("Checking source files") { r in
      let assets = try await Task.detached { try urls.map { try r.probe($0) } }.value
      var q = self.p
      for item in assets where !q.media.contains(where: { $0.path == item.path }) {
        q.media.append(item)
      }
      self.status = "Added \(q.media.count-self.p.media.count) sources to the bin"
      self.p = q
    }
  }
  func reconnect(_ asset: Asset) {
    let open = NSOpenPanel()
    open.title = "Locate the original file · " + asset.name
    open.message =
      "All uses of this file will be relinked. Original credits, rights notes and animation settings stay attached. Analyze sound again to rebuild markers."
    open.allowedContentTypes =
      asset.kind == "audio"
      ? [.audio] : asset.kind == "video" ? [.movie, .audiovisualContent] : [.image]
    guard open.runModal() == .OK, let url = open.url else { return }
    startJob("Checking replacement") { r in
      let replacement = try await Task.detached { try r.probe(url) }.value
      self.p = try self.p.relinking(asset, to: replacement)
      self.status = "Relinked · " + url.lastPathComponent
    }
  }
  func shelve(_ a: Asset) {
    guard let label = titlePrompt("Save a reusable reference", a.name) else { return }
    do {
      let item = p.libraryItem(a)
      try store.write(item, id: UUID(), kind: .asset, title: label)
      records = try store.list()
      status = "Saved a reference to " + label + " · keep the source file in place"
    } catch { self.error = error.localizedDescription }
  }
  func loadDocument(_ url: URL, asCopy: Bool = false) {
    do {
      let (project, portable) = try Project.loadFile(url)
      let outside = project.allAssets.filter {
        !$0.bundled
          && $0.url.resolvingSymlinksInPath().deletingLastPathComponent().path
            != url.deletingLastPathComponent().resolvingSymlinksInPath().appendingPathComponent(
              "Media"
            ).path
      }
      if !outside.isEmpty {
        let ask = NSAlert()
        ask.messageText = "Allow access to linked project media?"
        ask.informativeText =
          "This file references \(outside.count) sources outside its Media folder. Open projects from people you trust. Provider access stays off."
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 420, height: 138))
        let list = NSTextView(frame: scroll.bounds)
        list.isEditable = false
        list.isVerticallyResizable = true
        list.string = outside.map { $0.url.path }.joined(separator: "\n")
        scroll.documentView = list
        scroll.hasVerticalScroller = true
        ask.accessoryView = scroll
        ask.addButton(withTitle: "Open linked files")
        ask.addButton(withTitle: "Cancel")
        guard ask.runModal() == .alertFirstButtonReturn else { return }
      }
      new(project, url: asCopy || portable || url.pathExtension.lowercased() != "argon" ? nil : url)
    } catch { self.error = error.localizedDescription }
  }
}
struct AssetShelf: View {
  @EnvironmentObject var s: Studio
  @State var text = ""
  @State var group = "Project"
  @State var sample = "Ready for launch"
  var assets: [Asset] {
    s.p.allAssets.filter { item in
      if !text.isEmpty
        && !(item.name + " " + s.p.notes(item) + " " + (item.credit?.author ?? ""))
          .localizedStandardContains(text)
      {
        return false
      }
      switch group {
      case "Missing": return !fm.fileExists(atPath: item.url.path)
      case "Effects": return s.p.sounds.contains { $0.role == "Effect" && $0.asset.id == item.id }
      case "Graphics":
        return item.animation != nil || item.drawing != nil
          || s.p.layers.contains { $0.asset?.id == item.id }
      case "Unused": return s.p.uses(item) == 0
      case "Images": return item.kind == "image"
      case "Video", "Audio": return item.kind == group.lowercased()
      default: return true
      }
    }
  }
  var saved: [LibraryRecord] {
    s.records.filter {
      $0.kind == .asset && !$0.archived
        && (text.isEmpty || ($0.title + " " + $0.label).localizedStandardContains(text))
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 17) {
      HStack {
        TextField("Search names, tags and credits", text: $text)
        CaptureButton()
        Button("Import to bin…") { s.importToBin() }.buttonStyle(ActionStyle(primary: true))
      }
      Picker("", selection: $group) {
        ForEach(
          [
            "Project", "Images", "Video", "Audio", "Graphics", "Effects", "Fonts", "Missing",
            "Unused", "Saved",
          ], id: \.self
        ) { Text($0) }
      }.pickerStyle(.segmented).labelsHidden()
      if group == "Fonts" {
        TextField("Preview type", text: $sample)
        Text("Choose an installed font for all captions. Project files store the typeface name.")
          .foregroundStyle(Color.muted)
        LazyVStack(alignment: .leading, spacing: 9) {
          ForEach(
            (["System"] + NSFontManager.shared.availableFonts.sorted()).filter {
              text.isEmpty || $0.localizedStandardContains(text)
            }, id: \.self
          ) { font in
            HStack {
              Text(font).lineLimit(1).frame(width: 196, alignment: .leading).foregroundStyle(
                Color.muted)
              Text(sample).font(font == "System" ? .title : .custom(font, size: 21)).lineLimit(1)
              Spacer()
              Button(s.p.font == font ? "Selected" : "Use font") { s.p.font = font }.disabled(
                s.p.font == font)
            }.card(11)
          }
        }
      } else if group == "Saved" {
        Text(
          "Reusable media and sound effects across projects. Audio is added to the mixer. Other files go into the bin."
        ).foregroundStyle(Color.muted)
        if saved.isEmpty { Text("Save a reference from Project to see it here.") }
        ForEach(saved) { item in
          HStack {
            if let asset = item.hero {
              Art(asset).frame(width: 120, height: 68)
            } else {
              Image(systemName: "waveform").font(.title).frame(width: 120, height: 68)
            }
            VStack(alignment: .leading) {
              Text(item.title).bold()
              Text(item.label).foregroundStyle(Color.muted)
            }
            Spacer()
            Button("Use") { s.use(item) }
            Button("Archive") { s.setArchived(item) }
          }.card()
        }
      } else {
        let items = assets
        HStack {
          Text("\(items.count) files").font(.title3.bold())
          Spacer()
          Text("Original files remain on disk. Tags stay in this project.").foregroundStyle(
            Color.muted)
        }
        if items.isEmpty {
          Text(group == "Missing" ? "All linked files are available." : "No matching sources.")
            .foregroundStyle(Color.muted)
        }
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: 245), spacing: 14)], alignment: .leading,
          spacing: 16
        ) { ForEach(items) { a in AssetTile(a: a) } }
      }
    }
  }
}
struct AssetTile: View {
  @EnvironmentObject var s: Studio
  let a: Asset
  var body: some View {
    let n = s.p.uses(a)
    let located = fm.fileExists(atPath: a.url.path)
    VStack(alignment: .leading, spacing: 10) {
      Art(a).frame(height: 127).clipShape(RoundedRectangle(cornerRadius: 9))
      Text(a.name).font(.headline).lineLimit(1).truncationMode(.middle).help(a.url.path)
      if !located {
        Label("Missing source", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
      } else {
        Text(a.kind.capitalized + "  ·  " + clock(a.length) + "  ·  \(n) uses").foregroundStyle(
          Color.muted)
      }
      TextField(
        "Tags, topic or rights notes",
        text: Binding(get: { s.p.notes(a) }, set: { s.p.tag(a, text: $0) }))
      HStack {
        if !located {
          Button("Relink…") { s.reconnect(a) }
        } else if a.kind == "audio" {
          Menu("Add to mix") {
            ForEach(["Music", "Voice", "Effect"], id: \.self) { role in
              Button(role) {
                s.add(a, as: role)
                s.inspector = 2
                s.page = 0
              }
            }
          }.frame(width: 106)
        } else {
          Button("Add shot") {
            s.add(a)
            s.page = 0
          }
        }
        Spacer()
        Menu("More") {
          Button("Save for reuse…") { s.shelve(a) }
          Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([a.url]) }
            .disabled(!located)
          if !a.bundled { Button("Relink source…") { s.reconnect(a) } }
          if a.kind != "audio" && !s.p.clips.isEmpty {
            Button("Add as layer") {
              s.p.layers.append(Layer(asset: a, start: s.start, duration: min(3, a.length)))
              s.page = 0
              s.inspector = 3
              s.hideInspector = false
            }.disabled(!located)
          }
          if let c = a.credit { Button("Copy credits") { copyText(c.line) } }
          Divider()
          Button("Remove from bin") { s.p.removeUnused(a) }.disabled(n > 0)
        }.frame(width: 82)
      }
    }.card(13)
  }
}
