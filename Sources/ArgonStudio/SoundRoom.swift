import AVKit
import SwiftUI

struct SoundRoom: View {
  @EnvironmentObject var s: Studio
  @State private var recording = false
  var selected: [SoundCue] { s.cueList.filter(\.enabled) }
  var pending: [SoundCue] { selected.filter { s.placedSound($0) == nil || $0.kind == .music } }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 14) {
        Button {
          s.page = 0
        } label: {
          Label("Editor", systemImage: "chevron.left")
        }.buttonStyle(ActionStyle())
        Text("Sound studio").font(.title2.bold())
        Text("\(s.p.sounds.count) on timeline").foregroundStyle(Color.muted)
        Spacer()
        Button("Record voice…") { recording = true }.disabled(s.p.clips.isEmpty)
        Button("Songs") { s.page = 3 }
        Button("Translation") { s.openLanguages() }
        Button("Mixer") {
          s.page = 0
          s.inspector = 2
          s.hideInspector = false
        }.buttonStyle(ActionStyle())
        Button {
          s.page = 0
          s.preview()
        } label: {
          Label("Preview mix", systemImage: "play.fill")
        }.buttonStyle(ActionStyle(primary: true)).disabled(s.p.clips.isEmpty)
      }.padding(.horizontal, 21).padding(.vertical, 13)
      Divider()
      HStack(spacing: 0) {
        ScrollView {
          VStack(alignment: .leading, spacing: 15) {
            Label("Sound direction", systemImage: "waveform").font(.title3.bold())
            ZStack(alignment: .topLeading) {
              if (s.p.soundNotes ?? "").isEmpty {
                Text(
                  "Read each caption softly. Use a light tap when the control changes. Keep the original dialogue."
                ).foregroundStyle(Color.muted).padding(.horizontal, 5).padding(.top, 1)
              }
              TextEditor(
                text: Binding(
                  get: { s.p.soundNotes ?? "" }, set: { s.p.soundNotes = String($0.prefix(32000)) })
              ).scrollContentBackground(.hidden).font(.system(size: 14)).frame(height: 116)
                .accessibilityLabel("Sound prompt")
            }.padding(10).background(Color.tile, in: RoundedRectangle(cornerRadius: 9))
            Picker("Planner", selection: $s.soundModel) {
              Text("On device").tag("On device")
              ForEach(s.directorModels) { a in Text(a.id).tag(a.id) }
            }
            if s.soundModel == "On device" {
              Text(
                "Uses caption timing and effect keywords. Choose an AI planner for original spoken lines and scene-specific decisions."
              ).font(.caption).foregroundStyle(Color.muted)
            } else if s.soundModel != Provider.codexCLI.id {
              LabeledContent("Plan estimate $") {
                TextField("", value: $s.estimate, format: .number).frame(width: 82)
              }
            }
            Toggle("Voiceover", isOn: $s.planVoice)
            Toggle("Sound effects", isOn: $s.planEffects)
            Toggle("Use imported music", isOn: $s.planMusic).disabled(s.musicBeds.isEmpty)
            if s.musicBeds.isEmpty {
              Button("Import audio…") { s.importFiles() }.buttonStyle(.plain).foregroundStyle(
                Color.minty)
              Text("Songs are linked to files you supply.").font(.caption).foregroundStyle(
                Color.muted)
            }
            Button {
              s.planAudio()
            } label: {
              HStack {
                Text("Plan sound")
                Spacer()
                Image(systemName: "arrow.up.right")
              }
            }.buttonStyle(ActionStyle(primary: true)).disabled(s.p.clips.isEmpty)
            Button("Use caption timings") { s.openSound(captions: s.p.visibleCaptions) }.disabled(
              s.p.visibleCaptions.isEmpty)
            if s.cueList.contains(where: { $0.kind == .speech }) {
              Menu("Assign local voices") {
                Button("Latin → Mac · Persian script → Piper") {
                  s.assignLocalNarrators(reset: false)
                }
                Button("Reset all to current provider") { s.assignLocalNarrators(reset: true) }
              }.help(
                "Assign unassigned lines by script. Mixed or unrecognized lines are deselected for review. Check your installed voices."
              )
            }
            Divider()
            Text("Add to shot").kicker()
            Picker("Shot", selection: $s.selection) {
              ForEach(Array(s.p.clips.enumerated()), id: \.element.id) { n, c in
                Text("\(n+1) · \(c.caption.isEmpty ? c.asset.name:c.caption)").tag(n)
              }
            }.labelsHidden().frame(maxWidth: .infinity)
            HStack {
              Button("+ Voice") { s.addCue(.speech) }
              Button("+ Effect") { s.addCue(.effect) }
              if !s.musicBeds.isEmpty { Button("+ Music") { s.addCue(.music) } }
            }.disabled(s.p.clips.isEmpty)
            if !s.cueList.isEmpty {
              Button("Join adjacent ambience") {
                s.replaceCues(SoundCue.continuous(s.cueList, in: s.p))
              }.disabled(s.voiceOptions.externalEffects)
            }
            Divider()
            Toggle("Duck music under voice", isOn: $s.p.duck)
            if s.p.clips.contains(where: { $0.asset.audio }) {
              Text("Source audio stays enabled. Use the inspector to mute individual shots.").font(
                .caption
              ).foregroundStyle(Color.muted)
            }
          }.padding(19).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(width: 277).background(Color.panel)
        ScrollView {
          VStack(alignment: .leading, spacing: 14) {
            HStack {
              Text("Sound cues").font(.title3.bold())
              Text("\(selected.count) selected").foregroundStyle(Color.muted)
              Spacer()
              Menu("Edit") {
                Button("Select all") {
                  s.cueList = s.cueList.map {
                    var c = $0
                    c.enabled = true
                    return c
                  }
                }
                Button("Select none") {
                  s.cueList = s.cueList.map {
                    var c = $0
                    c.enabled = false
                    return c
                  }
                }
                Button("Update existing mix") { s.applyMixChanges() }
                Button("Realign to shots") {
                  var q = s.p
                  q.realignSound()
                  s.p = q
                }
                Button("Clear draft") { s.cueList = [] }
                if !s.p.sounds.filter({ $0.generatedCue != nil }).isEmpty {
                  Button("Remove generated tracks") {
                    var q = s.p
                    q.sounds.removeAll { $0.generatedCue != nil }
                    s.p = q
                  }
                }
              }.fixedSize()
            }
            if s.p.clips.isEmpty {
              ContentUnavailableView(
                "Start with a timeline", systemImage: "rectangle.split.3x1",
                description: Text("Create or import a video before placing sound."))
              Button("Create a video") { s.page = 4 }.buttonStyle(ActionStyle(primary: true))
            } else if s.cueList.isEmpty {
              Text(
                "Write direction on the left, voice a caption or add an effect to a shot. Planning and generation are separate."
              ).foregroundStyle(Color.muted)
              LazyVStack(spacing: 10) {
                ForEach(Array(s.p.clips.enumerated()), id: \.element.id) { n, c in
                  HStack(spacing: 11) {
                    Art(c.asset).frame(width: 83, height: 58).clipShape(
                      RoundedRectangle(cornerRadius: 7))
                    VStack(alignment: .leading, spacing: 6) {
                      Text("Shot \(n+1) · \(number(c.seconds)) s").font(.caption.monospaced())
                        .foregroundStyle(Color.minty)
                      Text(c.caption.isEmpty ? c.asset.name : c.caption).lineLimit(2)
                    }
                    Spacer()
                    Menu("Add") {
                      Button("Voice") { s.addCue(.speech, shot: n) }
                      Button("Effect") { s.addCue(.effect, shot: n) }
                      if !s.musicBeds.isEmpty { Button("Music") { s.addCue(.music, shot: n) } }
                    }.fixedSize()
                  }.card(11)
                }
              }
            } else {
              if !s.p.soundWarnings.isEmpty {
                Text(s.p.soundWarnings.joined(separator: "\n")).font(.callout).foregroundStyle(
                  .orange)
              }
              Text(
                "Adjust spoken words without changing the captions. Select the cues you want to generate or replace."
              ).font(.callout).foregroundStyle(Color.muted)
              LazyVStack(spacing: 12) {
                ForEach(s.cueList) { item in SoundLine(item: item) }
              }
            }
          }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(maxWidth: .infinity)
        ScrollView { SoundSettings().padding(18).frame(maxWidth: .infinity, alignment: .leading) }
          .frame(width: 283).background(Color.panel)
      }
      Divider()
      HStack(spacing: 14) {
        let fee = selected.reduce(0) { $0 + s.voiceOptions.cost($1) }
        Text(fee > 0 ? "Estimate · $" + number(fee) : "Plan first · review before generating")
          .foregroundStyle(Color.muted)
        Spacer()
        Button("Apply mix changes") { s.applyMixChanges() }.disabled(selected.isEmpty)
        if pending.count < selected.count && !pending.isEmpty {
          Button("Generate missing · \(pending.count)") { s.renderSounds(pending) }
        }
        Button("Review & place · \(selected.count)") { s.renderSounds(selected) }.buttonStyle(
          ActionStyle(primary: true)
        ).disabled(selected.isEmpty)
      }.padding(.horizontal, 20).padding(.vertical, 11)
    }
    .onAppear {
      if !s.test && s.systemVoices.isEmpty {
        Task {
          let list = await Task.detached { SystemVoice.installed() }.value
          s.systemVoices = list
        }
      }
    }.onDisappear {
      s.monitorAudio?.pause()
      s.monitorAudio = nil
    }
    .sheet(isPresented: $recording) { RecordVoice().environmentObject(s) }
  }
}

struct SoundLine: View {
  @EnvironmentObject var s: Studio
  let item: SoundCue
  func field<T>(_ path: WritableKeyPath<SoundCue, T>) -> Binding<T> {
    Binding(
      get: { item[keyPath: path] },
      set: { next in
        guard let idx = s.p.soundDraft?.firstIndex(where: { $0.id == item.id }) else { return }
        s.p.soundDraft?[idx][keyPath: path] = next
      })
  }
  var body: some View {
    let placed = s.placedSound(item)
    VStack(alignment: .leading, spacing: 11) {
      HStack(spacing: 9) {
        Toggle("", isOn: field(\.enabled)).labelsHidden().accessibilityLabel(
          "Include " + item.kind.id)
        Text(item.kind.id).font(.headline).foregroundStyle(Color.minty)
        Picker("Shot", selection: field(\.shot)) {
          if !s.p.clips.contains(where: { $0.id == item.shot }) { Text("Missing").tag(item.shot) }
          ForEach(Array(s.p.clips.enumerated()), id: \.element.id) { n, c in
            Text("Shot \(n+1)").tag(c.id)
          }
        }.labelsHidden().frame(width: 97)
        if let t = item.start(s.p) { Text(clock(t, true)).font(.caption.monospaced()) }
        Spacer()
        Button {
          s.cueList.removeAll { $0.id == item.id }
        } label: {
          Image(systemName: "xmark")
        }.buttonStyle(.plain).help("Remove cue from this draft")
      }
      if item.kind == .speech {
        HStack {
          Picker("Voice", selection: field(\.speaker)) {
            Text("Default · " + s.voiceOptions.service.rawValue).tag(LocalNarrator?.none)
            ForEach(LocalNarrator.allCases) { Text($0.title).tag(Optional($0)) }
          }.frame(maxWidth: 270)
          if item.speaker == .piper && !s.voiceOptions.piperReady {
            Text("Set up Piper").font(.caption).foregroundStyle(.orange)
          }
          Spacer()
        }
      }
      if item.kind == .effect {
        HStack {
          Picker("Effect", selection: field(\.effect)) {
            ForEach(Foley.names, id: \.self) { Text($0) }
          }.labelsHidden()
          Button("Hear local effect") { s.listenToEffect(item.effect) }
        }
      }
      if item.kind == .music {
        Picker("Recording", selection: field(\.music)) {
          ForEach(s.musicBeds) { t in Text(t.recording?.label ?? t.asset.name).tag(Optional(t.id)) }
        }
      } else if item.kind == .speech || s.voiceOptions.externalEffects {
        TextField(
          item.kind == .speech ? "Spoken text" : "Describe the effect",
          text: Binding(
            get: { item.text }, set: { field(\.text).wrappedValue = String($0.prefix(4000)) }),
          axis: .vertical
        ).lineLimit(1...6).textFieldStyle(.roundedBorder)
      }
      HStack(spacing: 9) {
        Text("Delay").foregroundStyle(Color.muted)
        TextField(
          "s",
          value: Binding(
            get: { item.delay }, set: { field(\.delay).wrappedValue = max(0, min(86399, $0)) }),
          format: .number
        ).frame(width: 62)
        Text("Slot").foregroundStyle(Color.muted)
        TextField(
          "s",
          value: Binding(
            get: { item.duration },
            set: {
              field(\.duration).wrappedValue = max(
                item.kind == .effect ? 0.12 : 0.01, min(item.kind == .effect ? 30 : 86400, $0))
            }), format: .number
        ).frame(width: 62)
        Text("sec").foregroundStyle(Color.muted)
        Spacer()
        Text("\(Int(item.gain*100))%").font(.caption.monospaced())
        Slider(value: field(\.gain), in: 0...1.5).frame(maxWidth: 100)
      }
      if !item.canUse(in: s.p) {
        Text("Check the target shot, delay and content.").font(.caption).foregroundStyle(.orange)
      }
      HStack {
        if let t = placed {
          Button {
            s.listenToFile(t.asset.url)
          } label: {
            Image(systemName: "play.fill")
          }.help("Play isolated track")
          Wave(sound: t).frame(height: 28)
          Text("\(number(t.length))s").font(.caption.monospaced())
          Button {
            let id = t.id
            s.p.sounds.removeAll { $0.id == id }
          } label: {
            Image(systemName: "minus.circle")
          }.help("Remove this track from the timeline")
        } else {
          Text(s.voiceOptions.target(item)?.id ?? "On device").font(.caption).foregroundStyle(
            Color.muted)
        }
        Spacer()
        Button(item.kind == .music ? "Apply" : placed == nil ? "Generate" : "Regenerate") {
          s.renderSounds([item])
        }.disabled(!item.canUse(in: s.p))
      }
    }.card(13)
  }
}

struct SoundSettings: View {
  @EnvironmentObject var s: Studio
  var v: VoiceOptions { s.voiceOptions }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        if let a = v.service.provider {
          Badge(a: a, edge: 28)
        } else {
          Image(systemName: "mic.fill").foregroundStyle(Color.minty)
        }
        Text("Narrator").font(.title3.bold())
      }
      Picker("Voice service", selection: $s.voiceOptions.service) {
        ForEach(VoiceService.allCases) { a in Text(a.id).tag(a) }
      }.labelsHidden()
      switch v.service {
      case .native:
        Picker("Voice", selection: $s.voiceOptions.macVoice) {
          if !s.systemVoices.contains(where: { $0.name == v.macVoice }) {
            Text(v.macVoice).tag(v.macVoice)
          }
          ForEach(s.systemVoices) { voice in Text(voice.label).tag(voice.name) }
        }
        Stepper("\(v.rate) words per minute", value: $s.voiceOptions.rate, in: 80...320, step: 5)
        Text(
          "Use installed voices for private drafts. Check distribution terms before sharing. For Persian, choose a Persian voice model in Piper or a multilingual provider."
        ).font(.caption).foregroundStyle(Color.muted)
      case .piper:
        Text("Local speech · ONNX").kicker()
        Button("Choose Piper…") { choose(false) }
        Text(v.piper.isEmpty ? "Select a trusted executable" : v.piper).lineLimit(2).truncationMode(
          .middle
        ).font(.caption).foregroundStyle(Color.muted)
        Button("Choose voice model…") { choose(true) }
        Text(
          v.modelPath.isEmpty
            ? "Choose an .onnx and keep its .onnx.json alongside it." : v.voiceLabel
        ).font(.callout)
        if v.piperReady {
          Label("Local voice ready", systemImage: "checkmark.circle.fill").foregroundStyle(
            Color.minty)
        } else {
          Text("Piper and the model are separate downloads. Use trusted files only.").font(.caption)
            .foregroundStyle(.orange)
        }
        Link(
          "Local setup guide",
          destination: URL(
            string: "https://github.com/ArgonStark/Argon-Studio/blob/main/Documentation/Audio.md")!)
      case .router:
        Button("Load public speech models") { s.fetchVoices() }
        if !s.voiceDirectory.isEmpty {
          Menu("Choose model · \(s.voiceDirectory.count)") {
            ForEach(s.voiceDirectory) { row in
              Button(row.id) {
                s.voiceOptions.routerModel = row.id
                s.voiceOptions.routerVoice = row.voices.first ?? ""
                s.voiceOptions.encoding = row.formats.first ?? "mp3"
              }
            }
          }
        }
        TextField("Speech model ID", text: $s.voiceOptions.routerModel)
        if let model = s.voiceDirectory.first(where: { $0.id == v.routerModel }) {
          if !model.voices.isEmpty {
            Menu("Voices · \(model.voices.count)") {
              ForEach(model.voices, id: \.self) { name in
                Button(name) { s.voiceOptions.routerVoice = name }
              }
            }
          }
          if let n = model.limit {
            Text("Up to \(n) characters per line").font(.caption).foregroundStyle(Color.muted)
          }
        }
        TextField("Voice ID", text: $s.voiceOptions.routerVoice)
        Picker("Output", selection: $s.voiceOptions.encoding) {
          Text("MP3").tag("mp3")
          Text("PCM 24 kHz").tag("pcm")
        }
      case .open:
        TextField("Realtime model", text: $s.voiceOptions.realtimeModel)
        TextField("Voice", text: $s.voiceOptions.realtimeVoice)
        Text("Uses the OpenAI API key. Review the delivered words against the script.").font(
          .caption
        ).foregroundStyle(Color.muted)
      case .eleven, .fish:
        if let a = v.service.provider {
          let settings = s.config(a)
          Text(settings.model + " · " + (settings.voice.isEmpty ? "Default voice" : settings.voice))
            .font(.callout).textSelection(.enabled)
        }
      }
      if let a = v.service.provider {
        Button("AI connections · " + a.id) {
          s.providerChoice = a
          s.page = 2
        }
        if !s.keys.contains(a.id) || !s.p.allowed.contains(a.id) {
          Text("Enable this provider for the project first.").font(.caption).foregroundStyle(
            .orange)
        }
        LabeledContent("Per voice cue $") {
          TextField("Estimate", value: $s.voiceOptions.price, format: .number).frame(width: 77)
        }
      }
      Toggle("Fit short overruns", isOn: $s.voiceOptions.fit)
      Text("Speed up to 1.25× when needed. Longer lines are kept for editing.").font(.caption)
        .foregroundStyle(Color.muted)
      Divider()
      Label("Sound effects", systemImage: "waveform").font(.headline)
      Picker("Effects", selection: $s.voiceOptions.externalEffects) {
        Text("On device · Rust").tag(false)
        Text("ElevenLabs").tag(true)
      }.labelsHidden()
      if v.externalEffects {
        Button("ElevenLabs settings") {
          s.providerChoice = .eleven
          s.page = 2
        }
        LabeledContent("Per effect $") {
          TextField("Estimate", value: $s.voiceOptions.effectPrice, format: .number).frame(
            width: 77)
        }
      } else {
        Text("Twelve effects generated locally. Join matching ambience across adjacent shots.")
          .font(.caption).foregroundStyle(Color.muted)
      }
      Divider()
      Text("Project budget").kicker()
      Text("$" + number(s.p.spend) + " / $" + number(s.p.budget)).font(.headline.monospacedDigit())
      Text(
        "Use authorized voices and disclose synthetic speech. Estimates are recorded when requests are submitted."
      ).font(.caption).foregroundStyle(Color.muted)
      Button("Save voice settings") {
        if !s.test { v.save() }
        s.status = "Saved locally on this Mac"
      }
    }
  }
  func choose(_ model: Bool) {
    let picker = NSOpenPanel()
    picker.title = model ? "Choose a trusted ONNX voice" : "Choose a trusted Piper executable"
    picker.canChooseDirectories = false
    picker.allowsMultipleSelection = false
    if picker.runModal() == .OK, let url = picker.url {
      if model { s.voiceOptions.modelPath = url.path } else { s.voiceOptions.piper = url.path }
    }
  }
}
