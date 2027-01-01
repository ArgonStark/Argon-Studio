import SwiftUI
import UniformTypeIdentifiers

struct DeliveryRoom: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    VStack(alignment: .leading, spacing: 19) {
      HStack {
        Picker("", selection: $s.deliverySection) {
          ForEach(["Versions", "Workflows", "Results"], id: \.self) { Text($0) }
        }.labelsHidden().pickerStyle(.segmented).frame(width: 335)
        Spacer()
        Button("Preflight") {
          s.activeDepartment = "Quality"
          s.present("Desk")
        }
        Button("Open editor") { s.page = 0 }
      }
      switch s.deliverySection {
      case "Versions": VariantBoard()
      case "Workflows": WorkflowBoard()
      default: ResultsBoard()
      }
    }
  }
}
struct VariantBoard: View {
  @EnvironmentObject var s: Studio
  @State var topic = ""
  @State var goal = "Saves"
  @State var persian = false
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      VStack(alignment: .leading, spacing: 12) {
        Text("Test your opening").font(.title2.bold())
        Text(
          "Change one element per test. The hook and closing line use separate layers. Voice and subtitle timing stay intact."
        ).foregroundStyle(Color.muted)
        HStack {
          TextField("Topic or product", text: $topic)
          Picker("Goal", selection: $goal) {
            ForEach(["Saves", "Discussion", "Visit"], id: \.self) { Text($0) }
          }.frame(width: 164)
          Toggle("Persian copy", isOn: $persian)
        }
        HStack {
          Picker("Director", selection: $s.creativeModel) {
            Text("On device").tag("On device")
            ForEach(s.directorModels, id: \.id) { Text($0.id).tag($0.id) }
          }.frame(width: 205)
          if let service = s.selectedDirector, service != .codexCLI {
            TextField("Estimate", value: $s.estimate, format: .currency(code: "USD")).frame(
              width: 100)
          }
          Spacer()
          Button("Blank version") {
            s.p.variants.append(CutVariant(name: "Version \(s.p.variants.count+1)"))
          }
          Button("Generate ideas") { s.newVersions(topic, persian: persian, goal: goal) }
            .buttonStyle(ActionStyle(primary: true))
        }
      }.card()
      if s.p.variants.isEmpty {
        Text(
          "Each version can use its own first shot, color, motion and cover. Add ideas to begin."
        ).foregroundStyle(Color.muted)
      } else {
        HStack {
          Text("\(s.p.variants.count) versions").font(.headline)
          Spacer()
          Button("Compare covers") { s.variantCovers(s.p.variants) }.disabled(s.p.clips.isEmpty)
          Button("Queue all · \(s.recipe.name)") { s.enqueue(s.recipe, for: s.p.variants) }
            .buttonStyle(ActionStyle(primary: true)).disabled(s.p.clips.isEmpty || !s.recipe.valid)
        }
        Text(
          "Pick the export formats under Workflows. Alternate picture replaces the opening shot and mutes its source audio."
        ).font(.callout).foregroundStyle(Color.muted)
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: 320), spacing: 18)], alignment: .leading,
          spacing: 18
        ) {
          ForEach($s.p.variants) { $item in VariantCard(item: $item) }
        }
      }
    }.onAppear {
      topic = s.p.name
      persian =
        s.p.visibleCaptions.first?.text.range(of: #"[\u0600-\u06FF]"#, options: .regularExpression)
        != nil
    }
  }
}
struct VariantCard: View {
  @EnvironmentObject var s: Studio
  @Binding var item: CutVariant
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        TextField("Version label", text: $item.name).font(.title3.bold()).textFieldStyle(.plain)
        Button {
          let id = item.id
          s.p.variants.removeAll { $0.id == id }
          s.testFrames[id] = nil
        } label: {
          Image(systemName: "minus.circle")
        }.buttonStyle(.plain).help("Remove test version")
      }
      ZStack {
        RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.55))
        if let image = s.testFrames[item.id] {
          Image(nsImage: image).resizable().scaledToFit()
        } else if let a = s.p.media.first(where: { $0.id == item.source }) ?? s.p.clips.first?.asset
        {
          Art(a)
          Text(item.cover).font(.title2.bold()).padding(6).background(
            .black.opacity(0.64), in: RoundedRectangle(cornerRadius: 5))
        } else {
          Text("Add footage to preview.").foregroundStyle(Color.muted)
        }
      }.frame(height: 177).clipShape(RoundedRectangle(cornerRadius: 8))
      VStack(alignment: .leading, spacing: 5) {
        Text("Opening hook").kicker()
        TextField("Opening", text: $item.hook, axis: .vertical).lineLimit(1...4)
        Text("Call to action").kicker()
        TextField("Closing line", text: $item.closing, axis: .vertical).lineLimit(1...3)
        Text("Cover").kicker()
        TextField("Thumbnail text", text: $item.cover)
      }
      DisclosureGroup("Opening shot") {
        Picker("Picture", selection: $item.source) {
          Text("Keep first shot").tag(nil as UUID?)
          ForEach(s.p.media.filter { $0.kind != "audio" }) { Text($0.name).tag(Optional($0.id)) }
        }
        Toggle("Change the look", isOn: $item.changeLook)
        if item.changeLook {
          Picker("Grade", selection: $item.grade) { ForEach(grades, id: \.self) { Text($0) } }
          Picker("Move", selection: $item.camera) { ForEach(motions, id: \.self) { Text($0) } }
        }
      }
      HStack {
        Button("Apply") { s.useVersion(item) }
        Button("Cover") { s.variantCovers([item]) }
        Spacer()
        Button("Queue version") { s.enqueue(s.recipe, for: [item]) }.buttonStyle(ActionStyle())
      }.disabled(s.p.clips.isEmpty)
    }.card().onChange(of: item) { _, _ in s.testFrames[item.id] = nil }
  }
}
struct WorkflowBoard: View {
  @EnvironmentObject var s: Studio
  var recipe: DeliveryRecipe { s.recipe }
  func saveJSON() {
    let o = NSSavePanel()
    o.nameFieldStringValue = "Workflow.json"
    o.allowedContentTypes = [.json]
    guard o.runModal() == .OK, let url = o.url else { return }
    do { try write(recipe, to: url) } catch { s.error = error.localizedDescription }
  }
  func openJSON() {
    let o = NSOpenPanel()
    o.allowedContentTypes = [.json]
    guard o.runModal() == .OK, let u = o.url else { return }
    do {
      guard (try u.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? .max) < 2_000_000 else {
        throw Failure("Choose a JSON workflow under 2 MB.")
      }
      s.recipe = try DeliveryRecipe.read(Data(contentsOf: u))
    } catch { s.error = error.localizedDescription }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Menu("Load workflow") {
          Section("Built in") {
            ForEach(DeliveryRecipe.presets, id: \.name) { preset in
              Button(preset.name) { s.recipe = preset }
            }
          }
          if !s.recipes.isEmpty {
            Section("Saved") {
              ForEach(s.recipes, id: \.name) { preset in Button(preset.name) { s.recipe = preset } }
            }
          }
          Button("Import JSON…") { openJSON() }
        }.frame(width: 152)
        TextField("Workflow name", text: $s.recipe.name)
        Button(s.recipes.contains(where: { $0.name == recipe.name }) ? "Update" : "Save") {
          s.storeWorkflow(true)
        }.disabled(!recipe.valid)
        Button("Export JSON…") { saveJSON() }.disabled(!recipe.valid)
        if s.recipes.contains(where: { $0.name == recipe.name }) {
          Button("Remove") { s.storeWorkflow(false) }
        }
      }
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          Text("Apply in order").font(.title2.bold())
          Spacer()
          Menu("Add step") {
            ForEach(DeliveryRecipe.Step.allCases.filter { !recipe.steps.contains($0) }) { step in
              Button(step.rawValue) { s.recipe.steps.append(step) }
            }
          }.frame(width: 145)
        }
        ForEach(Array(recipe.steps.enumerated()), id: \.element) { i, step in
          HStack(spacing: 12) {
            Text(String(format: "%02d", i + 1)).foregroundStyle(Color.minty).monospacedDigit()
            VStack(alignment: .leading, spacing: 4) {
              Text(step.rawValue).bold()
              Text(step.detail).foregroundStyle(Color.muted)
            }
            Spacer()
            if step == .look {
              Picker("", selection: $s.recipe.grade) { ForEach(grades, id: \.self) { Text($0) } }
                .labelsHidden().frame(width: 145)
            }
            if step == .pace {
              Stepper(
                "\(recipe.interval,specifier:"%.2f") s", value: $s.recipe.interval, in: 0.75...60,
                step: 0.25)
            }
            Button {
              if recipe.steps.indices.contains(i) && i > 0 { s.recipe.steps.swapAt(i, i - 1) }
            } label: {
              Image(systemName: "arrow.up")
            }.disabled(i == 0)
            Button {
              s.recipe.steps.removeAll { $0 == step }
            } label: {
              Image(systemName: "minus")
            }
          }
        }
        if recipe.steps.contains(.burn) && recipe.steps.contains(.plain) {
          Text("Choose Clean picture or Burn captions.").foregroundStyle(.orange)
        }
        HStack {
          Toggle(
            "Add loop copy",
            isOn: Binding(get: { recipe.loop != nil }, set: { s.recipe.loop = $0 ? 0.4 : nil }))
          if let seconds = recipe.loop {
            Slider(
              value: Binding(get: { recipe.loop ?? 0.4 }, set: { s.recipe.loop = $0 }), in: 0.1...3,
              step: 0.1
            ).frame(width: 130)
            Text("\(seconds,specifier:"%.1f") s blend · review speech at the seam").foregroundStyle(
              Color.muted)
          }
        }
      }.card()
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          Text("Destinations").font(.title2.bold())
          Spacer()
          Button("Add output") { s.recipe.targets.append(.init()) }
        }
        ForEach(Array(recipe.targets.indices), id: \.self) { i in
          DeliveryRow(row: i)
        }
        Text(
          "Each output uses a copy of the timeline. Workflows run locally when queued. They never publish or call a provider."
        ).foregroundStyle(Color.muted)
        HStack {
          Text("\(recipe.targets.count) outputs per version").monospacedDigit()
          Spacer()
          if !s.p.variants.isEmpty {
            Button("Queue test versions") { s.enqueue(recipe, for: s.p.variants) }
          }
          Button("Queue current project") { s.enqueue(recipe, for: []) }.buttonStyle(
            ActionStyle(primary: true))
        }.disabled(s.p.clips.isEmpty || !recipe.valid)
      }.card()
    }
  }
}
struct DeliveryRow: View {
  @EnvironmentObject var s: Studio
  var row: Int
  typealias Target = DeliveryRecipe.Destination
  func field<T>(_ key: WritableKeyPath<Target, T>) -> Binding<T> {
    Binding(
      get: {
        (s.recipe.targets.indices.contains(row) ? s.recipe.targets[row] : Target())[keyPath: key]
      },
      set: { v in
        if s.recipe.targets.indices.contains(row) { s.recipe.targets[row][keyPath: key] = v }
      })
  }
  var body: some View {
    HStack(spacing: 18) {
      Picker("", selection: field(\.outlet)) {
        ForEach(DeliveryRecipe.Outlet.allCases) { o in Text(o.rawValue).tag(o) }
      }.labelsHidden()
      Text(field(\.outlet).wrappedValue.ratio ?? s.p.ratio).foregroundStyle(Color.muted)
      Picker("Short edge", selection: field(\.edge)) {
        ForEach(Target.sizes, id: \.self) { Text("\($0) px") }
      }
      Picker("FPS", selection: field(\.fps)) { ForEach(rates, id: \.self) { Text("\($0)") } }.frame(
        width: 109)
      Button {
        if s.recipe.targets.indices.contains(row) { s.recipe.targets.remove(at: row) }
      } label: {
        Image(systemName: "minus")
      }.disabled(s.recipe.targets.count < 2)
    }
  }
}

struct ResultsBoard: View {
  @EnvironmentObject var s: Studio
  @State var entry = Metric()
  @State var sort = "Share rate"
  var summary: PerformanceSummary { PerformanceSummary(s.p.metrics) }
  var sorted: [Metric] {
    s.p.metrics.sorted {
      if sort == "Avg watch" { return $0.seconds > $1.seconds }
      if sort == "Views" { return $0.views > $1.views }
      return $0.percentage > $1.percentage
    }
  }
  func save() {
    let o = NSSavePanel()
    o.nameFieldStringValue = "Results.csv"
    o.allowedContentTypes = [.commaSeparatedText]
    guard o.runModal() == .OK, let url = o.url else { return }
    do { try Metric.csv(s.p.metrics).write(to: url, atomically: true, encoding: .utf8) } catch {
      s.error = error.localizedDescription
    }
  }
  func load() {
    let o = NSOpenPanel()
    o.allowedContentTypes = [.commaSeparatedText, .plainText]
    guard o.runModal() == .OK, let url = o.url else { return }
    do {
      guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? .max) < 10_000_000 else {
        throw Failure("Choose a CSV under 10 MB.")
      }
      let rows = try Metric.readCSV(String(contentsOf: url, encoding: .utf8))
      let ask = NSAlert()
      ask.messageText = "Append \(rows.count) result rows?"
      ask.informativeText =
        rows.prefix(5).map { "\($0.label)  ·  \($0.views) views" }.joined(separator: "\n")
        + "\nRepeated imports add another copy."
      ask.addButton(withTitle: "Append")
      ask.addButton(withTitle: "Cancel")
      guard ask.runModal() == .alertFirstButtonReturn else { return }
      s.p.metrics += rows
    } catch { s.error = error.localizedDescription }
  }
  func stat(_ label: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(label).kicker()
      Text(value).font(.system(size: 27, weight: .semibold)).monospacedDigit().lineLimit(1)
        .minimumScaleFactor(0.65)
    }.frame(maxWidth: .infinity, alignment: .leading).card()
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack {
        stat("Total views", summary.views.formatted(.number.precision(.fractionLength(0))))
        stat("Shares", summary.shares.formatted(.number.precision(.fractionLength(0))))
        stat("Shares per view", String(format: "%.2f%%", summary.rate))
        stat("Avg watch", String(format: "%.1f s", summary.average))
      }
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          Text("Published results").font(.title2.bold())
          Spacer()
          Button("Export CSV…") { save() }
          Button("Import CSV…") { load() }.buttonStyle(ActionStyle(primary: true))
        }
        Text(
          "CSV columns · label, views, shares, seconds. Average watch time is weighted by views. Use comparable dates, formats and audiences."
        ).foregroundStyle(Color.muted)
        HStack(alignment: .bottom) {
          VStack(alignment: .leading) {
            Text("Version").kicker()
            TextField("Label", text: $entry.label)
          }
          VStack(alignment: .leading) {
            Text("Views").kicker()
            TextField("Views", value: $entry.views, format: .number)
          }.frame(width: 115)
          VStack(alignment: .leading) {
            Text("Shares").kicker()
            TextField("Shares", value: $entry.shares, format: .number)
          }.frame(width: 98)
          VStack(alignment: .leading) {
            Text("Avg sec").kicker()
            TextField("Seconds", value: $entry.seconds, format: .number)
          }.frame(width: 98)
          Button("Add") {
            s.p.metrics.append(entry)
            entry = Metric()
          }.disabled(!entry.valid)
        }
      }.card()
      if let first = sorted.first {
        HStack {
          Text("Compare \(s.p.metrics.count) results").font(.headline)
          Spacer()
          Picker("Sort by", selection: $sort) {
            ForEach(["Share rate", "Avg watch", "Views"], id: \.self) { Text($0) }
          }.frame(width: 185)
          Button("Ask Codex to compare") { s.briefAction(15) }
        }
        ForEach(sorted) { item in
          HStack(spacing: 13) {
            VStack(alignment: .leading, spacing: 6) {
              Text(item.label).font(.headline)
              ProgressView(
                value: max(
                  0,
                  min(1, item.percentage / max(0.000001, s.p.metrics.map(\.percentage).max() ?? 1)))
              ).tint(.minty)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text("\(item.views) views").monospacedDigit()
            Text("\(item.shares) shares").monospacedDigit()
            Text(String(format: "%.2f%%", item.percentage)).foregroundStyle(Color.minty)
              .monospacedDigit().frame(width: 68)
            Text(String(format: "%.1f s", item.seconds)).monospacedDigit()
            Button {
              s.p.metrics.removeAll { $0.id == item.id }
            } label: {
              Image(systemName: "minus.circle")
            }.buttonStyle(.plain).help("Remove result")
          }.card(13)
        }
        Text(
          "Bars show shares per view. \(first.label) ranks first by \(sort.lowercased()) in your log. This comparison cannot isolate the effect of the edit."
        ).foregroundStyle(Color.muted)
      }
    }
  }
}
