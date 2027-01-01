import SwiftUI

struct Inspector: View {
  @EnvironmentObject var s: Studio
  func field<T>(_ key: WritableKeyPath<Clip, T>, _ fallback: T) -> Binding<T> {
    Binding(
      get: { s.current?[keyPath: key] ?? fallback }, set: { v in s.edit { $0[keyPath: key] = v } })
  }
  func choices(_ name: String, _ key: WritableKeyPath<Clip, String>, _ values: [String])
    -> some View
  {
    Picker(name, selection: field(key, values[0])) { ForEach(values, id: \.self) { Text($0) } }
  }
  var body: some View {
    ScrollView {
      if let c = s.current {
        VStack(alignment: .leading, spacing: 13) {
          HStack {
            Text(c.asset.name).font(.headline).lineLimit(1)
            Spacer()
            Menu("Replace") {
              Button("Choose file…") { s.chooseReplacement() }
              ForEach(s.p.media.filter { $0.kind != "audio" && $0.id != c.asset.id }) { asset in
                Button(asset.name) { s.replaceShotMedia(asset) }
              }
            }.fixedSize()
          }
          if !c.asset.bundled {
            Button {
              let start = c.asset.kind == "image" ? 0 : c.start
              let end =
                c.asset.kind == "image"
                ? c.asset.length : min(c.asset.length, start + c.elapsedSource(c.seconds))
              s.openMasks(c.asset, start: start, end: end)
            } label: {
              Label("Mask private areas…", systemImage: "rectangle.dashed")
            }
            .help("Use the source before edits. Clears any staged review frames.")
          }
          ScreenDetailControls()
          if c.asset.drawing != nil { Button("Edit drawing") { s.openDrawing(shot: c) } }
          if let recipe = c.asset.animation {
            Button("Reopen motion recipe") { s.openMotion(text: c.caption, recipe: recipe) }
          }
          Text("Caption").kicker()
          TextField("Enter a caption", text: field(\.caption, ""), axis: .vertical).lineLimit(2...6)
          HStack {
            Text("Length")
            Spacer()
            TextField(
              "seconds", value: field(\.seconds, 1),
              format: .number.precision(.fractionLength(0...3))
            ).frame(width: 72)
            Text("sec")
          }
          if c.asset.kind == "video" {
            Text("Source in · \(number(c.start)) s")
            Slider(
              value: Binding(get: { c.start }, set: { v in s.edit { $0.start = v } }),
              in: 0...max(0.001, c.asset.length - 0.1))
            Text("Playback · \(number(c.speed))×")
            Slider(value: field(\.speed, 1), in: 0.5...3, step: 0.05)
            Toggle(
              "Ramp speed",
              isOn: Binding(
                get: { c.endSpeed != nil },
                set: { on in s.edit { $0.endSpeed = on ? $0.speed : nil } }))
            if let end = c.endSpeed {
              Text("End speed · \(number(end))×")
              Slider(
                value: Binding(get: { end }, set: { v in s.edit { $0.endSpeed = v } }), in: 0.5...3,
                step: 0.05)
            }
            if c.asset.audio {
              Text("Source volume · \(Int(c.gain*100))%")
              Slider(value: field(\.gain, 1), in: 0...2)
            }
          }
          choices("Grade", \.grade, grades)
          choices("Camera", \.motion, motions).disabled(c.detail != nil)
          choices("Transition", \.transition, cuts)
          LookControls()
          Button("Use this look on all shots") {
            s.p.clips = s.p.clips.map {
              var item = $0
              item.motion = c.motion
              item.grade = c.grade
              item.transition = c.transition
              item.tone.secondary = c.tone.secondary
              item.tone.blend = c.tone.blend
              item.tone.saturation = c.tone.saturation
              item.tone.contrast = c.tone.contrast
              item.tone.brightness = c.tone.brightness
              item.tone.effect = c.tone.effect
              return item
            }
          }
          Divider()
          Text("All captions").kicker()
          Button("Timed captions · \(s.p.cues.count)") { s.present("Captions") }
          Button("Translate and dub…") { s.openLanguages() }
          TextControls()
          Toggle("Burn into video", isOn: $s.p.burn)
          Toggle("Dark background", isOn: $s.p.backdrop)
          Picker("Font", selection: $s.p.font) {
            ForEach(
              [
                "System", "GeezaPro-Bold", "AvenirNext-Bold", "HelveticaNeue-Bold", "Georgia-Bold",
                "Menlo-Bold",
              ], id: \.self
            ) { Text($0) }
          }
          Slider(value: $s.p.subtitleSize, in: 0.5...2) { Text("Size") }
          Slider(value: $s.p.position, in: 0.1...0.92) { Text("Position") }
          Slider(value: $s.p.textWidth, in: 0.25...0.96) { Text("Width") }
          Slider(value: $s.p.textCenter, in: 0...1) { Text("Center") }
          if s.overlayGuide { Button("Fit inside guide") { s.fitCaptions() } }
          Text("Render preview to see timing, motion, grade and final caption styling.").font(
            .caption
          ).foregroundStyle(Color.muted)
        }.padding(3)
      } else {
        Text("Select a shot to edit.")
      }
    }
  }
}
struct Mixer: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          Text("Audio mixer").font(.headline)
          Button("Songs") { s.page = 3 }
          Spacer()
          Button("Import") { s.importFiles() }
        }
        Text(
          "Import audio you have permission to use. Tracks mix with the clip audio and stop at the end of the picture."
        ).font(.caption).foregroundStyle(Color.muted)
        Toggle("Duck music under voice tracks", isOn: $s.p.duck)
        if !s.musicBeds.isEmpty { MusicPlacement() }
        Button("Translate and dub…") { s.openLanguages() }
        Button("Voice & effects…") { s.openSound() }.buttonStyle(ActionStyle(primary: true))
        if !s.p.soundWarnings.isEmpty {
          Text(s.p.soundWarnings.joined(separator: "\n")).foregroundStyle(.orange).font(.caption)
        }
        Button("Narrate captions") { s.openSound(captions: s.p.visibleCaptions) }
        ForEach($s.p.sounds) { $a in
          VStack(alignment: .leading, spacing: 10) {
            if let source = a.soundSource {
              Text(source).font(.callout).foregroundStyle(Color.minty)
              if let words = a.transcript { Text(words).font(.callout).textSelection(.enabled) }
            }
            Button("Listen") { s.listenToFile(a.asset.url) }
            if let song = a.recording { Text(song.label).font(.headline).textSelection(.enabled) }
            Text(a.asset.name).lineLimit(1).truncationMode(.middle)
            Picker("Track", selection: $a.role) {
              ForEach(["Music", "Voice", "Effect"], id: \.self) { Text($0) }
            }
            Text("Level · \(Int(a.gain*100))%")
            Slider(value: $a.gain, in: 0...2)
            Text("Start · \(number(a.offset)) s")
            Slider(value: $a.offset, in: 0...max(0.1, s.p.duration))
            Text("Trim · \(number(a.trim)) s")
            Slider(value: $a.trim, in: 0...max(0.01, a.asset.length - 0.05))
            if a.offset + a.length > s.p.duration {
              Text("Audio extends past picture.").foregroundStyle(.orange).font(.caption)
            }
            DisclosureGroup("Length and fades") {
              LabeledContent("Play for · s") {
                TextField(
                  "",
                  value: Binding(
                    get: { a.length }, set: { a.playFor = max(0.01, min($0, a.asset.length)) }),
                  format: .number
                ).frame(width: 84)
              }
              LabeledContent("Fade in · s") {
                TextField(
                  "",
                  value: Binding(get: { a.fadeIn ?? 0 }, set: { a.fadeIn = max(0, min(120, $0)) }),
                  format: .number
                ).frame(width: 84)
              }
              LabeledContent("Fade out · s") {
                TextField(
                  "",
                  value: Binding(
                    get: { a.fadeOut ?? 0 }, set: { a.fadeOut = max(0, min(120, $0)) }),
                  format: .number
                ).frame(width: 84)
              }
              Button("Use remaining audio") { a.playFor = nil }
            }
            Toggle("Reduce noise", isOn: $a.denoise)
            TextField("Source or usage notes for credits", text: $a.license)
            if a.role == "Music" { MusicUsage(terms: $a.terms) }
            if !a.peaks.isEmpty {
              Wave(sound: a).frame(height: 55)
              Text("\(Int(a.bpm)) BPM estimate · \(a.beats.count) onsets").font(.caption)
              Button("Snap cuts to onsets") { s.sync(a) }.disabled(a.beats.isEmpty)
            }
            Button("Analyze first 30 minutes") { s.listen(a) }
            Button("Remove") {
              let id = a.id
              s.p.sounds.removeAll { $0.id == id }
            }
          }.padding(12).background(Color.tile, in: RoundedRectangle(cornerRadius: 10))
        }
      }
    }
  }
}
extension Studio {
  func reviewOnDevice() {
    guard !busy, task == "Plan edit" else { return }
    do {
      let proposal = try Plan.local(draft, project: p, selection: selection)
      let outcome = try proposal.apply(p)
      plan = proposal
      result = proposal.summary
      status =
        "On device · \(outcome.clips.count) shots · \(number(outcome.duration))s · Review before applying"
      history.add(p.name + " · Local edit · " + Date.now.formatted(), draft, result)
    } catch {
      plan = nil
      result = ""
      self.error = error.localizedDescription
    }
  }
}
struct AssistantPanel: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 13) {
        HStack {
          Badge(a: s.provider, edge: 26)
          Text("Director").font(.headline)
          Spacer()
          Button {
            s.present("History")
          } label: {
            Image(systemName: "clock.arrow.circlepath")
          }.help("History and activity")
          Button("Providers") {
            s.providerChoice = s.provider
            s.page = 2
          }
        }
        Picker(
          "Use",
          selection: Binding(
            get: { s.provider },
            set: {
              s.stagedID = nil
              s.targetBoardShot = nil
              s.provider = $0
              s.task = $0.tasks[0]
            })
        ) { ForEach(Provider.allCases) { a in Text(a.rawValue).tag(a) } }
        if s.provider == .runway { RunwayLink() }
        if s.task == "Image to video", let input = s.artworkInput {
          Text(input.caption).font(.headline)
          if let image = NSImage(data: input.bytes) {
            Image(nsImage: image).resizable().scaledToFit().frame(maxHeight: 164)
          }
          Text(
            "Runway will receive this exact JPEG and the prompt after approval. Generated poses can vary."
          ).font(.caption).foregroundStyle(Color.muted)
          Button("Use timeline still instead") { s.artworkInput = nil }
        } else if s.task == "Image to video" {
          Text(
            s.current?.asset.kind == "image"
              ? "The selected still will be sent to Runway as a cropped JPEG."
              : "Select a still image in the timeline."
          ).font(.caption).foregroundStyle(Color.muted)
        }
        Picker("Task", selection: $s.task) { ForEach(s.provider.tasks, id: \.self) { Text($0) } }
        if s.provider == .codexCLI && s.task == "Plan production" {
          Text(
            "Describe how you want to use connected providers. Codex drafts requests for review."
          ).font(.callout)
          Text(
            s.productionRules.description.isEmpty
              ? "Enable a provider in AI connections first." : s.productionRules.description
          ).foregroundStyle(Color.muted).font(.caption)
        }
        if !s.proposals.isEmpty { ProposalQueue() }
        if s.result.isEmpty {
          Text("Direct the next edit").font(.title3.bold())
          Text(
            s.task == "Plan edit"
              ? "Review with a model, or use Local edit for timing, framing and captions. One change per line."
              : "Choose a provider and describe what you need."
          )
          .foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
          if s.task == "Plan edit" {
            Menu("Try a local edit") {
              ForEach(
                [
                  "All shots, 3 seconds, 9:16, 30 fps",
                  "Selected shot, screen detail, focus 65% 30%, zoom 3x",
                  "First shot, warm, slow push, fade",
                  "Last shot, caption \"Try it on your next project\"",
                  "All shots, mute source, show captions",
                ], id: \.self
              ) { line in
                Button(line) {
                  s.draft = line
                  s.reviewOnDevice()
                }
              }
            }
          }
          ForEach(
            [
              "Give the first shot a stronger Persian hook. Keep the rest intact.",
              "Create a 15-second teaser with slow camera moves and a dramatic reveal.",
            ], id: \.self
          ) { prompt in
            Button {
              s.route(.codexCLI, "Plan edit", prompt)
            } label: {
              Text(prompt).multilineTextAlignment(.leading).frame(
                maxWidth: .infinity, alignment: .leading
              ).padding(12).background(Color.tile, in: RoundedRectangle(cornerRadius: 10))
            }.buttonStyle(.plain)
          }
          HStack {
            Button("Voiceover") { s.route(.eleven, "Narrate", s.p.script) }
            Button("Create image") { s.route(.fal, "Generate image", s.draft) }
          }
        } else {
          Text(s.result).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
          if let plan = s.plan {
            if let preview = try? plan.apply(s.p) {
              Text(
                "\(preview.ratio) · \(preview.fps) fps · \(number(preview.duration))s · Captions \(preview.burn ? "on" : "off")"
              ).font(.callout.bold())
              if s.p.clips.count > preview.clips.count || s.p.sounds.count > preview.sounds.count
                || s.p.layers.count > preview.layers.count
              {
                Text(
                  "This edit removes shots or attached cues from the timeline. The source files remain available."
                ).foregroundStyle(.orange).font(.caption)
              }
              ForEach(Array(preview.soundWarnings.prefix(3).enumerated()), id: \.offset) {
                _, warning in
                Text(warning).foregroundStyle(.orange).font(.caption)
              }
            }
            ForEach(Array(plan.shots.enumerated()), id: \.offset) { i, shot in
              VStack(alignment: .leading) {
                Text("\(i+1) · Source \(shot.source+1) · \(number(shot.seconds))s").kicker()
                Text(shot.caption)
                if let d = shot.detail {
                  Text(
                    "\(d.heading) · \(Int((d.x*100).rounded()))%, \(Int((d.y*100).rounded()))% · \(String(format:"%.1f",d.magnification))×"
                  ).font(.caption).foregroundStyle(Color.minty)
                }
                if shot.clearDetail == true { Text("Remove screen detail").font(.caption) }
                if let gain = shot.sourceGain {
                  Text("Source sound · \(Int((gain*100).rounded()))%").font(.caption)
                }
                if let speed = shot.speed { Text("Speed · \(number(speed))×").font(.caption) }
                Text("\(shot.grade) · \(shot.motion) · \(shot.transition)").font(.caption)
                  .foregroundStyle(Color.muted)
              }
            }
            Button("Apply to timeline") {
              do {
                let keep = s.current?.id
                s.p = try plan.apply(s.p)
                s.plan = nil
                s.choose(s.p.clips.firstIndex(where: { $0.id == keep }) ?? 0)
                s.result = plan.narration
                s.status = "Plan applied · Undo available"
              } catch { s.error = error.localizedDescription }
            }.buttonStyle(ActionStyle(primary: true))
            if !plan.narration.isEmpty {
              Button("Prepare voiceover") { s.route(.eleven, "Narrate", plan.narration) }
            }
            if !plan.visualPrompt.isEmpty {
              Button("Prepare visual") { s.route(.fal, "Generate image", plan.visualPrompt) }
              Button("Prepare video") { s.route(.fal, "Kling video", plan.visualPrompt) }
            }
          } else {
            Button("Set selected caption") { s.edit { $0.caption = s.result } }
            Button("Prepare animatic") {
              s.notes = s.result
              s.activeDepartment = "Planning"
              s.present("Desk")
            }
            Button("Use as post copy") { s.p.post = s.result }
            Button("Prepare voiceover") { s.route(.eleven, "Narrate", s.result) }
          }
          Button("Clear response") {
            s.result = ""
            s.plan = nil
          }
        }
      }.padding(2)
    }
    VStack(alignment: .leading, spacing: 9) {
      if s.targetBoardShot != nil {
        HStack {
          Text("Attach to storyboard shot").font(.caption)
          Spacer()
          Button("Detach") { s.targetBoardShot = nil }
        }
      } else if [.fal, .runway].contains(s.provider), s.current != nil {
        Toggle("Replace selected shot", isOn: $s.replaceShot)
      }
      if s.task == "Narrate" && s.current != nil {
        Toggle("Start at selected shot", isOn: $s.placeVoiceHere)
      }
      if s.provider != .codexCLI {
        if ["Write", "Plan edit"].contains(s.task) {
          PriceSuggestion(
            provider: s.provider,
            input: s.task == "Plan edit" ? Plan.prompt(s.p, s.draft) : s.p.direction + s.draft)
        }
        HStack {
          Text("Estimate $")
          TextField("Cost", value: $s.estimate, format: .number)
          Text("of $\(number(s.p.budget-s.p.spend)) left").font(.caption)
        }
      }
      TextField("Describe your edit…", text: $s.draft, axis: .vertical).textFieldStyle(.plain)
        .lineLimit(2...5)
      HStack {
        Button {
          s.page = 1
        } label: {
          Image(systemName: "plus")
        }.help("Add a library direction")
        if s.task == "Plan edit" {
          Button("Local edit") { s.reviewOnDevice() }.disabled(s.busy || s.p.clips.isEmpty)
            .help("Review common changes on your Mac. Only recognized instructions appear.")
        } else {
          Text(s.provider.id).foregroundStyle(Color.muted)
        }
        Spacer()
        Button {
          s.submit()
        } label: {
          Label("Review", systemImage: "arrow.up")
        }.buttonStyle(ActionStyle(primary: true))
      }
    }.padding(12).background(Color.tile, in: RoundedRectangle(cornerRadius: 13))
  }
}
struct Details: View {
  @EnvironmentObject var s: Studio
  @State var metric = Metric()
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(s.sheet).font(.title.bold())
      if s.sheet == "Queue" {
        QueuePanel().frame(height: 350)
      } else if s.sheet == "Captions" {
        SubtitlePanel().frame(height: 420)
      } else if s.sheet == "History" {
        HistoryPanel().frame(height: 430)
      } else if s.sheet == "Export" {
        Text("H.264 · MP4 · AAC when audio is present")
        Picker("Frame rate", selection: $s.p.fps) {
          ForEach(rates, id: \.self) { Text("\($0) fps") }
        }.pickerStyle(.segmented)
        Picker("Short edge", selection: $s.edge) {
          ForEach([720, 1080, 2160], id: \.self) { Text("\($0) px") }
        }
        Picker("Frame", selection: $s.p.ratio) { ForEach(ratios, id: \.self) { Text($0) } }
        Toggle("Use VideoToolbox encoding", isOn: $s.p.hardware)
        Toggle("Batch export all four aspect ratios", isOn: $s.batch)
        Toggle("Include on-screen captions", isOn: $s.p.burn)
        Toggle("Also export a looping version", isOn: $s.addLoop).disabled(s.p.duration < 0.6)
        if s.addLoop {
          HStack {
            Text("Blend \(s.loopSpan, specifier:"%.1f") s")
            Slider(value: $s.loopSpan, in: 0.1...3, step: 0.1)
          }
          Text(
            "Blends the tail into the beginning, shortening the loop. Keep the master for exact speech timing."
          ).font(.caption)
        }
        HStack {
          Text(s.renderEstimate).foregroundStyle(Color.muted).font(.callout)
          Spacer()
          Button("Versions and workflows…") {
            s.showing = false
            s.manage("Delivery")
          }
        }
        Text(
          "Includes three cover images, subtitles, review notes, post copy, and a project file linked to your original media."
        ).foregroundStyle(Color.muted)
        if s.p.sounds.contains(where: { $0.offset + $0.length > s.p.duration }) {
          Text("Audio will be cut at the end of the picture.").foregroundStyle(.orange)
        }
      } else {
        TextField("Project title", text: $s.p.name)
        TextField("Brand, audience, language and voice", text: $s.p.brand, axis: .vertical)
          .lineLimit(3...6)
        Text("Manual performance log").font(.headline)
        HStack {
          TextField("Video / version", text: $metric.label)
          Text("Views")
          TextField("", value: $metric.views, format: .number).frame(width: 62)
          Text("Shares")
          TextField("", value: $metric.shares, format: .number).frame(width: 62)
          Text("Avg sec")
          TextField("", value: $metric.seconds, format: .number).frame(width: 54)
        }
        Button("Add result") {
          s.p.metrics.append(metric)
          metric = Metric()
        }.disabled(!metric.valid)
        if !s.p.metrics.isEmpty {
          ScrollView {
            ForEach(s.p.metrics) { m in
              HStack {
                Text(m.label)
                Spacer()
                Text(
                  "\(m.views) views · \(number(100*Double(m.shares)/Double(max(1,m.views))))% shared · \(number(m.seconds)) s"
                )
                Button("Remove") { s.p.metrics.removeAll { $0.id == m.id } }
              }
            }
          }.frame(height: 94)
        }
      }
      if s.sheet != "History" && s.sheet != "Captions" && s.sheet != "Queue" {
        TextField("Post copy and hashtags", text: $s.p.post, axis: .vertical).lineLimit(3...6)
      }
      HStack {
        Spacer()
        Button("Close") { s.showing = false }
        if s.sheet == "Export" {
          Button("Choose folder…") { s.export() }.buttonStyle(ActionStyle(primary: true))
        }
      }
    }.padding(30).frame(width: 570).preferredColorScheme(.dark)
  }
}

struct HistoryPanel: View {
  @EnvironmentObject var s: Studio
  @State var query = ""
  @State var list = [Exchange]()
  @State var activity = false
  var body: some View {
    VStack {
      Picker("", selection: $activity) {
        Text("Conversations").tag(false)
        Text("Activity").tag(true)
      }.labelsHidden().pickerStyle(.segmented)
      if !activity { TextField("Search local history", text: $query) }
      ScrollView {
        if activity {
          ForEach(Array(s.activities.enumerated()), id: \.offset) { _, message in
            Text(message).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
          }
        } else {
          ForEach(list) { row in
            VStack(alignment: .leading, spacing: 9) {
              Text(row.title).kicker()
              Text(row.prompt).bold()
              Text(row.reply).lineLimit(4).textSelection(.enabled)
              HStack {
                Button("Continue with context") {
                  s.route(
                    .codexCLI, "Write",
                    row.prompt + "\nPrevious answer:\n" + row.reply + "\nNext request:\n")
                  s.showing = false
                }
                Button("View response") {
                  s.inspector = 0
                  s.page = 0
                  s.hideInspector = false
                  s.result = row.reply
                  s.plan = nil
                  s.showing = false
                }
                Spacer()
                Button("Delete") {
                  s.history.delete(row.id)
                  list = s.history.read(query)
                }
              }
            }.card()
          }
        }
      }
    }.onAppear { list = s.history.read("") }.onChange(of: query) { _, _ in
      list = s.history.read(query)
    }
  }
}

struct LayerPanel: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          Text("Visual layers").font(.headline)
          Spacer()
          Menu("Add") {
            Button("Drawing…") { s.openDrawing() }
            Button("Motion studio…") { s.openMotion(4) }
            Button("Title") {
              s.p.layers.append(Layer(text: "New title", start: s.start, size: 0.25))
            }
            ForEach(s.p.media.filter { $0.kind != "audio" }) { a in
              Button(a.name) {
                s.p.layers.append(Layer(asset: a, start: s.start, duration: min(5, a.length)))
              }
            }
          }
        }
        Text(
          "Layers stack from back to front. Keyframe position, scale, rotation and opacity. Use Live to review the result."
        ).font(.caption).foregroundStyle(Color.muted)
        ForEach($s.p.layers) { $l in
          VStack(alignment: .leading, spacing: 10) {
            Toggle(l.asset?.name ?? "Title", isOn: $l.visible)
            if l.asset?.drawing != nil { Button("Edit drawing") { s.openDrawing(layer: l) } }
            if let recipe = l.asset?.animation {
              Button("Reopen motion recipe") { s.openMotion(recipe: recipe) }
            }
            if l.asset == nil { TextField("Text", text: $l.text, axis: .vertical) }
            HStack {
              Text("In")
              TextField("", value: $l.start, format: .number)
              Text("Length")
              TextField("", value: $l.duration, format: .number)
            }.disabled(l.artwork != nil || l.marker != nil)
            if l.artwork != nil {
              HStack {
                Label("Linked artwork", systemImage: "link").foregroundStyle(Color.minty)
                Spacer()
                Button("Detach") {
                  if let index = s.p.layers.firstIndex(where: { $0.id == l.id }) {
                    s.p.detachArtwork(at: index)
                  }
                }
              }
            } else if l.marker != nil {
              Text("Drag the pointer on the timeline to change its delay.").font(.caption)
                .foregroundStyle(Color.muted)
            }
            Slider(value: $l.x, in: 0...1) { Text("Start X") }
            Slider(value: $l.y, in: 0...1) { Text("Start Y") }
            Slider(value: $l.endX, in: 0...1) { Text("End X") }
            Slider(value: $l.endY, in: 0...1) { Text("End Y") }
            Slider(value: $l.size, in: 0.03...1) { Text("Scale") }
            Slider(value: $l.opacity, in: 0...1) { Text("Opacity") }
            Toggle("Fade edges", isOn: $l.fade)
            MotionKeys(layer: $l)
            if l.asset != nil {
              Toggle(
                "Key out green", isOn: Binding(get: { l.chroma ?? false }, set: { l.chroma = $0 }))
            }
            HStack {
              Button("Bring forward") {
                if let i = s.p.layers.firstIndex(where: { $0.id == l.id }), i + 1 < s.p.layers.count
                {
                  s.p.layers.swapAt(i, i + 1)
                }
              }
              Button("Delete") {
                let id = l.id
                s.p.layers.removeAll { $0.id == id }
              }
            }
          }.padding(12).background(Color.tile, in: RoundedRectangle(cornerRadius: 10))
        }
      }
    }
  }
}

struct SubtitlePanel: View {
  @EnvironmentObject var s: Studio
  @State var warning = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(
        "A timed track replaces all shot captions during rendering and SRT export. Times stay fixed when you move a shot."
      ).foregroundStyle(Color.muted)
      HStack {
        Button("Load SRT…") {
          let o = NSOpenPanel()
          if o.runModal() == .OK, let u = o.url {
            do {
              s.p.cues = try Cue.parse(String(contentsOf: u, encoding: .utf8))
              warning = ""
            } catch { warning = error.localizedDescription }
          }
        }
        Button("Copy from shots") {
          var q = s.p
          q.cues = []
          s.p.cues = q.visibleCaptions
        }.disabled(!s.p.cues.isEmpty)
        Button("Restore shot captions") { s.p.cues = [] }
        Button("Add cue") {
          s.p.cues.append(Cue(start: s.start, end: s.start + 1, text: "Caption"))
        }
      }
      HStack {
        Button("Languages…") { s.openLanguages() }
        Button("OpenAI transcription") {
          s.showing = false
          s.route(.open, "Transcribe", "")
        }
        Button("Word timing") {
          s.showing = false
          s.route(.open, "Word captions", "")
        }
      }
      if !warning.isEmpty { Text(warning).foregroundStyle(.orange) }
      TextControls()
      if let note = s.p.captionNotes.first { Text(note).font(.caption).foregroundStyle(.orange) }
      ScrollView {
        LazyVStack {
          ForEach($s.p.cues) { $cue in
            HStack {
              TextField("Start", value: $cue.start, format: .number).frame(width: 65)
              TextField("End", value: $cue.end, format: .number).frame(width: 65)
              TextField("Caption", text: $cue.text, axis: .vertical)
              Button {
                let id = cue.id
                s.p.cues.removeAll { $0.id == id }
              } label: {
                Image(systemName: "trash")
              }
            }
          }
        }
      }
    }
  }
}

struct OutputJob: Identifiable {
  var id = UUID()
  var project: Project
  var folder: URL
  var all: [String]
  var size: Int
  var loopSeconds: Double?
  var titleCard: String?
  var recipe: DeliveryRecipe?
}
struct QueuePanel: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if let current = s.rendering {
        HStack {
          Text(current.project.name).bold()
          Text(s.renderState)
          Spacer()
          Button("Stop") { s.renderRunner?.cancel() }
        }
      } else {
        Text("Ready to render")
      }
      ScrollView {
        ForEach(Array(s.queue.enumerated()), id: \.element.id) { i, job in
          HStack {
            Text(job.project.name)
            Text("\(job.size) px · " + job.all.joined(separator: ", "))
            Spacer()
            Button("Earlier") {
              if i > 0 && s.queue.indices.contains(i) { s.queue.swapAt(i - 1, i) }
            }.disabled(i == 0)
            Button("Remove") { s.queue.removeAll { $0.id == job.id } }
          }
        }
        ForEach(Array(s.renderLog.enumerated()), id: \.offset) { _, str in
          Text(str).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(
            .vertical, 6)
        }
      }
    }
  }
}
