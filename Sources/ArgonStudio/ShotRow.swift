import SwiftUI
import UniformTypeIdentifiers

struct ShotRow: View {
  @EnvironmentObject var s: Studio
  let shot: ShotIdea
  let index: Int
  let compact: Bool
  var bound: Asset? { s.boardAsset(shot) }
  var expanded: Bool { s.focusedShot == shot.id }
  func field<T>(_ key: WritableKeyPath<ShotIdea, T>) -> Binding<T> {
    Binding(
      get: { shot[keyPath: key] },
      set: { v in
        guard let i = s.p.storyboard?.shots.firstIndex(where: { $0.id == shot.id }) else { return }
        s.p.storyboard?.shots[i][keyPath: key] = v
        if key == \ShotIdea.assetID { s.p.storyboard?.shots[i].inPoint = 0 }
        if key == \ShotIdea.keywords {
          s.choices[shot.id] = nil
          s.stockNotes[shot.id] = nil
        }
      })
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack(alignment: .top, spacing: 16) {
        VStack(alignment: .leading, spacing: 9) {
          Button {
            s.focusedShot = expanded ? nil : shot.id
          } label: {
            Art(bound ?? s.plateAsset(shot, index: index)).frame(
              width: compact ? 162 : 205, height: compact ? 101 : 119
            ).overlay(alignment: .topLeading) {
              Text(String(format: "%02d", index + 1)).font(.caption.monospaced().bold()).padding(6)
                .background(.black.opacity(0.75), in: Capsule()).padding(7)
            }.clipShape(RoundedRectangle(cornerRadius: 9))
          }.buttonStyle(.plain)
          Menu {
            Button("Choose file…") { s.importShot(shot.id) }
            ForEach(s.directorAssets) { a in Button(a.name) { s.attach(a, to: shot.id) } }
            if bound != nil {
              Divider()
              Button("Use reference still") { field(\.assetID).wrappedValue = nil }
            }
          } label: {
            Label(bound?.name ?? "Draft still", systemImage: bound == nil ? "photo" : "link")
              .lineLimit(1)
          }.frame(width: compact ? 162 : 205)
        }
        VStack(alignment: .leading, spacing: 11) {
          HStack {
            TextField("Shot", text: field(\.title)).font(.headline).textFieldStyle(.plain)
            TextField(
              "sec",
              value: Binding(
                get: { shot.seconds },
                set: { v in field(\.seconds).wrappedValue = max(0.25, min(600, v)) }),
              format: .number.precision(.fractionLength(0...2))
            ).frame(width: 57)
            Text("s").foregroundStyle(Color.muted)
            actions
          }
          TextField("Caption", text: field(\.caption), axis: .vertical).lineLimit(1...4)
            .textFieldStyle(.roundedBorder)
          HStack {
            TextField("Visual keywords", text: field(\.keywords)).textFieldStyle(.roundedBorder)
            Button {
              s.focusedShot = shot.id
              s.find([shot], auto: false)
            } label: {
              Label("Find", systemImage: "magnifyingglass")
            }.disabled(shot.keywords.isEmpty)
          }
          HStack {
            Button {
              s.focusedShot = expanded ? nil : shot.id
            } label: {
              HStack {
                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                Text("Look & sources")
              }
            }.buttonStyle(.plain).foregroundStyle(Color.minty)
            Spacer()
            Text(shot.camera + " · " + shot.transition).lineLimit(1).font(.caption).foregroundStyle(
              Color.muted)
          }
        }
      }
      if let note = s.stockNotes[shot.id] {
        Text(note).font(.callout).foregroundStyle(Color.muted).textSelection(.enabled)
      }
      if expanded {
        Divider()
        HStack {
          Picker("Grade", selection: field(\.grade)) { ForEach(grades, id: \.self) { Text($0) } }
          Picker("Move", selection: field(\.camera)) { ForEach(motions, id: \.self) { Text($0) } }
          Picker("Cut", selection: field(\.transition)) { ForEach(cuts, id: \.self) { Text($0) } }
        }
        if let video = bound, video.kind == "video" {
          let point = field(\.inPoint)
          HStack {
            Text("Source in · s").foregroundStyle(Color.muted)
            TextField(
              "In point",
              value: Binding(
                get: { point.wrappedValue ?? 0 },
                set: { point.wrappedValue = max(0, min(video.length - 0.05, $0)) }), format: .number
            ).frame(width: 73)
            Spacer()
            Text("\(number(max(0,video.length-(point.wrappedValue ?? 0)))) s available").font(
              .caption)
          }
        }
        let voice = field(\.voiceover)
        let fx = field(\.effect)
        TextField(
          "Voiceover · optional",
          text: Binding(
            get: { voice.wrappedValue ?? "" }, set: { voice.wrappedValue = String($0.prefix(4000)) }
          ), axis: .vertical
        ).lineLimit(1...4)
        HStack {
          TextField(
            "Sound effect · optional",
            text: Binding(
              get: { fx.wrappedValue ?? "" }, set: { fx.wrappedValue = String($0.prefix(450)) }))
          Menu("Choose effect") {
            Button("None") { fx.wrappedValue = nil }
            ForEach(Foley.names, id: \.self) { n in Button(n) { fx.wrappedValue = n } }
          }.fixedSize()
        }
        HStack {
          Button("Choose file…") { s.importShot(shot.id) }
          CaptureButton(shot: shot.id)
          Button("Prepare AI image") {
            s.replaceShot = false
            s.route(
              .fal, "Generate image", shot.title + " · " + shot.keywords + "\n" + s.p.direction)
            s.targetBoardShot = shot.id
          }
          Button("Prepare AI clip") {
            s.replaceShot = false
            s.route(
              .runway, "Generate video",
              shot.title + " · " + shot.camera + " · " + shot.keywords + "\n" + s.p.direction)
            s.targetBoardShot = shot.id
          }
          Spacer()
          if let file = bound, file.kind == "video",
            file.length - (shot.inPoint ?? 0) < shot.seconds
          {
            Text("Trim to \(number(max(0,file.length - (shot.inPoint ?? 0)))) s").font(.caption)
              .foregroundStyle(.orange)
          }
        }
        if let source = bound?.credit {
          Text(source.line).font(.caption).foregroundStyle(Color.muted).textSelection(.enabled)
        }
        if let hits = s.choices[shot.id], !hits.isEmpty {
          ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 12) {
              ForEach(hits) { clip in
                VideoMatch(clip: clip, shotID: shot.id).environmentObject(s)
              }
            }.padding(.bottom, 5)
          }
        }
      }
    }.card(17).overlay(
      RoundedRectangle(cornerRadius: 13).stroke(expanded ? Color.minty.opacity(0.65) : .clear))
  }
  var actions: some View {
    Menu {
      Button("Move earlier") { move(-1) }.disabled(index == 0)
      Button("Move later") { move(1) }.disabled(index + 1 >= (s.p.storyboard?.shots.count ?? 0))
      Button("Duplicate") {
        var next = shot
        next.id = UUID()
        s.p.storyboard?.shots.insert(next, at: index + 1)
      }
      Button("Remove", role: .destructive) {
        s.p.storyboard?.shots.removeAll { $0.id == shot.id }
        s.choices[shot.id] = nil
      }.disabled((s.p.storyboard?.shots.count ?? 0) <= 1)
    } label: {
      Image(systemName: "ellipsis")
    }.menuStyle(.borderlessButton).fixedSize()
  }
  func move(_ step: Int) {
    guard var board = s.p.storyboard, board.shots.indices.contains(index + step) else { return }
    board.shots.swapAt(index, index + step)
    s.p.storyboard = board
  }
}

struct VideoMatch: View {
  @EnvironmentObject var s: Studio
  var clip: StockShot
  var shotID: UUID
  @State var thumb: NSImage?
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      ZStack {
        Color.ink
        if let thumb {
          Image(nsImage: thumb).resizable().scaledToFit()
        } else {
          Image(systemName: "film").font(.title2).foregroundStyle(Color.muted)
        }
      }.frame(width: 190, height: 106).clipShape(RoundedRectangle(cornerRadius: 8))
      Text(clip.credit.title).lineLimit(2).font(.headline).frame(height: 35, alignment: .topLeading)
        .help(clip.credit.title)
      Text(clip.credit.author).font(.caption).lineLimit(1).help(clip.credit.author)
      Text(
        "\(clip.width)×\(clip.height) · \(clock(clip.duration)) · ~\(max(1,clip.approxBytes/1_000_000)) MB"
      ).font(.caption.monospacedDigit()).foregroundStyle(Color.muted)
      if let url = URL(string: clip.credit.source) {
        Link("Commons · \(clip.credit.license) ↗", destination: url).font(.callout)
      }
      Button {
        s.getStock(clip, for: shotID)
      } label: {
        Label("Use footage", systemImage: "arrow.down.circle")
      }.disabled(!s.stockPolicy.permits(clip.credit.license))
    }.frame(width: 190, alignment: .leading).padding(10).background(
      Color.tile, in: RoundedRectangle(cornerRadius: 10)
    ).task(id: clip.id) {
      guard let thumbURL = clip.thumbnail else { return }
      var req = URLRequest(url: thumbURL, timeoutInterval: 15)
      req.setValue(FootageSearch.agent, forHTTPHeaderField: "User-Agent")
      if let (bytes, resp) = try? await Client.secure.data(for: req), bytes.count < 4_000_000,
        resp.mimeType?.hasPrefix("image/") == true
      {
        thumb = NSImage(data: bytes)
      }
    }
  }
}
