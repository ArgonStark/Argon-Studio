import SwiftUI

/// The visible inset and the renderer crop the same normalized region.
private struct ScreenWithFocus: View {
  @EnvironmentObject var s: Studio
  @ObservedObject var session: ScreenSession
  var item: ScreenStep { session.step }
  var style: ScreenDetail { item.style }
  var aspect: Double { session.result?.aspect ?? item.clip.pictureAspect }
  var index: Int { session.index }
  var region: CGRect {
    let size = dimensions(session.cut.ratio, 1080)
    let stripe = ProductStage(size.0, size.1).detail.aspect
    let w = min(1, stripe / aspect) / style.magnification
    let h = min(1, aspect / stripe) / style.magnification
    return CGRect(
      x: min(1 - w, max(0, style.x - w / 2)), y: min(1 - h, max(0, style.y - h / 2)), width: w,
      height: h)
  }

  @ViewBuilder var picture: some View {
    if let bytes = session.result?.jpeg, let picture = NSImage(data: bytes) {
      Image(nsImage: picture).resizable().interpolation(.high)
    } else {
      Art(
        item.clip.asset, time: item.time, fitToGrid: true, turns: item.clip.tone.quarterTurns,
        flip: item.clip.tone.mirrored)
    }
  }

  var body: some View {
    GeometryReader { g in
      let pane = g.size
      let wide = min(pane.width, (pane.height - 136) * aspect)
      let high = max(1, wide / aspect)
      VStack(spacing: 12) {
        ZStack {
          picture.frame(width: wide, height: high)
          if item.framed && item.confirmed {
            let rect = region
            Rectangle().strokeBorder(.black.opacity(0.8), lineWidth: 4)
              .overlay(Rectangle().strokeBorder(Color.minty, lineWidth: 2))
              .frame(width: wide * rect.width, height: high * rect.height)
              .position(x: wide * rect.midX, y: high * rect.midY)
            Circle().stroke(.black, lineWidth: 4).overlay(
              Circle().stroke(Color.minty, lineWidth: 2)
            )
            .frame(width: 13, height: 13).position(x: style.x * wide, y: style.y * high)
          }
        }.frame(width: wide, height: high).clipped()
          .contentShape(Rectangle()).gesture(
            DragGesture(minimumDistance: 0).onChanged { tap in
              session.cut.steps[index].point(tap.location.x / wide, tap.location.y / high)
            }
          ).accessibilityLabel("Position the magnifier on the source")
        if item.framed && item.confirmed {
          let rect = region
          let stripe = rect.width / rect.height * aspect
          let iw = min(pane.width, 97 * stripe)
          let ih = iw / stripe
          ZStack(alignment: .topLeading) {
            Color.black
            picture.frame(width: iw / rect.width, height: ih / rect.height)
              .offset(x: -iw * rect.minX / rect.width, y: -ih * rect.minY / rect.height)
          }.frame(width: iw, height: ih, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.minty.opacity(0.7)))
          Text("Detail · \(String(format:"%.1f",style.magnification))×").font(.caption)
            .foregroundStyle(Color.minty)
        } else {
          VStack(spacing: 8) {
            Image(systemName: "cursorarrow.rays").font(.title2)
            Text(
              item.needsPoint
                ? "Click the control or select a matching label."
                : "Full screen · Click anywhere to add a detail."
            )
            .foregroundStyle(Color.muted)
          }.frame(height: 107)
        }
      }.frame(width: pane.width, height: pane.height)
    }
  }
}

struct ScreenWorkshop: View {
  @EnvironmentObject var s: Studio
  @ObservedObject var session: ScreenSession
  var cut: ScreenCut { session.cut }
  var step: ScreenStep { session.step }
  var single: Bool { session.single }
  var index: Int { session.index }
  var field: Binding<ScreenStep> { $session.cut.steps[index] }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 16) {
        Button {
          s.page = single ? 0 : 4
        } label: {
          Label(single ? "Editor" : "Storyboard", systemImage: "chevron.left")
        }
        Text(single ? "Find a control" : "Screen cut").font(.title2.bold())
        if !single {
          TextField("Project name", text: $session.cut.name).frame(maxWidth: 275)
          Text(cut.ratio).foregroundStyle(Color.muted)
        }
        Spacer()
        Label("On this Mac", systemImage: "desktopcomputer").foregroundStyle(Color.minty)
        if !single {
          Button("Find quoted labels") { s.scanScreens(session, all: true) }
            .help(
              "Find a single matching label on each unresolved shot, including any supplied by your director."
            )
            .disabled(cut.pending.isEmpty)
        }
      }.padding(.horizontal, 18).frame(height: 60).background(Color.panel)
      Divider()
      HStack(spacing: 0) {
        if !single {
          shots.frame(width: 226).background(Color.panel)
          Divider()
        }
        VStack(alignment: .leading, spacing: 13) {
          HStack(spacing: 9) {
            Text("Source").kicker()
            Text(step.clip.asset.name).lineLimit(1).truncationMode(.middle)
            Spacer()
            if !single {
              Button("Full screen") {
                session.cut.steps[index].framed = false
              }.disabled(!step.framed)
            }
          }
          ScreenWithFocus(session: session).frame(minHeight: 210, maxHeight: .infinity)
          if step.clip.asset.kind == "video" {
            HStack {
              Text("Frame").foregroundStyle(Color.muted)
              Slider(
                value: Binding(
                  get: { step.sample },
                  set: { n in
                    session.result = nil
                    session.cut.steps[index].sample = n
                  }), in: 0...0.98)
              Text(clock(step.time, true)).monospacedDigit()
            }.help(
              "Choose a source frame for text recognition. The detail stays fixed throughout the shot."
            )
          }
          HStack {
            Text("Zoom")
            Slider(value: field.style.magnification, in: 1...8, step: 0.1)
            Text(String(format: "%.1f×", step.style.magnification)).monospacedDigit()
            Button("Center") { session.cut.steps[index].point(0.5, 0.5) }
          }
          if !single {
            HStack {
              TextField("Short heading", text: field.style.heading).disabled(!step.framed)
              TextField("Brand", text: $session.cut.brand).frame(maxWidth: 165)
            }
            TextField("Caption", text: field.clip.caption, axis: .vertical).lineLimit(1...3)
          }
        }.padding(20).frame(maxWidth: .infinity)
        Divider()
        ScrollView {
          VStack(alignment: .leading, spacing: 14) {
            find
            if !single {
              Divider()
              settings
            }
          }.padding(17).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(width: 296).background(Color.panel)
      }
      Divider()
      HStack(spacing: 13) {
        if single {
          Text("Updates only this shot’s focus and zoom.")
        } else if cut.unresolved > 0 {
          Label(
            "\(cut.unresolved) \(cut.unresolved == 1 ? "shot needs" : "shots need") a point. Select the control or keep the full screen.",
            systemImage: "scope"
          )
          .foregroundStyle(.orange)
          Button("Next unresolved") {
            if let i = cut.steps.firstIndex(where: { $0.needsPoint }) { session.select(i) }
          }
        } else {
          Text("New project with linked sources and brand kit. Your current timeline stays intact.")
            .foregroundStyle(Color.muted).lineLimit(2)
        }
        Spacer()
        Button {
          s.applyScreenCut(session)
        } label: {
          Label(
            single ? "Use focus" : "Build new project",
            systemImage: single ? "scope" : "rectangle.stack.badge.plus")
        }.buttonStyle(ActionStyle(primary: true))
          .disabled(
            single
              ? !step.confirmed
              : cut.unresolved > 0 || (cut.speech != .off && cut.voiceCount == 0)
                || cut.unclearLine != nil || (cut.needsPiper && !s.voiceOptions.piperReady))
      }.padding(.horizontal, 20).frame(height: 60).background(Color.panel)
    }
  }
  var shots: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Shots · \(cut.steps.count)").kicker()
      Text(
        "\(cut.focusedCount) \(cut.focusedCount == 1 ? "detail" : "details") · \(cut.unresolved) to review"
      ).foregroundStyle(Color.muted)
      ScrollView {
        LazyVStack(spacing: 8) {
          ForEach(cut.steps.indices, id: \.self) { n in
            let row = cut.steps[n]
            Button {
              session.select(n)
            } label: {
              VStack(alignment: .leading, spacing: 7) {
                HStack {
                  Text("\(n+1)").font(.caption.bold()).foregroundStyle(Color.muted)
                  Text(row.style.heading).fontWeight(.medium).lineLimit(1)
                  Spacer()
                }
                HStack(spacing: 8) {
                  Art(row.clip.asset, time: row.time, fitToGrid: true)
                    .frame(width: 60, height: 39).clipShape(RoundedRectangle(cornerRadius: 4))
                  Image(
                    systemName: row.needsPoint
                      ? "scope" : row.framed ? "checkmark.circle.fill" : "rectangle"
                  )
                  .foregroundStyle(
                    row.needsPoint ? .orange : row.framed ? Color.minty : Color.muted)
                  Text(row.framed ? (row.label.isEmpty ? "Detail" : row.label) : "Full screen")
                    .lineLimit(2).foregroundStyle(Color.muted).font(.caption)
                }
              }.padding(10).background(
                index == n ? Color.minty.opacity(0.12) : Color.tile,
                in: RoundedRectangle(cornerRadius: 9)
              )
              .overlay(RoundedRectangle(cornerRadius: 9).stroke(index == n ? Color.minty : .clear))
            }.buttonStyle(.plain)
          }
        }.padding(1)
      }
    }.padding(14)
  }
  var find: some View {
    VStack(alignment: .leading, spacing: 11) {
      Text("Control label").kicker()
      HStack {
        TextField(
          "Type a label, such as Export",
          text: Binding(
            get: { session.query },
            set: { text in
              session.query = String(text.prefix(100))
              session.cut.steps[index].label = session.query
              if !session.query.isEmpty {
                session.cut.steps[index].framed = true
                session.cut.steps[index].confirmed = false
              }
            })
        ).onSubmit { s.scanScreens(session, all: false) }
        Button("Find") { s.scanScreens(session, all: false) }
      }
      if let frame = session.result {
        HStack {
          Text(session.matches.count == 1 ? "1 match" : "\(session.matches.count) matches")
            .foregroundStyle(Color.muted)
          Spacer()
          Button("Show all") { session.query = "" }.disabled(session.query.isEmpty)
        }
        if session.matches.isEmpty {
          Text("Try a shorter label, a different frame or click the screen.").foregroundStyle(
            Color.muted)
        } else {
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 5) {
              ForEach(session.matches) { label in
                Button {
                  session.selectLabel(label)
                } label: {
                  HStack(spacing: 6) {
                    Image(systemName: "scope").foregroundStyle(Color.minty)
                    Text(label.text).lineLimit(2).multilineTextAlignment(.leading)
                    Spacer()
                    Text("\(Int(label.point.x*100)) · \(Int(label.point.y*100))").font(
                      .caption.monospacedDigit()
                    ).foregroundStyle(Color.muted)
                  }.padding(8).background(Color.tile, in: RoundedRectangle(cornerRadius: 6))
                }.buttonStyle(.plain)
              }
            }
          }.frame(height: min(single ? 295 : 127, CGFloat(session.matches.count) * 43))
        }
        Text("\(frame.labels.count) labels on this frame. Check the point before applying.").font(
          .caption
        ).foregroundStyle(Color.muted)
      } else {
        Text(
          "Enter a control name or select Find to read all labels. Only a single exact match is placed automatically."
        )
        .font(.callout).foregroundStyle(Color.muted)
      }
      if !single {
        Text("The director can suggest labels. For local scripts use one quoted label per line.")
          .font(.caption).foregroundStyle(Color.muted)
      }
    }
  }
  var settings: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("All shots").kicker()
      Picker("Pointer", selection: $session.cut.pointer) {
        ForEach(ScreenCut.Pointer.allCases) { Text($0.rawValue).tag($0) }
      }
      Toggle("Quiet taps on details", isOn: $session.cut.addClicks)
      if cut.hasSound { Toggle("Keep source audio", isOn: $session.cut.keepAudio) }
      Picker("Voice", selection: $session.cut.speech) {
        ForEach(ScreenCut.Speech.allCases) { Text($0.rawValue).tag($0) }
      }
      switch cut.speech {
      case .piper:
        Text(
          s.voiceOptions.piperReady
            ? URL(fileURLWithPath: s.voiceOptions.modelPath).lastPathComponent
            : "Choose the engine and model in Sound studio first."
        )
        .foregroundStyle(s.voiceOptions.piperReady ? Color.muted : .orange)
      case .mixed:
        Text(
          "Latin → Mac voice · Persian script → Piper. Check the configured language for each voice."
        ).foregroundStyle(Color.muted)
        if let i = cut.unclearLine {
          Text("Select a voice on shot \(i+1).").foregroundStyle(.orange)
        }
        if cut.needsPiper && !s.voiceOptions.piperReady {
          Text("Set up Piper in Sound studio.").foregroundStyle(.orange)
        }
      case .mac: Text(s.voiceOptions.macVoice).foregroundStyle(Color.muted)
      case .plan:
        Text("Choose a provider and render these lines later in Sound studio.").foregroundStyle(
          Color.muted)
      case .off: EmptyView()
      }
      if cut.speech.generates { Toggle("Extend stills to fit speech", isOn: $session.cut.stretch) }
      if cut.speech != .off {
        Text("Shot \(index+1) voice line").kicker()
        TextField("Leave silent", text: field.voice, axis: .vertical).lineLimit(2...5)
        if cut.speech == .mixed || cut.speech == .plan {
          Picker("This line", selection: field.speaker) {
            Text(
              cut.speech == .mixed
                ? "Auto · " + (step.resolvedSpeaker?.title ?? "Choose") : "Default"
            ).tag(LocalNarrator?.none)
            ForEach(LocalNarrator.allCases) { Text($0.title).tag(Optional($0)) }
          }
        }
        Button("Use this caption") { session.cut.steps[index].voice = step.clip.caption }
        if cut.hasSound && cut.keepAudio && cut.speech.generates {
          Text("Check for overlapping speech.").foregroundStyle(.orange)
        }
      }
      Text(
        "Use the standard timeline for other effects or music. Screen cut uses still framing and optional taps."
      ).font(.caption).foregroundStyle(Color.muted)
    }.font(.callout)
  }
}
