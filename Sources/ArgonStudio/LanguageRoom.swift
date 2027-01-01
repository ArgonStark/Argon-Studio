import SwiftUI
import UniformTypeIdentifiers

extension Studio {
  func openLanguages() {
    showing = false
    page = 8
  }
  func translate(_ language: String, using service: Provider) {
    let source = p.visibleCaptions
    let target = language.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !target.isEmpty, !source.isEmpty else {
      error = "Add captions and choose a language."
      return
    }
    guard directorModels.contains(service), keys.contains(service.id),
      p.allowed.contains(service.id)
    else {
      providerChoice = service
      page = 2
      status = "Enable this director in AI connections."
      return
    }
    let amount = service == .codexCLI ? 0 : estimate
    guard amount.isFinite, amount >= 0, amount + p.spend <= p.budget,
      amount > 0 || service == .codexCLI
    else {
      error = "Check the cost estimate and project budget."
      return
    }
    let ask = NSAlert()
    ask.messageText = "Translate \(source.count) captions with \(service.id)?"
    ask.informativeText =
      "Send caption text and the target language to this provider. Keep the original cut and review the new language track locally. "
      + (amount > 0 ? "Estimated charge $" + number(amount) : "Codex account limits apply.")
    ask.addButton(withTitle: "Translate")
    ask.addButton(withTitle: "Cancel")
    guard ask.runModal() == .alertFirstButtonReturn else { return }
    let settings = config(service)
    startJob("Translating to " + target) { runner in
      let prompt = try LanguageTrack.instructions(source, language: target)
      let result: String
      if service == .codexCLI {
        result = try await Task.detached {
          try runner.appServer(.turn, prompt: prompt, model: settings.model).reply
        }.value
      } else {
        let request = Client(
          provider: service, config: settings, key: try Vault.get(self.keyID(service)))
        result = try await self.metered(
          request, "Translate", estimate: amount, characters: prompt.count
        ) { client in
          try await client.chat(prompt)
        }
      }
      try Task.checkCancellation()
      self.history.add(self.p.name + " · " + target, prompt, result)
      let sheet = try LanguageTrack.translated(result, source: source, language: target)
      self.p.languages.append(sheet)
      self.languageSelection = sheet.id
      self.status = "Translation ready to review"
    }
  }

  func voiceCues(_ lines: [Cue], with service: Provider, fit: Bool) {
    let eligible = lines.filter {
      !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.start < p.duration
        && $0.start >= 0 && $0.end > $0.start
    }
    guard !eligible.isEmpty else {
      error = "No speech cues inside picture."
      return
    }
    guard service == .eleven || service == .fish, keys.contains(service.id),
      p.allowed.contains(service.id)
    else {
      providerChoice = service
      page = 2
      status = "Connect your voice provider and allow access."
      return
    }
    let price = estimate
    let total = price * Double(eligible.count)
    guard price > 0, total.isFinite, p.spend + total <= p.budget else {
      error = "Enter an estimate per cue within the remaining budget."
      return
    }
    let settings = config(service)
    let dialog = NSAlert()
    dialog.messageText = "Create \(eligible.count) voice clips with \(service.id)?"
    dialog.informativeText =
      "Send the reviewed text for each cue to the selected voice. Use only voices and words you are authorized to use. This replaces previously generated voice clips for the same cue IDs. Source audio stays unchanged.\n\nModel · \(settings.model)\nVoice · \(settings.voice.isEmpty ? "Provider default" : settings.voice)\nEstimated total · $\(number(total)). Charges may differ. Each submitted line is recorded even if the response fails."
    dialog.addButton(withTitle: "Create narration")
    dialog.addButton(withTitle: "Cancel")
    guard dialog.runModal() == .alertFirstButtonReturn else { return }
    startJob("Preparing narration") { runner in
      let api = Client(provider: service, config: settings, key: try Vault.get(self.keyID(service)))
      try makeDir(self.generated)
      var long = 0
      for (i, line) in eligible.enumerated() {
        try Task.checkCancellation()
        self.log("Narration · \(i+1) / \(eligible.count)")
        let response = try await self.metered(
          api, "Dubbing", estimate: price, characters: line.text.count
        ) { client in
          try await client.create(line.text, task: "Narrate", portrait: false, record: { _ in })
        }
        guard case .file(let data, let ext) = response else {
          throw Failure("Expected an audio clip.")
        }
        let path = self.generated.appendingPathComponent("Speech-" + UUID().uuidString + "." + ext)
        let length = line.end - line.start
        let asset = try await Task.detached {
          try data.write(to: path, options: .atomic)
          let raw = try runner.probe(path)
          guard raw.kind == "audio", raw.audio else {
            throw Failure("Voice service returned unreadable audio.")
          }
          return fit ? try runner.fitVoice(raw, duration: length) : raw
        }.value
        if asset.length > length + 0.08 { long += 1 }
        var q = self.p
        q.media.append(asset)
        q.sounds.removeAll { $0.voiceLine == line.id }
        q.sounds.append(
          Sound(
            asset: asset, role: "Voice", offset: line.start, voiceLine: line.id,
            transcript: line.text))
        self.p = q
      }
      self.status = "Added \(eligible.count) timed clips · \(long) extend past their cue"
      self.inspector = 2
      self.page = 0
      self.hideInspector = false
    }
  }
}
struct LanguageRoom: View {
  @EnvironmentObject var s: Studio
  @State private var target = "English"
  @State private var model = Provider.codexCLI
  @State private var voice = Provider.eleven
  @State private var fit = true
  var selected: Int? { s.p.languages.firstIndex { $0.id == s.languageSelection } }
  var current: LanguageTrack {
    selected.map { s.p.languages[$0] }
      ?? LanguageTrack(title: "Active captions", entries: s.p.visibleCaptions)
  }
  var body: some View {
    HStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 15) {
          Text("Caption tracks").font(.title2.bold())
          Button("Active captions") { s.languageSelection = nil }.buttonStyle(
            ActionStyle(active: selected == nil))
          ForEach(s.p.languages) { track in
            Button(track.title + " · \(track.entries.count)") { s.languageSelection = track.id }
              .buttonStyle(ActionStyle(active: s.languageSelection == track.id))
          }
          Divider()
          Text("New translation").kicker()
          Text("Translate the active captions. Edit the result here before using it in the cut.")
            .font(.callout).foregroundStyle(Color.muted)
          TextField("Language or locale", text: $target)
          Picker("Director", selection: $model) {
            ForEach(s.directorModels) { item in Text(item.id).tag(item) }
          }
          if model != .codexCLI {
            LabeledContent("Estimate $") {
              TextField("", value: $s.estimate, format: .number).frame(width: 85)
            }
          }
          Button("Review translation request") { s.translate(target, using: model) }.buttonStyle(
            ActionStyle(primary: true)
          ).disabled(s.p.visibleCaptions.isEmpty)
          Button("Import timed track…") { load() }
          Button("Transcribe video…") { s.present("Captions") }
        }.padding(23)
      }.frame(width: 273).background(Color.panel)
      ScrollView {
        VStack(alignment: .leading, spacing: 17) {
          HStack {
            Text(current.title).font(.title.bold()).lineLimit(1)
            Spacer()
            Button("Save SRT…") { export() }.disabled(current.entries.isEmpty)
            if selected != nil {
              Button("Use in edit") {
                do {
                  var q = s.p
                  try q.select(current)
                  s.p = q
                  s.status = "Caption track applied · undo available"
                } catch { s.error = error.localizedDescription }
              }.buttonStyle(ActionStyle(primary: true))
            } else {
              Button("Edit timings") { s.present("Captions") }
            }
          }
          if let i = selected {
            TextField("Track name", text: $s.p.languages[i].title)
            Button("Remove saved track") {
              s.languageSelection = nil
              s.p.languages.remove(at: i)
            }
          } else if current.entries.isEmpty {
            Text("Add shot captions in the editor, import an SRT or transcribe a selected source.")
              .foregroundStyle(Color.muted)
          }
          let lines = current.entries
          LazyVStack(alignment: .leading, spacing: 12) {
            ForEach(Array(lines.enumerated()), id: \.element.id) { n, line in
              VStack(alignment: .leading, spacing: 9) {
                HStack {
                  Text("\(n+1)   ·   \(clock(line.start,true))   →   \(clock(line.end,true))").font(
                    .caption.monospaced()
                  ).foregroundStyle(Color.muted)
                  Spacer()
                  Button("Voice this cue") { s.voiceCues([line], with: voice, fit: fit) }
                }
                if let i = selected {
                  if let original = s.p.visibleCaptions.first(where: {
                    abs($0.start - line.start) < 0.03
                  }), original.text != line.text {
                    Text(original.text).foregroundStyle(Color.muted).textSelection(.enabled)
                  }
                  TextField("Caption", text: $s.p.languages[i].entries[n].text, axis: .vertical)
                    .lineLimit(1...7)
                } else {
                  Text(line.text).font(.headline).textSelection(.enabled)
                }
                if Double(line.text.count) > 19 * (line.end - line.start) {
                  Text("Fast read").font(.caption).foregroundStyle(.orange)
                }
              }.card()
            }
          }
        }.padding(23)
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          HStack {
            Badge(a: voice, edge: 29)
            Text("Dubbing").font(.title2.bold())
          }
          Button("Voice in Sound studio") { s.openSound(captions: current.entries) }.buttonStyle(
            ActionStyle(primary: true)
          ).disabled(current.entries.isEmpty)
          Text(
            "Review timing with Mac voices, Piper, OpenRouter, OpenAI, Fish Audio or ElevenLabs."
          ).font(.caption).foregroundStyle(Color.muted)
          Divider()
          Text("Direct dubbing").kicker()
          Picker("Use", selection: $voice) {
            Text("ElevenLabs").tag(Provider.eleven)
            Text("Fish Audio").tag(Provider.fish)
          }
          Text(
            "Select an authorized voice in AI connections. Each reviewed cue creates a separate audio clip."
          ).font(.callout).foregroundStyle(Color.muted)
          Button("Voice settings") {
            s.providerChoice = voice
            s.page = 2
          }
          Toggle("Fit short overruns", isOn: $fit)
          Text(
            "Speeds up speech up to 1.25×. Longer lines stay intact for manual correction. Review source audio in the mixer."
          ).font(.caption).foregroundStyle(Color.muted)
          LabeledContent("Estimate per cue $") {
            TextField("", value: $s.estimate, format: .number).frame(width: 84)
          }
          Text("Total estimate · $\(number(s.estimate*Double(current.entries.count)))").font(
            .callout)
          Button("Review voice clips") { s.voiceCues(current.entries, with: voice, fit: fit) }
            .buttonStyle(ActionStyle(primary: true)).disabled(current.entries.isEmpty)
          Divider()
          Button("Mute source clips") {
            s.p.clips = s.p.clips.map {
              var c = $0
              c.gain = 0
              return c
            }
          }
          Button("Open mixer") {
            s.page = 0
            s.inspector = 2
            s.hideInspector = false
          }
        }.padding(21)
      }.frame(width: 257).background(Color.panel)
    }
  }
  func load() {
    let o = NSOpenPanel()
    guard o.runModal() == .OK, let path = o.url else { return }
    do {
      let sheet = LanguageTrack(
        title: path.deletingPathExtension().lastPathComponent,
        entries: try Cue.parse(String(contentsOf: path, encoding: .utf8)))
      guard sheet.valid else { throw Failure("Invalid caption sheet.") }
      s.p.languages.append(sheet)
      s.languageSelection = sheet.id
    } catch { s.error = error.localizedDescription }
  }
  func export() {
    let o = NSSavePanel()
    o.nameFieldStringValue = current.title.replacingOccurrences(of: "/", with: "-") + ".srt"
    guard o.runModal() == .OK, let path = o.url else { return }
    do { try current.srt.write(to: path, atomically: true, encoding: .utf8) } catch {
      s.error = error.localizedDescription
    }
  }
}
