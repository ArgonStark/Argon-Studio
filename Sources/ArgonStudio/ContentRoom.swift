import SwiftUI

extension Studio {
  func openEpisode(_ kind: ContentKind? = nil) {
    var brief = p.episode ?? ContentBrief()
    if p.episode == nil {
      brief.audience = p.audience
      if p.name != "Beyond Earth" && p.name != "Untitled" { brief.subject = p.name }
    }
    if let kind {
      brief.kind = kind
      brief.narrate = !kind.preserveSound
      brief.ratio = kind.screen ? "16:9" : "9:16"
      brief.effects = kind == .demo || kind == .motion
    }
    episodeForm = brief
    showing = false
    page = 11
  }
  func makeEpisode(_ sendToDirector: Bool) {
    let form = episodeForm
    guard form.valid else {
      error = "Check the length, title and notes."
      return
    }
    if form.kind == .translate {
      p.episode = form
      openLanguages()
      return
    }
    guard form.ready else {
      error = "Add a subject and at least one supporting fact."
      return
    }
    do {
      let draft = sendToDirector ? nil : try form.board(p)
      if p.storyboard != nil && !test && !sendToDirector {
        let ask = NSAlert()
        ask.messageText = "Replace the storyboard draft?"
        ask.informativeText = "Your current timeline and sources are preserved."
        ask.addButton(withTitle: "Replace draft")
        ask.addButton(withTitle: "Cancel")
        guard ask.runModal() == .alertFirstButtonReturn else { return }
      }
      p.episode = form
      p.audience = form.audience
      if p.name == "Untitled" { p.name = String(form.subject.prefix(80)) }
      if p.clips.isEmpty {
        p.ratio = form.ratio
        p.fit = form.kind.screen
      }
      creativePrompt = form.instructions
      sourceMode = 0
      if let draft {
        setBoard(draft)
        status = "Review the new board. No external requests were made."
      } else {
        if selectedDirector == nil { creativeModel = Provider.codexCLI.id }
        reviseMode = false
        page = 4
        status = "Choose your director and review the brief. Nothing has been sent."
      }
    } catch { self.error = error.localizedDescription }
  }
  func freshEpisode() {
    guard let name = titlePrompt("New episode · copy brand and style only", "New episode") else {
      return
    }
    let oldID = activeID
    new(p.nextEpisode(name))
    if oldID != activeID { openEpisode() }
  }
}

struct ContentRoom: View {
  @EnvironmentObject var s: Studio
  @State var sourceDocument: BriefDocument?
  var brief: ContentBrief { s.episodeForm }
  var sources: [Asset] {
    s.p.media.filter { $0.id != s.p.logo && !$0.bundled && $0.kind != "audio" }
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 14) {
        Button {
          s.page = 4
        } label: {
          Label("Create", systemImage: "chevron.left")
        }.buttonStyle(ActionStyle())
        Text("Project content").font(.title2.bold())
        Spacer()
        Button("Brand kits") { s.manage("Brand kits") }
        Button("Next episode…") { s.freshEpisode() }.buttonStyle(ActionStyle())
      }.padding(.horizontal, 21).padding(.vertical, 14)
      Divider()
      HStack(spacing: 0) {
        ScrollView {
          VStack(alignment: .leading, spacing: 8) {
            Text("What are you making?").kicker().padding(.bottom, 5)
            ForEach(ContentKind.allCases) { kind in
              Button {
                s.episodeForm.kind = kind
                s.episodeForm.narrate = !kind.preserveSound
                s.episodeForm.effects = kind == .demo || kind == .motion
                s.episodeForm.ratio = kind.screen ? "16:9" : "9:16"
                s.episodeForm.runtime = kind == .documentary ? 45 : kind == .lesson ? 30 : 20
              } label: {
                HStack {
                  Image(systemName: kind.symbol).frame(width: 22)
                  Text(kind.id).lineLimit(1)
                  Spacer()
                  if kind == brief.kind { Image(systemName: "checkmark") }
                }.frame(height: 22)
              }.buttonStyle(ActionStyle(active: kind == brief.kind))
            }
            Divider().padding(.vertical, 6)
            Text("Current project").kicker()
            Text(s.p.name).font(.headline)
            Text(s.p.brandName ?? "Set a brand kit for reusable colors, voices and audience.").font(
              .callout
            ).foregroundStyle(Color.muted)
          }.padding(18)
        }.frame(width: 238).background(Color.panel)
        ScrollView {
          VStack(alignment: .leading, spacing: 19) {
            VStack(alignment: .leading, spacing: 7) {
              Text(brief.kind.id).font(.system(size: 28, weight: .semibold))
              Text(brief.kind.note).foregroundStyle(Color.muted).fixedSize(
                horizontal: false, vertical: true)
            }
            if brief.kind == .translate {
              Label("Use the active timeline", systemImage: "lock").font(.headline)
              Text(
                "Review translations in a separate track. You can voice the new lines while keeping original footage and captions."
              ).foregroundStyle(Color.muted)
              Text("\(s.p.visibleCaptions.count) cues · \(clock(s.p.duration))")
              Button("Open translation and dubbing") { s.makeEpisode(false) }.buttonStyle(
                ActionStyle(primary: true))
            } else {
              Group {
                label(
                  "Subject", placeholder: "What changed in your project?",
                  field: $s.episodeForm.subject)
                HStack(spacing: 12) {
                  label("Audience", placeholder: "Who is watching?", field: $s.episodeForm.audience)
                  label(
                    "Content language", placeholder: "English, Persian…",
                    field: $s.episodeForm.language
                  )
                  .frame(maxWidth: 205)
                }
                label(
                  "Opening line", placeholder: "What will the viewer see first?",
                  field: $s.episodeForm.opening)
                VStack(alignment: .leading, spacing: 8) {
                  HStack {
                    Text("Verified material").kicker()
                    Spacer()
                    Button {
                      readNotes()
                    } label: {
                      Label("From notes…", systemImage: "doc.text")
                    }
                    .help("Select lines from a README, release notes or a text file")
                  }
                  Text(brief.kind.lineHint).font(.callout).foregroundStyle(Color.muted)
                  TextEditor(text: $s.episodeForm.facts).scrollContentBackground(.hidden).font(
                    .body
                  )
                  .frame(minHeight: 100, maxHeight: 178).padding(9).background(
                    Color.tile, in: RoundedRectangle(cornerRadius: 9)
                  )
                  .accessibilityLabel("Verified source material")
                }
                label(
                  "Closing line", placeholder: "One invitation or takeaway",
                  field: $s.episodeForm.closing)
              }
              HStack(spacing: 13) {
                Picker("Frame", selection: $s.episodeForm.ratio) {
                  ForEach(ratios, id: \.self) { Text($0) }
                }.frame(width: 146)
                TextField("Seconds", value: $s.episodeForm.runtime, format: .number).frame(
                  width: 66)
                Text("seconds").foregroundStyle(Color.muted)
              }
              HStack(spacing: 17) {
                Toggle("Plan voiceover", isOn: $s.episodeForm.narrate)
                Toggle("Plan effects", isOn: $s.episodeForm.effects)
              }.toggleStyle(.checkbox)
              Text(
                "Drafts use your words in order. Choose an AI director to rewrite for the audience and language. Audio generation is a separate step."
              ).font(.callout).foregroundStyle(Color.muted)
            }
          }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(maxWidth: .infinity)
        ScrollView {
          VStack(alignment: .leading, spacing: 14) {
            Text("Shot sequence").font(.title3.bold())
            ForEach(Array(brief.kind.sequence.enumerated()), id: \.offset) { i, step in
              HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(String(format: "%02d", i + 1)).font(.caption.monospaced().weight(.semibold))
                  .foregroundStyle(Color.minty)
                Text(step)
              }
            }
            Divider()
            HStack {
              Text("Source order").font(.title3.bold())
              Spacer()
              Button("Import…") { s.importToBin() }
            }
            CaptureButton()
            Text(
              brief.sources.isEmpty
                ? "Using footage in bin order. Select specific files to include individual graphics or change the order."
                : "Using \(brief.sources.count) chosen files. Numbers show the order of use."
            ).font(.caption).foregroundStyle(Color.muted)
            Toggle(
              "Include filenames in AI briefs",
              isOn: Binding(
                get: { s.episodeForm.includeFilenames == true },
                set: { s.episodeForm.includeFilenames = $0 }
              )
            ).toggleStyle(.checkbox)
            Text("Off shares numbered sources, media types and durations.").font(.caption)
              .foregroundStyle(Color.muted)
            if !brief.sources.isEmpty {
              Button("Use default sources") { s.episodeForm.sources = [] }
            }
            ForEach(sources) { a in
              Button {
                if brief.sources.contains(a.id) {
                  s.episodeForm.sources.removeAll { $0 == a.id }
                } else {
                  s.episodeForm.sources.append(a.id)
                }
              } label: {
                HStack {
                  Art(a).frame(width: 57, height: 37).clipShape(RoundedRectangle(cornerRadius: 6))
                  Text(a.name).lineLimit(2).multilineTextAlignment(.leading)
                  Spacer()
                  if let i = brief.sources.firstIndex(of: a.id) {
                    Text("\(i+1)").foregroundStyle(Color.minty)
                  } else {
                    Image(systemName: "plus.circle").foregroundStyle(Color.muted)
                  }
                }
              }.buttonStyle(.plain)
            }
            if brief.available(s.p).isEmpty {
              Label("Draft images only", systemImage: "rectangle.dashed").foregroundStyle(.orange)
              Text("Attach real footage before publishing. A draft image is a placeholder.").font(
                .callout
              ).foregroundStyle(Color.muted)
            }
            if brief.kind == .documentary {
              Text(
                "Choose Find footage in Create to search public sources after reviewing your keywords."
              ).font(.callout).foregroundStyle(Color.muted)
            }
            if brief.kind == .motion { Button("Motion studio") { s.openMotion() } }
            Divider()
            Button("View prompt") { preview = true }
            Text(
              "Episode details are stored with this project. A new episode keeps brand settings and clears private notes, charges and service permissions."
            ).font(.caption).foregroundStyle(Color.muted)
          }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(width: 296).background(Color.panel)
      }
      Divider()
      HStack {
        Text(
          brief.kind == .translate
            ? "Picture stays unchanged"
            : "\(brief.lines.count) supporting lines · \(brief.available(s.p).count) sources"
        ).foregroundStyle(Color.muted)
        Spacer()
        if brief.kind != .translate {
          Button("Build local storyboard") { s.makeEpisode(false) }.buttonStyle(ActionStyle())
            .disabled(!brief.ready)
          Button("Use in Director") { s.makeEpisode(true) }.buttonStyle(ActionStyle(primary: true))
            .disabled(!brief.ready)
        } else {
          Button("Open language tracks") { s.openLanguages() }.buttonStyle(
            ActionStyle(primary: true))
        }
      }.padding(.horizontal, 21).padding(.vertical, 12)
    }.onChange(of: s.episodeForm) { _, form in if form.valid && s.page == 11 { s.p.episode = form }
    }
    .sheet(item: $sourceDocument) { doc in SourceReview(doc: doc, facts: $s.episodeForm.facts) }
    .sheet(isPresented: $preview) {
      VStack(alignment: .leading, spacing: 17) {
        Text("Director prompt").font(.title2.bold())
        ScrollView {
          Text(brief.instructions).textSelection(.enabled).frame(
            maxWidth: .infinity, alignment: .leading)
        }
        HStack {
          Button("Copy") { copyText(brief.instructions) }
          Spacer()
          Button("Done") { preview = false }
        }
      }.padding(23).frame(width: 528, height: 480)
    }
  }
  @State var preview = false
  func label(_ title: String, placeholder: String, field: Binding<String>) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).kicker()
      TextField(placeholder, text: field, axis: .vertical).lineLimit(1...4).textFieldStyle(
        .roundedBorder)
    }
  }
}
