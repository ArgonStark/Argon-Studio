import SwiftUI

struct Desk: View {
  @EnvironmentObject var s: Studio
  @State var id = "Story"
  @State var blenderFPS = 24
  @State var code = ""
  @State var warning = ""
  let tabs = ["Brief", "Planning", "Moodboard", "Presets", "Code", "Engines", "Quality", "Storage"]
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack {
        Text("Production desk").font(.title.bold())
        Spacer()
        Button("Done") { s.showing = false }.keyboardShortcut(.cancelAction)
      }
      Picker("Department", selection: $s.activeDepartment) {
        ForEach(tabs, id: \.self) { Text($0) }
      }.pickerStyle(.segmented).labelsHidden()
      Divider()
      ScrollView {
        VStack(alignment: .leading, spacing: 15) {
          switch s.activeDepartment {
          case "Brief": brief
          case "Planning": planning
          case "Moodboard": board
          case "Presets": looks
          case "Code": codeEditor
          case "Engines": engines
          case "Quality": quality
          default: storage
          }
        }.padding(4).frame(maxWidth: .infinity, alignment: .leading)
      }
    }.padding(24).frame(width: 814, height: 600).preferredColorScheme(.dark)
  }
  var brief: some View {
    Group {
      Text("Brand and story").font(.title2.bold())
      TextField("Idea, objective and target runtime", text: $s.p.brief, axis: .vertical).lineLimit(
        3...5)
      TextField("Brand and voice guidelines", text: $s.p.brand)
      TextField("Audience", text: $s.p.audience)
      TextField("Emotional direction", text: $s.p.mood)
      TextField("Brand colors, logo and visual rules", text: $s.p.palette)
      TextField("Recurring characters and continuity notes", text: $s.p.people)
      TextField("Destination, region and language", text: $s.p.destination)
      TextField("Persistent directions for this project", text: $s.p.instructions)
      TextField("Schedule and next milestones", text: $s.p.calendar, axis: .vertical).lineLimit(
        2...4)
      Button("Choose planning workflow") { s.activeDepartment = "Planning" }.buttonStyle(
        ActionStyle(primary: true))
    }
  }
  var planning: some View {
    Group {
      Text("Start from your brief").font(.title2.bold())
      Text(
        "Each workflow prepares a request with your creative brief and saved references. Review it in the editor before sending. Research and trend requests turn on web search."
      ).foregroundStyle(Color.muted)
      LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]) {
        ForEach(briefs.indices, id: \.self) { i in
          Button {
            s.briefAction(i)
          } label: {
            HStack {
              Text(briefs[i].0)
              Spacer()
              Image(systemName: "arrow.up.right")
            }
          }.buttonStyle(ActionStyle()).help(briefs[i].1)
        }
      }
      Divider()
      Text("Storyboard · \(s.p.clips.count) shots").font(.headline)
      TextField(
        "One caption per line. The animatic cycles through project media.", text: $s.notes,
        axis: .vertical
      ).lineLimit(2...5)
      Button("Replace cut with animatic") { s.animatic(s.notes) }.disabled(
        s.notes.isEmpty || !s.p.media.contains(where: { $0.kind != "audio" }))
      ScrollView(.horizontal) {
        HStack(alignment: .top) {
          ForEach(s.p.clips) { c in
            VStack(alignment: .leading) {
              Art(c.asset).frame(width: 148, height: 83)
              Text("\(number(c.seconds)) s · \(c.motion)").font(.caption)
              Text(c.caption).lineLimit(2)
            }.frame(width: 148)
          }
        }
      }
    }
  }
  var board: some View {
    Group {
      Text("Favorite references").font(.title2.bold())
      Text("Heart items in Studio library. Planning workflows include these directions.")
        .foregroundStyle(Color.muted)
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 180))]) {
        ForEach(s.library.filter { s.p.favorites.contains($0.id) }) { r in
          VStack(alignment: .leading, spacing: 8) {
            PreviewArt(card: r)
            Text(r.title).bold()
            HStack { ForEach(r.colors.indices, id: \.self) { i in Color(hex: r.colors[i]) } }.frame(
              height: 23)
            Text(r.detail)
            Button("Remove") { s.p.favorites.removeAll { $0 == r.id } }
          }.card()
        }
      }
      Button("Compare three interpretations") { s.briefAction(2) }
      Text("Source gallery").font(.headline)
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 140))]) {
        ForEach(s.p.media.filter { $0.kind != "audio" }) { a in
          Art(a).frame(height: 96).help(a.name)
        }
      }
    }
  }
  var looks: some View {
    Group {
      Text("Compare the selected shot").font(.title2.bold())
      HStack {
        Text(s.current?.grade ?? "No shot")
        Spacer()
        Picker(
          "Alternative",
          selection: Binding(
            get: { s.alternative },
            set: {
              s.alternative = $0
              s.comparisons = []
            })
        ) { ForEach(grades, id: \.self) { Text($0) } }.frame(width: 265)
        Button("Render A/B") { s.compare() }.disabled(s.current == nil)
        Button("Apply B") { s.edit { $0.grade = s.alternative } }.disabled(s.current == nil)
      }
      if !s.comparisons.isEmpty {
        HStack {
          ForEach(s.comparisons.indices, id: \.self) { i in
            Image(nsImage: s.comparisons[i]).resizable().scaledToFit().frame(maxHeight: 200)
          }
        }
      }
      Text("Reusable looks").font(.title2.bold())
      HStack {
        TextField("Name this combination", text: $s.lookName)
        Button("Save selected look") { s.storeLook() }.disabled(
          s.current == nil || s.lookName.isEmpty)
      }
      ForEach(s.presets) { look in
        HStack {
          Text(look.title).bold()
          Text([look.grade, look.motion, look.cut, look.ratio].joined(separator: " · "))
          Spacer()
          Button("Apply") {
            var q = s.p
            if q.clips.indices.contains(s.selection) {
              q.clips[s.selection].grade = look.grade
              q.clips[s.selection].motion = look.motion
              q.clips[s.selection].transition = look.cut
              q.font = look.font
              q.ratio = look.ratio
              s.p = q
            }
          }
          Button("Delete") {
            s.presets.removeAll { $0.id == look.id }
            s.storePresets()
          }
        }
      }
      Divider()
      Text("Output framing").font(.headline)
      ForEach(
        ["Instagram Reels", "TikTok", "YouTube Shorts", "YouTube", "X", "Instagram feed"],
        id: \.self
      ) { n in
        Button(n) {
          s.p.destination = n
          s.p.ratio = n == "Instagram feed" ? "4:5" : n == "X" || n == "YouTube" ? "16:9" : "9:16"
          s.p.position = 0.77
          s.edge = 1080
        }
      }
    }
  }
  var codeEditor: some View {
    Group {
      Text("Timeline JSON").font(.title2.bold())
      Text(
        "Edit shot order, duration, captions, grade, motion and transition. Sources refer to zero-based indexes in the current timeline."
      ).foregroundStyle(Color.muted)
      TextEditor(text: $code).font(.system(.body, design: .monospaced)).frame(height: 300).onAppear
      {
        let shots = s.p.clips.enumerated().map {
          Plan.Shot(
            source: $0.offset, seconds: $0.element.seconds, caption: $0.element.caption,
            grade: $0.element.grade, motion: $0.element.motion, transition: $0.element.transition,
            detail: $0.element.detail, sourceGain: $0.element.gain)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        code = String(decoding: (try? encoder.encode(shots)) ?? Data(), as: UTF8.self)
      }
      Button("Validate and apply") {
        do {
          let shots = try JSONDecoder().decode([Plan.Shot].self, from: Data(code.utf8))
          s.p = try Plan(summary: "Manual", shots: shots, narration: "", visualPrompt: "").apply(
            s.p)
          s.choose(0)
          s.showing = false
        } catch { warning = error.localizedDescription }
      }
      Text(warning).foregroundStyle(.orange)
    }
  }
  var engines: some View {
    Group {
      Text("Render and import").font(.title2.bold())
      Text("Run trusted local projects only. External engines are separately installed.")
        .foregroundStyle(Color.muted)
      DisclosureGroup("Create editable Remotion and Blender projects") {
        KitEditor().padding(.vertical, 10)
      }
      ToolPathsPanel()
      Divider()
      HStack {
        Button("Blender animation…") {
          s.engine("Blender", composition: "", blenderFPS: blenderFPS)
        }.disabled(
          !fm.isExecutableFile(atPath: blender))
        Picker("Source fps", selection: $blenderFPS) {
          ForEach(rates, id: \.self) { Text(String($0)) }
        }.frame(width: 150)
        Text("Import frame range without scene audio.")
      }
      HStack {
        Button("Remotion composition…") { s.engine("Remotion", composition: id) }
        TextField("Composition ID", text: $id)
      }
      Text(
        "Use a trusted Node project with its own Remotion CLI. Renders are silent. A browser download may be needed if Chrome is missing."
      )
      Button("ComfyUI image…") { s.engine("ComfyUI", composition: "") }
      Text("Submit an API workflow JSON to localhost port 8188 and import the first output image.")
      Button("Analyze cuts in selected source") { s.analyzeVideo() }.disabled(
        s.current?.asset.kind != "video")
    }
  }
  var quality: some View {
    Group {
      Text("Preflight").font(.title2.bold())
      Text(
        "Checks assets, caption speed, margins, audio timing and recorded license notes. Review the rendered video before posting."
      )
      let issues = s.quality()
      if issues.isEmpty { Text("No warnings from local checks.").foregroundStyle(Color.minty) }
      if !s.p.visibleCaptions.isEmpty {
        Button("Fit captions to " + PlatformGuide.forOutput(s.p).name + " and add a dark backing") {
          s.protectCaptions()
        }
      }
      ForEach(Array(issues.enumerated()), id: \.offset) { _, message in
        Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
      }
      Text(
        "Check estimated contrast and repeated light or red changes. These local checks can miss events and cannot certify accessibility."
      ).font(.caption).foregroundStyle(Color.muted)
      Button("Render preview and check for picture and audio issues") { s.inspectRender() }
        .disabled(s.busy || s.p.clips.isEmpty)
      Button("Open platform rules") {
        s.showing = false
        s.page = 1
        s.matches = nil
        s.selectedCategory = "Platform rules"
        s.savedOnly = false
        s.search = ""
        s.libraryID = s.shown.first?.id ?? ""
      }
    }
  }
  var storage: some View {
    Group {
      Text("Projects and media").font(.title2.bold())
      Text(
        "Normal saves reference local files. A portable folder copies all project media, including unused sources. Share only media you have permission to distribute."
      )
      Button("Create portable folder…") { s.archive() }
      Button("Install JSON library pack…") {
        do {
          try s.installPack()
          warning = "Added cards to the library."
        } catch { warning = error.localizedDescription }
      }
      Text(warning).foregroundStyle(Color.muted)
      Button("Reveal recovery and generated assets") { NSWorkspace.shared.open(support) }
      Text("System").font(.headline)
      MachinePanel()
    }
  }
}
