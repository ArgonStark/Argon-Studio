import SwiftUI

struct InkBoardView: View {
  @ObservedObject var film: InkSession
  var playing: Bool
  var since: Date
  @State private var draft: InkStroke?
  var body: some View {
    let span = dimensions(film.book.ratio, 540)
    ZStack {
      if film.book.transparent, let ref = film.guide {
        Image(nsImage: ref).resizable().scaledToFit().allowsHitTesting(false)
      } else {
        Color(hex: film.book.transparent ? "282B32" : film.book.backdrop)
      }
      GeometryReader { g in
        SwiftUI.TimelineView(
          .animation(minimumInterval: 1 / Double(film.book.fps), paused: !playing)
        ) { frame in
          let count =
            Int(max(0, frame.date.timeIntervalSince(since)) * Double(film.book.fps))
            % max(1, film.book.frames)
          let index = playing ? film.book.index(at: count) : film.index
          Canvas { context, size in
            guard film.book.cels.indices.contains(index) else { return }
            context.withCGContext { c in
              let cel = film.book.cels[index]
              if !film.book.transparent {
                c.setFillColor(DrawingRecipe.color(film.book.backdrop))
                c.fill(CGRect(origin: .zero, size: size))
              }
              if !playing && film.onion && index > 0 {
                c.saveGState()
                c.setAlpha(0.24)
                film.book.paint(film.book.cels[index - 1], in: c, size: size, background: false)
                c.restoreGState()
              }
              film.book.paint(cel, in: c, size: size, background: false)
              if let draft { draft.paint(c, size: size) }
            }
          }.contentShape(Rectangle())
        }.gesture(
          DragGesture(minimumDistance: 0).onChanged { event in
            guard !playing, film.pendingPreset == nil else { return }
            let point = InkPoint(event.location.x / g.size.width, event.location.y / g.size.height)
            if var line = draft {
              if line.tool.brush {
                if line.points.count < 8192, let last = line.points.last,
                  hypot(last.x - point.x, last.y - point.y) > 0.001
                {
                  line.points.append(point)
                }
              } else {
                line.points = [line.points[0], point]
              }
              draft = line
            } else {
              draft = InkStroke(
                tool: film.tool, points: [point], color: film.color, width: film.width)
            }
          }.onEnded { event in
            defer { draft = nil }
            guard !playing else { return }
            let point = InkPoint(event.location.x / g.size.width, event.location.y / g.size.height)
            if let preset = film.pendingPreset {
              film.apply(preset, at: point)
              return
            }
            guard var line = draft, let start = line.points.first else { return }
            if !line.tool.brush && hypot(start.x - point.x, start.y - point.y) < 0.006 {
              let dx = start.x > 0.52 ? -0.16 : 0.16
              let dy = start.y > 0.52 ? -0.1 : 0.1
              line.points = [
                start, InkPoint(start.x + dx, start.y + (line.tool == .line ? 0 : dy)),
              ]
            }
            film.location = point
            film.updateCell { $0.strokes.append(line) }
            film.selected = line.id
          })
      }
    }.aspectRatio(CGFloat(span.0) / CGFloat(span.1), contentMode: .fit)
      .clipped().overlay(Rectangle().stroke(.white.opacity(0.15))).shadow(
        color: .black.opacity(0.4), radius: 10, y: 4)
  }
}

struct DrawingRoom: View {
  @EnvironmentObject var s: Studio
  @ObservedObject var session: InkSession
  @State private var playing = false
  @State private var since = Date()
  @State private var edge = 1080
  let palette = ["83F0C6", "3DA5FF", "C099FF", "FF8777", "FFCC60", "F8F9F9", "121316", "000000"]
  var book: DrawingRecipe { session.book }
  var replacing: Bool { book.transparent ? session.originLayer != nil : session.originShot != nil }
  var inkColor: Binding<Color> {
    Binding(
      get: { Color(hex: session.color) },
      set: { value in
        guard let c = NSColor(value).usingColorSpace(.sRGB) else { return }
        session.updateColor(
          String(
            format: "%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255),
            Int(c.blueComponent * 255)))
      })
  }
  var selected: InkStroke? { session.cell.strokes.first { $0.id == session.selected } }
  func pick(_ line: InkStroke) {
    session.selected = line.id
    session.color = line.color
    session.width = line.width
    session.tool = line.tool
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Button {
          s.page = 0
        } label: {
          Label("Editor", systemImage: "chevron.left")
        }.buttonStyle(ActionStyle())
        Text("Drawing").font(.title2.bold())
        TextField("Drawing name", text: $session.book.name).frame(maxWidth: 220)
        Button {
          session.undo(false)
        } label: {
          Image(systemName: "arrow.uturn.backward")
        }.disabled(session.undoList.isEmpty).help("Undo drawing change")
        Button {
          session.undo(true)
        } label: {
          Image(systemName: "arrow.uturn.forward")
        }.disabled(session.redoList.isEmpty).help("Redo drawing change")
        Spacer()
        Menu {
          Button("Open drawing…") {
            do { try session.readFile() } catch { s.error = error.localizedDescription }
          }
          Button("Save drawing…") {
            do { try session.saveFile() } catch { s.error = error.localizedDescription }
          }
          if replacing { Button("Add as a new copy") { s.commitDrawing(asCopy: true, edge: edge) } }
        } label: {
          Image(systemName: "ellipsis.circle")
        }.fixedSize()
        Picker("Quality", selection: $edge) {
          ForEach([540, 720, 1080, 1440, 2160], id: \.self) { Text("\($0)p").tag($0) }
        }.labelsHidden().frame(width: 84)
        Button {
          playing = false
          s.commitDrawing(asCopy: false, edge: edge)
        } label: {
          Text(replacing ? "Update drawing" : book.transparent ? "Add layer" : "Add shot")
        }.buttonStyle(ActionStyle(primary: true)).disabled(!book.valid || !book.visible)
      }.padding(.horizontal, 21).padding(.vertical, 12)
      Divider()
      HStack(spacing: 0) {
        tools.frame(width: 218).background(Color.panel)
        Divider()
        VStack(spacing: 0) {
          HStack {
            if let target = session.pendingPreset {
              Label("Click to place \(target.id.lowercased())", systemImage: "cursorarrow")
                .foregroundStyle(Color.minty)
              Spacer()
              Button("Cancel") { session.pendingPreset = nil }.buttonStyle(.plain)
            } else {
              Text("Cel \(session.index+1) of \(book.cels.count)").font(.headline)
              Spacer()
              Text("\(book.ratio)   ·   \(book.frames) frames   ·   \(number(book.seconds)) s")
                .foregroundStyle(Color.muted).monospacedDigit()
            }
          }.padding(.horizontal, 18).frame(height: 42)
          Color.clear.overlay {
            InkBoardView(film: session, playing: playing, since: since)
          }.padding(.horizontal, 22).padding(.bottom, 12)
          reel
        }.background(Color(hex: "0D0E11"))
        Divider()
        timing.frame(width: 248).background(Color.panel)
      }
    }.onChange(of: session.index) { _, _ in playing = false }
      .onDisappear { playing = false }
  }
  var tools: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Text("Tools").kicker()
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 49), spacing: 6)], spacing: 6) {
          ForEach(MarkTool.allCases) { option in
            Button {
              session.tool = option
              session.selected = nil
              session.pendingPreset = nil
              playing = false
            } label: {
              Image(systemName: option.symbol).font(.system(size: 16)).frame(maxWidth: .infinity)
                .frame(height: 21)
            }.buttonStyle(ActionStyle(active: session.tool == option)).help(option.id)
              .accessibilityLabel(option.id)
          }
        }
        HStack {
          Text(session.tool.id).font(.headline)
          Spacer()
          ColorPicker("Color", selection: inkColor, supportsOpacity: false).labelsHidden()
        }
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 7
        ) {
          ForEach(palette, id: \.self) { tone in
            Button {
              session.updateColor(tone)
            } label: {
              RoundedRectangle(cornerRadius: 6).fill(Color(hex: tone)).frame(height: 25)
                .overlay(
                  RoundedRectangle(cornerRadius: 6).strokeBorder(
                    .white.opacity(tone == session.color ? 1 : 0.15),
                    lineWidth: tone == session.color ? 2 : 1))
            }.buttonStyle(.plain).help("#" + tone)
          }
        }
        Text("Width · \(number(session.width*100))%").font(.caption.monospacedDigit())
          .foregroundStyle(Color.muted)
        Slider(
          value: $session.width, in: 0.002...0.08, step: 0.001,
          onEditingChanged: { active in
            if !active { session.updateStroke { $0.width = session.width } }
          })
        Divider()
        Text("Animated examples").kicker()
        ForEach(InkPreset.allCases) { example in
          Button {
            playing = false
            session.pendingPreset = example
          } label: {
            HStack {
              let value = DrawingRecipe.example(example, ratio: "16:9", fps: 24)
              if let image = value.image(value.cels.count / 2, width: 120, height: 68) {
                Image(decorative: image, scale: 2).resizable().frame(width: 48, height: 27)
                  .background(Color.ink).clipShape(RoundedRectangle(cornerRadius: 5))
              }
              Text(example.id).lineLimit(1)
              Spacer()
            }.foregroundStyle(session.pendingPreset == example ? Color.minty : .white)
          }.buttonStyle(.plain)
        }
        Text(
          "Select an example, then click the canvas. This replaces the drawing and can be undone."
        ).font(.caption).foregroundStyle(Color.muted)
      }.padding(16)
    }
  }
  var timing: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 13) {
        Text("Canvas").kicker()
        Picker("Output", selection: $session.book.transparent) {
          Text("Overlay").tag(true)
          Text("Shot").tag(false)
        }.labelsHidden().pickerStyle(.segmented)
        HStack {
          Picker("Ratio", selection: $session.book.ratio) {
            ForEach(ratios, id: \.self) { Text($0) }
          }
          Picker("Rate", selection: $session.book.fps) {
            ForEach(rates, id: \.self) { Text("\($0) fps").tag($0) }
          }
        }.labelsHidden()
        if book.transparent {
          HStack {
            Text("Start · sec")
            TextField("Start", value: $session.at, format: .number).frame(width: 92)
          }
          Button("Refresh guide at this cel") { s.refreshDrawingGuide() }.disabled(
            s.p.clips.isEmpty || !session.at.isFinite || session.at < 0)
          Text("Guide is a still from the underlying edit. Check timing in Live.").font(.caption)
            .foregroundStyle(Color.muted)
        } else {
          Button {
            session.change { $0.backdrop = session.color }
          } label: {
            HStack {
              Circle().fill(Color(hex: book.backdrop)).frame(width: 16, height: 16).overlay(
                Circle().stroke(.white.opacity(0.3)))
              Text("Use ink as background")
            }
          }
        }
        if book.containsBox {
          Text(
            "A solid box only covers the output picture. Check every frame and alternate size. Sources remain unchanged."
          ).font(.caption).foregroundStyle(.orange)
        }
        Divider()
        Text("Cel timing").kicker()
        Stepper(
          "Hold · \(session.cell.hold) frames",
          value: Binding(
            get: { session.cell.hold },
            set: { value in
              session.updateCell { $0.hold = value }
            }), in: 1...3600)
        Slider(
          value: Binding(
            get: { Double(min(session.cell.hold, 4 * book.fps)) },
            set: { value in
              if session.book.cels.indices.contains(session.index) {
                session.book.cels[session.index].hold = Int(value)
              }
            }), in: 1...Double(4 * book.fps), step: 1)
        Text(number(Double(session.cell.hold) / Double(book.fps)) + " seconds").font(.caption)
          .foregroundStyle(Color.muted)
        Toggle("Onion skin", isOn: $session.onion).toggleStyle(.checkbox).help(
          "Show the preceding cel faintly as a drawing guide")
        Divider()
        HStack {
          Text("Marks · \(session.cell.strokes.count)").kicker()
          Spacer()
          if !session.cell.strokes.isEmpty {
            Button("Clear") {
              session.updateCell { $0.strokes = [] }
              session.selected = nil
            }.buttonStyle(.plain)
          }
        }
        ForEach(Array(session.cell.strokes.reversed())) { mark in
          HStack {
            Button {
              pick(mark)
            } label: {
              HStack {
                Image(systemName: mark.tool.symbol).frame(width: 18).foregroundStyle(
                  Color(hex: mark.color))
                Text(mark.tool.id)
                Spacer()
                if selected?.id == mark.id {
                  Image(systemName: "checkmark").foregroundStyle(Color.minty)
                }
              }
            }
            Button {
              session.updateCell { $0.strokes.removeAll { $0.id == mark.id } }
            } label: {
              Image(systemName: "trash")
            }
          }.buttonStyle(.plain)
        }
        if selected != nil {
          Text("Move selected mark").font(.caption).foregroundStyle(Color.muted)
          HStack {
            ForEach(["left", "up", "down", "right"], id: \.self) { direction in
              Button {
                let x = direction == "left" ? -0.01 : direction == "right" ? 0.01 : 0
                let y = direction == "up" ? -0.01 : direction == "down" ? 0.01 : 0
                session.updateStroke { $0 = $0.shifted(x: x, y: y) }
              } label: {
                Image(systemName: "arrow." + direction)
              }
            }
          }
        }
      }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
    }
  }
  var reel: some View {
    VStack(spacing: 10) {
      Divider()
      HStack(spacing: 12) {
        Button {
          since = Date()
          playing.toggle()
        } label: {
          Image(systemName: playing ? "pause.fill" : "play.fill").foregroundStyle(Color.minty)
        }
        .help("Play drawing loop")
        Text("Cels").font(.headline)
        Spacer()
        Button("New") { session.add(copy: false) }
        Button("Duplicate") { session.add(copy: true) }
        Button {
          session.move(-1)
        } label: {
          Image(systemName: "arrow.left")
        }.disabled(session.index == 0).help("Earlier")
        Button {
          session.move(1)
        } label: {
          Image(systemName: "arrow.right")
        }.disabled(session.index + 1 == book.cels.count).help("Later")
        Button {
          let i = session.index
          session.change { $0.cels.remove(at: i) }
          session.selected = nil
        } label: {
          Image(systemName: "trash")
        }.disabled(book.cels.count == 1)
      }.padding(.horizontal, 16)
      ScrollViewReader { reader in
        ScrollView(.horizontal) {
          LazyHStack(spacing: 7) {
            ForEach(Array(book.cels.enumerated()), id: \.element.id) { n, item in
              Button {
                session.index = n
                session.selected = nil
                playing = false
              } label: {
                VStack(spacing: 4) {
                  if let pic = book.image(
                    n, width: dimensions(book.ratio, 96).0, height: dimensions(book.ratio, 96).1)
                  {
                    Image(decorative: pic, scale: 2).resizable().scaledToFit().frame(
                      width: 85, height: 48
                    ).background(Color.tile)
                      .overlay(
                        RoundedRectangle(cornerRadius: 4).strokeBorder(
                          session.index == n ? Color.minty : .clear, lineWidth: 2))
                  }
                  Text("\(n+1)  ·  \(item.hold) f").font(.caption.monospacedDigit())
                    .foregroundStyle(session.index == n ? Color.minty : Color.muted)
                }
              }.buttonStyle(.plain).id(item.id)
            }
          }.padding(.horizontal, 16)
        }.frame(height: 82)
          .onChange(of: session.index) { _, _ in reader.scrollTo(session.cell.id, anchor: .center) }
      }
    }.padding(.bottom, 8).background(Color.panel)
  }
}
