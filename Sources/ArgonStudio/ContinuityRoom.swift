import SwiftUI

struct GuideBuilder: View {
  @EnvironmentObject var s: Studio
  @State private var title = "Sprig"
  @State private var palette = 0
  var body: some View {
    HStack(spacing: 20) {
      VStack(alignment: .leading, spacing: 10) {
        Text("Make a project guide").font(.title2.bold())
        Text("Three transparent poses. Save a brand kit to use the same guide across episodes.")
          .foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
        HStack {
          TextField("Name", text: $title).frame(maxWidth: 150)
          Picker("Palette", selection: $palette) {
            ForEach(GuideArtwork.palettes.indices, id: \.self) { n in
              Text(GuideArtwork.palettes[n]).tag(n)
            }
          }.frame(maxWidth: 180)
        }
        Button("Create three poses") { s.generateGuide(name: title, palette: palette) }
          .buttonStyle(ActionStyle(primary: true))
      }.frame(maxWidth: .infinity, alignment: .leading)
      ForEach(GuideArtwork.Pose.allCases, id: \.self) { pose in
        if let art = GuideArtwork(palette: palette, pose: pose).image(272) {
          VStack(spacing: 6) {
            Image(decorative: art, scale: 1).resizable().scaledToFit().frame(
              maxWidth: 116, maxHeight: 122)
            Text(pose.rawValue).font(.caption).foregroundStyle(Color.muted)
          }
        }
      }
    }.card(20)
  }
}
struct PosePicker: View {
  @EnvironmentObject var s: Studio
  @Binding var person: Persona
  var body: some View {
    HStack(spacing: 10) {
      Menu("Add pose") {
        ForEach(s.p.media.filter { $0.kind == "image" && !person.references.contains($0.id) }) {
          asset in
          Button(asset.name) {
            guard
              let label = s.titlePrompt(
                "Name this appearance", "Pose \((person.poses ?? []).count+1)")
            else { return }
            person.poses =
              (person.poses ?? []) + [CastPose(title: String(label.prefix(200)), id: asset.id)]
          }
        }
      }.fixedSize().disabled((person.poses ?? []).count >= 1000)
      ScrollView(.horizontal) {
        HStack {
          ForEach(person.poses ?? []) { pose in
            HStack(spacing: 5) {
              Text(verbatim: pose.title).lineLimit(1)
              Button {
                person.poses?.removeAll { $0.id == pose.id }
              } label: {
                Image(systemName: "xmark.circle")
              }.buttonStyle(.plain).help(
                "Remove pose from the character. Keep current timeline layers.")
            }.padding(.horizontal, 8).padding(.vertical, 4).background(Color.tile, in: Capsule())
          }
        }
      }.frame(height: 32)
    }
  }
}
struct ContinuityRoom: View {
  @EnvironmentObject var s: Studio
  @ObservedObject var state: CastSession
  @State private var review = false
  @State private var zoomed: FrameSample?
  @State private var confirmLink = false
  func countText(_ n: Int) -> String { "\(n) " + (n == 1 ? "shot" : "shots") }
  var card: Persona? { s.p.cast.first { $0.id == state.personaID } }
  var source: Asset? { s.p.media.first { $0.id == state.poseID } }
  var selected: Clip? { s.p.clips.first { $0.id == state.focus } ?? s.current }
  var anchors: [Layer] {
    s.p.layers.filter { $0.artwork != nil && $0.artwork?.character == state.personaID }
  }
  var touched: Bool {
    anchors.contains { l in l.artwork.map { state.shots.contains($0.shot) } ?? false }
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 16) {
        Button {
          s.manage("Characters")
        } label: {
          Label("Characters", systemImage: "chevron.left")
        }.buttonStyle(ActionStyle())
        Text("Continuity").font(.title2.bold())
        if let card {
          Picker(
            "Character",
            selection: Binding(
              get: { card.id },
              set: { id in
                if let item = s.p.cast.first(where: { $0.id == id }) { s.openCast(item) }
              })
          ) {
            ForEach(s.p.cast) { p in Text(verbatim: p.name).tag(p.id) }
          }.labelsHidden().frame(width: 180)
        }
        Spacer()
        Text("\(anchors.count) linked " + (anchors.count == 1 ? "shot" : "shots")).foregroundStyle(
          Color.muted)
        Button("Save kit") { s.capture(.brand) }
        Button("Editor") {
          if let n = s.p.clips.firstIndex(where: { $0.id == state.focus }) { s.choose(n) }
          s.hideInspector = false
          s.inspector = 3
          s.page = 0
        }
      }.padding(.horizontal, 22).padding(.vertical, 13)
      Divider()
      if let card {
        HStack(alignment: .top, spacing: 0) {
          leftColumn(card).frame(width: 260).background(Color.panel)
          Divider()
          center(card).frame(maxWidth: .infinity, maxHeight: .infinity)
          Divider()
          rightColumn(card).frame(width: 298).background(Color.panel)
        }.confirmationDialog(
          "Replace linked artwork in the selected shots?", isPresented: $confirmLink
        ) {
          Button("Replace pose and layer settings") { s.linkArtwork(card) }
          Button("Cancel", role: .cancel) {}
        } message: {
          Text(
            "This resets the placement and keyframes of this character on the selected shots. Other layers stay unchanged."
          )
        }
        .sheet(isPresented: $review) { reviewSheet(card) }
        .sheet(item: $zoomed) { sample in
          VStack(alignment: .leading, spacing: 12) {
            HStack {
              Text("Local frame · " + sample.timeLabel).font(.headline)
              Spacer()
              Button("Done") { zoomed = nil }.keyboardShortcut(.cancelAction)
            }
            FramePicture(sample: sample)
          }.padding(22).frame(width: 940, height: 630)
        }
      } else {
        ContentUnavailableView("Choose a character", systemImage: "person.crop.square")
      }
    }
  }
  func leftColumn(_ card: Persona) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Artwork").kicker()
      if let source {
        ZStack {
          Color.ink
          Art(source, fitToGrid: true).aspectRatio(source.displayAspect ?? 1, contentMode: .fit)
            .padding(6)
        }.frame(width: 218, height: 145).clipShape(RoundedRectangle(cornerRadius: 12))
      }
      Picker("Pose", selection: $state.poseID) {
        if card.artworkOptions.isEmpty { Text("Select a reference").tag(Optional<UUID>.none) }
        ForEach(card.artworkOptions) { pose in Text(verbatim: pose.title).tag(Optional(pose.id)) }
      }
      Picker("Place", selection: $state.position) {
        ForEach(ArtworkPosition.allCases) { item in Text(item.id).tag(item) }
      }
      HStack(spacing: 8) {
        Text("Size")
        Slider(value: $state.scale, in: 0.06...0.38)
        Text("\(Int((state.scale*100).rounded()))%").monospacedDigit()
      }
      Button {
        if touched { confirmLink = true } else { s.linkArtwork(card) }
      } label: {
        Label("Link to " + countText(state.shots.count), systemImage: "link").frame(
          maxWidth: .infinity)
      }.buttonStyle(ActionStyle(primary: true)).disabled(source == nil || state.shots.isEmpty)
      HStack {
        Button("Unlink and remove") {
          s.p.removeArtwork(card.id, shots: state.shots)
          s.status = "Removed selected artwork from the cut · undo available"
        }.disabled(!touched)
        Spacer()
        Button("Undo") { s.undo() }.disabled(s.undoStack.isEmpty)
      }
      Text("Shot selection").kicker()
      HStack {
        Button("All") { state.shots = Set(s.p.clips.map(\.id)) }
        Button("Linked") { state.shots = Set(anchors.compactMap { $0.artwork?.shot }) }
        Button("Clear") { state.shots = [] }
      }.controlSize(.small)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 6) {
          ForEach(Array(s.p.clips.enumerated()), id: \.element.id) { n, clip in
            HStack(spacing: 9) {
              Toggle(
                "",
                isOn: Binding(
                  get: { state.shots.contains(clip.id) },
                  set: { enabled in
                    if enabled {
                      state.shots.insert(clip.id)
                      state.focus = clip.id
                    } else {
                      state.shots.remove(clip.id)
                    }
                  })
              ).labelsHidden().accessibilityLabel("Include shot \(n+1)")
              Button {
                state.focus = clip.id
              } label: {
                HStack {
                  Text("\(n+1)").font(.headline.monospacedDigit())
                  Text(clip.caption.isEmpty ? clip.asset.name : clip.caption).lineLimit(1)
                  Spacer(minLength: 3)
                  if anchors.contains(where: { $0.artwork?.shot == clip.id }) {
                    Image(systemName: "link").foregroundStyle(Color.minty)
                  }
                }.contentShape(Rectangle())
              }.buttonStyle(.plain)
            }.padding(7).background(
              state.focus == clip.id ? Color.tile : .clear, in: RoundedRectangle(cornerRadius: 7))
          }
        }
      }.frame(maxHeight: .infinity)
    }.padding(18)
  }
  func center(_ card: Persona) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text("Review the cut").font(.title3.bold())
        Spacer()
        if let proof = state.proof {
          Button("Save sheet…") { s.saveCastSheet(proof) }
        }
      }
      HStack(spacing: 12) {
        Text("Shot position").foregroundStyle(Color.muted)
        Slider(value: $state.fraction, in: 0...1)
        Text("\(Int((state.fraction*100).rounded()))%").monospacedDigit()
        Button("Render frames") { s.proveCast(card) }
          .disabled(!(1...11).contains(state.shots.count) || card.reference == nil)
      }
      if let proof = state.proof {
        ScrollView {
          LazyVGrid(
            columns: proof.takes.count == 3
              ? Array(repeating: GridItem(.flexible(), spacing: 14), count: 2)
              : [GridItem(.adaptive(minimum: 210), spacing: 14)], alignment: .leading,
            spacing: 16
          ) {
            VStack(alignment: .leading, spacing: 8) {
              picture(proof.reference)
              Label("Reference", systemImage: "pin.fill").font(.headline).foregroundStyle(
                Color.minty)
              palette(proof, proof.referencePresence)
            }.card(10)
            ForEach(proof.takes) { take in
              VStack(alignment: .leading, spacing: 8) {
                picture(take.still)
                HStack {
                  Text("Shot \(take.index+1)").font(.headline)
                  Spacer()
                  Toggle(
                    "AI review",
                    isOn: Binding(
                      get: { state.send.contains(take.id) },
                      set: { enabled in
                        if enabled {
                          state.send.insert(take.id)
                        } else {
                          state.send.remove(take.id)
                        }
                      })
                  ).font(.caption)
                }
                Text(proof.notes(take)).font(.callout).lineLimit(2).foregroundStyle(
                  proof.missing(take).isEmpty ? Color.muted : Color.orange)
                palette(proof, take.presence)
              }.card(10)
            }
          }.padding(3)
        }
        Text(
          "Click a picture to inspect it. Swatches show approximate color coverage across the full thumbnail. Backgrounds also count."
        ).font(.caption).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
      } else if let clip = selected {
        ZStack {
          Color.black
          Art(
            clip.asset, time: clip.start + clip.elapsedSource(clip.seconds * state.fraction),
            fitToGrid: true, turns: clip.tone.quarterTurns, flip: clip.tone.mirrored
          )
          .aspectRatio(clip.pictureAspect, contentMode: .fit)
        }.clipShape(RoundedRectangle(cornerRadius: 13))
        Text("Source before compositing").kicker()
        Text(
          "Choose 1–11 shots, then Render frames for a local comparison with your reference. The stills include current graphics and captions. You can compare existing artwork without adding a layer."
        ).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
      } else {
        ContentUnavailableView(
          "Add a shot to compare", systemImage: "rectangle.stack",
          description: Text("Save this guide in a brand kit or start your video in Create."))
      }
    }.padding(20)
  }
  func picture(_ sample: FrameSample) -> some View {
    Button {
      zoomed = sample
    } label: {
      FramePicture(sample: sample).frame(maxWidth: .infinity).frame(height: 164)
    }.buttonStyle(.plain)
  }
  func palette(_ proof: ContinuityProof, _ values: [Double]) -> some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 10) {
        ForEach(proof.swatches.indices, id: \.self) { n in
          HStack(spacing: 4) {
            Circle().fill(Color(hex: proof.swatches[n])).frame(width: 11, height: 11)
            Text(String(format: "%.2f%%", values[n] * 100)).font(.caption.monospacedDigit())
          }.help("#" + proof.swatches[n])
        }
      }
    }.frame(height: 16)
  }
  func rightColumn(_ card: Persona) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Text("Design notes").kicker()
        Text(verbatim: card.direction).fixedSize(horizontal: false, vertical: true).textSelection(
          .enabled)
        if card.swatches(s.p).isEmpty {
          Text("Add a hex color like #72E8B6 to the wardrobe or brand palette to check coverage.")
            .foregroundStyle(Color.muted)
        }
        Text(
          "Link only artwork meant to be visible in the cut. A reference sheet or photo can stay separate for comparison."
        ).foregroundStyle(Color.muted).font(.callout)
        Divider()
        if let source {
          Button("Prepare Runway animation…") { s.prepareArtwork(card, source: source) }
          Text("Use the selected pose as a starting frame. Review the prepared JPEG in Editor.")
            .font(.caption).foregroundStyle(Color.muted)
          Divider()
        }
        Text("Optional visual review").font(.headline)
        Text(
          "Select individual shots above their swatches. The reference and selected stills can include private text, captions and other visible layers."
        ).foregroundStyle(Color.muted).font(.callout)
        Picker("Model", selection: $s.creativeModel) {
          Text("On device").tag("On device")
          ForEach(s.directorModels) { model in Text(model.id).tag(model.id) }
        }
        if let model = s.selectedDirector, model != .codexCLI {
          HStack {
            Text("Estimate $")
            TextField("", value: $s.estimate, format: .number)
          }
        }
        TextField("What do you want checked?", text: $state.question, axis: .vertical).lineLimit(
          2...5
        ).textFieldStyle(.roundedBorder)
        Button {
          review = true
        } label: {
          Label("Review " + countText(state.send.count) + " + reference", systemImage: "eye").frame(
            maxWidth: .infinity)
        }.buttonStyle(ActionStyle(active: true)).disabled(
          state.proof == nil || state.send.isEmpty || s.selectedDirector == nil)
        if s.selectedDirector == nil {
          Text(
            "Choose a connected visual model to ask a question. Local inspection is always available."
          ).font(.caption).foregroundStyle(Color.muted)
        }
        if !state.notes.isEmpty {
          Text("Review notes").kicker()
          Text(verbatim: state.notes).textSelection(.enabled).fixedSize(
            horizontal: false, vertical: true)
        }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
    }
  }
  func reviewSheet(_ card: Persona) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Review what leaves your Mac").font(.title2.bold())
      if let proof = state.proof,
        let payload = try? proof.review(card, selected: state.send, question: state.question)
      {
        let frames =
          [proof.reference] + proof.takes.filter { state.send.contains($0.id) }.map(\.still)
        FrameStrip(items: frames)
        Text(
          "This includes visible content from the finished frames. The director receives the prompt below and these \(frames.count) JPEGs."
        ).foregroundStyle(Color.muted)
        ScrollView {
          Text(verbatim: payload.prompt).textSelection(.enabled).frame(
            maxWidth: .infinity, alignment: .leading)
        }.card(12)
        HStack {
          Button("Cancel") { review = false }.keyboardShortcut(.cancelAction)
          Spacer()
          Button("Continue with \(s.selectedDirector?.id ?? "")") {
            review = false
            let provider = s.selectedDirector
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
              guard !s.busy, s.castEdit === state, provider == s.selectedDirector,
                state.proof?.reference.id == proof.reference.id
              else { return }
              s.reviewStills(payload.prompt, pictures: payload.pictures) { result in
                if state.proof?.reference.id == proof.reference.id { state.notes = result }
              }
            }
          }.buttonStyle(ActionStyle(primary: true))
        }
      } else {
        Text("Choose fewer shots or update the review sheet.")
        Button("Close") { review = false }
      }
    }.padding(21).frame(width: 670, height: 550)
  }
}
