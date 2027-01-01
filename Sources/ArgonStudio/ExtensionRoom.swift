import SwiftUI
import UniformTypeIdentifiers

extension Studio {
  var extensions: ExtensionShelf {
    ExtensionShelf(
      included: resources.appendingPathComponent("Extensions"),
      installed: (test ? checkFolder : support).appendingPathComponent("Extensions"))
  }
  func stageExtension(_ card: StudioExtension, values: [String: String], append: Bool = false)
    throws
  {
    guard !busy else { throw Failure("Finish the active request before opening this draft.") }
    let text = try card.expand(values)
    func combine(_ previous: String) -> String {
      append && !previous.isEmpty ? previous + "\n\n" + text : text
    }
    switch card.target {
    case .director:
      creativePrompt = combine(creativePrompt)
      stagedFrames = nil
      reviseMode = false
      page = 4
    case .edit:
      guard current != nil else {
        throw Failure("Select a timeline shot before preparing this edit.")
      }
      _ = try Plan.local(text, project: p, selection: selection)
      route(.codexCLI, "Plan edit", text)
      hideInspector = false
      reviewOnDevice()
      return
    case .sound:
      let combined = combine(p.soundNotes ?? "")
      guard combined.count <= 32000 else { throw Failure("Shorten your sound notes first.") }
      p.soundNotes = combined
      openSound()
    case .motion:
      guard let recipe = card.motion, recipe.valid else {
        throw Failure("Missing animation settings.")
      }
      openMotion(text: text, recipe: recipe)
    case .reference:
      mcpChoice = nil
      clearMCPResult()
      mcpBrief = text
      providerChoice = .codexCLI
      mcpExpanded = true
      page = 2
    case .delivery:
      guard let workflow = card.workflow, workflow.valid else { throw Failure("Missing workflow.") }
      recipe = workflow
      deliverySection = "Workflows"
      manage("Delivery")
    case .engine: throw Failure("Choose Save job and review the output folder.")
    }
    status = "Review “\(card.name)” · no service called"
  }
}

extension StudioExtension.Target {
  var icon: String {
    switch self {
    case .director: return "text.book.closed"
    case .edit: return "timeline.selection"
    case .motion: return "chart.bar"
    case .reference: return "link"
    case .sound: return "waveform"
    case .delivery: return "square.and.arrow.up.on.square"
    case .engine: return "cube"
    }
  }
  var action: String {
    switch self {
    case .director: return "Open in Create"
    case .edit: return "Review local edit"
    case .motion: return "Customize motion"
    case .reference: return "Choose a tool"
    case .sound: return "Open in Sound"
    case .delivery: return "Review workflow"
    case .engine: return "Save job…"
    }
  }
  var scope: String {
    switch self {
    case .director:
      return
        "Copies text into an editable brief. Existing frame attachments are cleared. Review before sending."
    case .edit:
      return
        "Prepares a local timeline proposal for the selected project. Read the changes before applying."
    case .motion:
      return "Loads editable settings in Motion studio. Check sample values before rendering."
    case .reference:
      return
        "Opens a fresh MCP question. Choose a trusted read-only tool and review arguments separately."
    case .sound:
      return
        "Saves direction with the project. Choose voice, effects and individual cues in Sound studio."
    case .delivery:
      return
        "Loads an editable workflow. Review destinations, steps and audio permissions before exporting."
    case .engine:
      return
        "Saves the shown JSON for a separate renderer. No project files, credentials or footage are included automatically."
    }
  }
}

struct ExtensionRoom: View {
  @EnvironmentObject var s: Studio
  @State private var items = [ExtensionShelf.Item]()
  @State private var query = ""
  @State private var pending: StudioExtension?
  @State private var skipped = 0
  @State private var append = false
  @State private var edge = 1080
  @State private var showSource = false
  var filtered: [ExtensionShelf.Item] {
    items.filter { i in
      query.isEmpty
        || [i.manifest.name, i.manifest.author, i.manifest.target.label, i.manifest.summary].joined(
          separator: " "
        ).localizedCaseInsensitiveContains(query)
    }
  }
  var current: ExtensionShelf.Item? { filtered.first { $0.id == s.extensionID } ?? filtered.first }
  var card: StudioExtension? { pending ?? current?.manifest }
  func values(_ c: StudioExtension) -> [String: String] {
    pending == nil ? (s.extensionValues[c.id] ?? c.samples) : c.samples
  }
  func binding(_ c: StudioExtension, _ field: StudioExtension.Field) -> Binding<String> {
    Binding(
      get: { values(c)[field.id] ?? "" },
      set: { value in
        var edit = values(c)
        edit[field.id] = String(value.prefix(650))
        s.extensionValues[c.id] = edit
      })
  }
  func refresh() {
    do {
      let result = try s.extensions.list()
      items = result.items.sorted { a, b in
        a.bundled != b.bundled
          ? !a.bundled
          : a.manifest.name.localizedStandardCompare(b.manifest.name) == .orderedAscending
      }
      skipped = result.skipped
    } catch { s.error = error.localizedDescription }
  }
  func inspect() {
    let picker = NSOpenPanel()
    picker.allowedContentTypes = [.json]
    picker.prompt = "Inspect"
    guard picker.runModal() == .OK, let file = picker.url else { return }
    do {
      pending = try StudioExtension.load(file)
      showSource = true
    } catch { s.error = error.localizedDescription }
  }
  func install(_ c: StudioExtension) {
    do {
      try s.extensions.install(c)
      pending = nil
      query = ""
      showSource = false
      s.extensionID = c.id
      refresh()
      s.status = "Installed on this Mac · " + c.name
    } catch { s.error = error.localizedDescription }
  }
  func remove(_ item: ExtensionShelf.Item) {
    let alert = NSAlert()
    alert.messageText = "Remove \(item.manifest.name)?"
    alert.informativeText =
      "Remove this installed JSON file and its form values from Studio. Existing edits and original downloads stay intact."
    alert.addButton(withTitle: "Cancel")
    alert.addButton(withTitle: "Remove")
    guard alert.runModal() == .alertSecondButtonReturn else { return }
    do {
      try s.extensions.remove(item)
      s.extensionValues.removeValue(forKey: item.id)
      refresh()
      s.status = "Extension removed"
    } catch { s.error = error.localizedDescription }
  }
  func save(_ c: StudioExtension, job: Bool) {
    do {
      let data = try job ? c.job(values(c), ratio: s.p.ratio, edge: edge, fps: s.p.fps) : c.json()
      let panel = NSSavePanel()
      panel.allowedContentTypes = [.json]
      panel.nameFieldStringValue = c.id + (job ? "-job" : "") + ".json"
      panel.message =
        job
        ? "Save the reviewed render request. Run a trusted renderer separately."
        : "Includes the installed default values, including those saved in a local duplicate. Check the manifest for private details before sharing."
      guard panel.runModal() == .OK, let file = panel.url else { return }
      try data.write(to: file, options: .atomic)
      s.status = "Saved " + file.lastPathComponent
    } catch { s.error = error.localizedDescription }
  }
  func duplicate(_ c: StudioExtension) {
    guard let name = s.titlePrompt("Save these values as defaults on this Mac?", c.name + " copy")
    else { return }
    do {
      let local = try c.copy(name: name, values: values(c))
      install(local)
    } catch { s.error = error.localizedDescription }
  }
  func importClip() {
    let picker = NSOpenPanel()
    picker.allowedContentTypes = [.movie, .image]
    picker.prompt = "Add to timeline"
    guard picker.runModal() == .OK, let file = picker.url else { return }
    s.page = 0
    s.importFiles([file])
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack(spacing: 14) {
        Button {
          s.page = 1
        } label: {
          Label("Library", systemImage: "chevron.left")
        }
        Text("Extensions").font(.title.bold())
        Text("\(items.count) tools").foregroundStyle(Color.muted)
        Spacer()
        Link(
          "Developer guide",
          destination: URL(
            string: "https://github.com/ArgonStark/Argon-Studio/tree/main/Extensions")!)
        Button {
          inspect()
        } label: {
          Label("Inspect JSON…", systemImage: "plus")
        }.buttonStyle(ActionStyle(active: true))
      }
      HStack(alignment: .top, spacing: 16) {
        sidebar.frame(width: 250).card(13)
        if let card {
          settings(card).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .card(20)
          preview(card).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .card(20)
        } else {
          ContentUnavailableView(
            "No matching extensions", systemImage: "puzzlepiece.extension",
            description: Text("Clear the search or inspect a local JSON file."))
        }
      }
    }.padding(24).onAppear { refresh() }.onChange(of: card?.id) { _, _ in append = false }
  }
  var sidebar: some View {
    VStack(alignment: .leading, spacing: 12) {
      TextField("Find an extension", text: $query).textFieldStyle(.roundedBorder)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 5) {
          ForEach(filtered) { item in
            let c = item.manifest
            let selected = c.id == card?.id
            Button {
              pending = nil
              showSource = false
              s.extensionID = c.id
            } label: {
              HStack(spacing: 12) {
                Image(systemName: c.target.icon).frame(width: 20).foregroundStyle(
                  selected ? Color.minty : Color.muted)
                VStack(alignment: .leading, spacing: 4) {
                  Text(verbatim: c.name).font(.headline).lineLimit(2)
                  Text((item.bundled ? "" : "Installed · ") + c.target.label).font(.caption)
                    .foregroundStyle(Color.muted)
                }
                Spacer()
              }.frame(maxWidth: .infinity, alignment: .leading).padding(10).background(
                selected ? Color(hex: "223C35") : .clear, in: RoundedRectangle(cornerRadius: 9)
              ).contentShape(Rectangle())
            }.buttonStyle(.plain)
          }
        }
      }
      Divider()
      Label("Data only · local installation", systemImage: "lock.shield").font(.caption)
        .foregroundStyle(Color.muted)
      if skipped > 0 {
        Text("\(skipped) invalid or duplicate files skipped").font(.caption).foregroundColor(
          .orange)
      }
    }
  }
  func settings(_ c: StudioExtension) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          Text(pending != nil ? "Inspect before installing" : c.target.label).kicker()
          Text(verbatim: c.name).font(.title2.bold())
          Text(verbatim: c.summary).foregroundStyle(Color.muted).fixedSize(
            horizontal: false, vertical: true)
          Divider()
          ForEach(c.fields) { field in
            VStack(alignment: .leading, spacing: 6) {
              HStack {
                Text(verbatim: field.label).font(.headline)
                Spacer()
                if let low = field.min, let high = field.max {
                  Text("\(low.formatted()) – \(high.formatted())").font(.caption.monospacedDigit())
                    .foregroundStyle(Color.muted)
                }
              }
              if let choices = field.choices {
                Picker("", selection: binding(c, field)) {
                  ForEach(choices, id: \.self) { value in Text(verbatim: value).tag(value) }
                }.labelsHidden().frame(maxWidth: .infinity, alignment: .leading)
              } else {
                TextField("", text: binding(c, field), axis: .vertical).textFieldStyle(
                  .roundedBorder
                ).lineLimit(1...4).accessibilityLabel(field.label)
              }
            }
          }.disabled(pending != nil)
          if let workflow = c.workflow {
            ForEach(workflow.steps) { step in Label(step.id, systemImage: "checkmark.circle") }
          }
          if c.target == .engine {
            Picker("Short edge", selection: $edge) {
              ForEach(DeliveryRecipe.Destination.sizes, id: \.self) { Text("\($0) px") }
            }
          }
          Text(verbatim: "\(c.author)  /  \(c.id)").font(.caption).foregroundStyle(Color.muted)
            .textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(3)
      }.id(c.id)
      if pending == nil {
        Divider()
        HStack {
          Button("Reset fields") { s.extensionValues.removeValue(forKey: c.id) }.disabled(
            c.fields.isEmpty)
          Menu("Save template") {
            Button("Duplicate with my values…") { duplicate(c) }
            Button("Export installed JSON…") { save(c, job: false) }
          }.fixedSize()
          Spacer()
          if let item = current, !item.bundled {
            Button {
              remove(item)
            } label: {
              Image(systemName: "trash")
            }.help("Remove the installed extension")
          }
        }
      }
    }
  }
  func preview(_ c: StudioExtension) -> some View {
    let entries = values(c)
    let expanded = Result { try c.expand(entries) }
    return VStack(alignment: .leading, spacing: 15) {
      HStack {
        Text("Review").font(.title2.bold())
        Spacer()
        Toggle("Manifest", isOn: $showSource).toggleStyle(.switch).controlSize(.small)
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 15) {
          if showSource {
            Text(verbatim: String(decoding: (try? c.json()) ?? Data(), as: UTF8.self)).font(
              .system(.caption, design: .monospaced)
            ).textSelection(.enabled)
          } else {
            if c.id == "build-progress", pending == nil {
              let sample = resources.appendingPathComponent("Engines/Progress.mp4")
              HStack(spacing: 12) {
                Art(Asset(path: sample.path, kind: "video", length: 3), time: 2.6)
                  .frame(width: 100, height: 178).clipShape(RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 12) {
                  Text("Rendered example").font(.headline)
                  Text("Sample data · 72% · 3 seconds").font(.caption).foregroundStyle(Color.muted)
                    .fixedSize(horizontal: false, vertical: true)
                  Button("Add sample to cut") {
                    s.page = 0
                    s.importFiles([sample])
                  }
                }
              }
            }
            if let motion = c.motion, let image = motion.image(600, 338, 0.8) {
              Image(decorative: image, scale: 1).resizable().scaledToFit().background(
                Color.ink, in: RoundedRectangle(cornerRadius: 10))
              Text(
                motion.name + " · " + MotionRecipe.palettes[motion.palette] + " · "
                  + motion.seconds.formatted() + "s"
              ).font(.caption).foregroundStyle(Color.muted)
            }
            if let workflow = c.workflow {
              ForEach(workflow.targets.indices, id: \.self) { n in
                Label(workflow.targets[n].title, systemImage: "rectangle.stack").font(.headline)
              }
            }
            if c.target == .edit, let selected = s.current {
              Label("Shot \(s.selection+1)  ·  \(selected.asset.name)", systemImage: "viewfinder")
                .foregroundStyle(Color.minty).lineLimit(1)
            }
            if c.target == .engine,
              let bytes = try? c.job(entries, ratio: s.p.ratio, edge: edge, fps: s.p.fps)
            {
              Text(verbatim: String(decoding: bytes, as: UTF8.self)).font(
                .system(.callout, design: .monospaced)
              ).textSelection(.enabled)
            } else if case .success(let text) = expanded {
              Text(verbatim: text).font(.system(size: 16)).lineSpacing(5).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
      }.background(Color.ink, in: RoundedRectangle(cornerRadius: 12))
      if case .failure(let error) = expanded {
        Text(error.localizedDescription).foregroundColor(.orange)
      }
      Text(c.target.scope).font(.callout).foregroundStyle(Color.muted).fixedSize(
        horizontal: false, vertical: true)
      if pending != nil {
        HStack {
          Button("Cancel") {
            pending = nil
            showSource = false
          }
          Spacer()
          Button("Install on this Mac") { install(c) }.buttonStyle(ActionStyle(primary: true))
        }
      } else {
        if c.target == .director && !s.creativePrompt.isEmpty
          || c.target == .sound && !(s.p.soundNotes ?? "").isEmpty
        {
          Toggle("Append to the current draft", isOn: $append)
          if !append {
            Text("This replaces the current draft.").font(.caption).foregroundColor(.orange)
          }
        }
        HStack {
          Button {
            if c.target == .engine {
              save(c, job: true)
              return
            }
            do { try s.stageExtension(c, values: entries, append: append) } catch {
              s.error = error.localizedDescription
            }
          } label: {
            HStack {
              Text(c.target.action)
              Spacer()
              Image(systemName: "arrow.right")
            }
          }.buttonStyle(ActionStyle(primary: true)).disabled((try? expanded.get()) == nil)
          if c.target == .engine { Button("Import result…") { importClip() } }
        }
      }
    }
  }
}
