import SwiftUI
import UniformTypeIdentifiers

@MainActor func copyText(_ text: String) {
  NSPasteboard.general.clearContents()
  NSPasteboard.general.setString(text, forType: .string)
}
extension Studio {
  var trackSuggestion: String {
    TrackRecord.suggestMood(
      [p.direction, p.brief, p.name].joined(separator: " "),
      average: p.duration / Double(max(1, p.clips.count)))
  }
  var visibleTracks: [TrackRecord] {
    var rows = tracks
    switch trackTab {
    case "Shortlist": rows = p.shortlist ?? []
    case "Iranian artists": rows = rows.filter { $0.region == "Iran · artist origin" }
    case "Social": rows = rows.filter { TrackRecord.platforms.contains($0.platform) }
    case "Reviewed": rows = rows.filter { !$0.id.hasPrefix("pick-") }
    case "Inbox": rows = trackReview
    default: rows = rows.filter { $0.platform == trackTab }
    }
    return rows.filter {
      (trackMood == TrackRecord.moods[0] || $0.mood == trackMood)
        && (trackSearch.isEmpty || $0.matches(trackSearch))
    }
  }
  func trackFilter(_ name: String) {
    trackTab = name
    trackSearch = ""
    trackMood = TrackRecord.moods[0]
    trackID = visibleTracks.first?.id ?? ""
  }
  func isSaved(_ record: TrackRecord) -> Bool {
    p.shortlist?.contains { $0.identity == record.identity } ?? false
  }
  func star(_ record: TrackRecord) {
    var rows = p.shortlist ?? []
    if isSaved(record) {
      rows.removeAll { $0.identity == record.identity }
    } else {
      rows.append(record)
    }
    p.shortlist = rows
  }
  func bindAudio(_ record: TrackRecord, file: URL? = nil, existing: Asset? = nil) {
    var choice = file ?? existing?.url
    if choice == nil {
      let picker = NSOpenPanel()
      picker.allowedContentTypes = [.audio]
      picker.message = "Choose your authorized copy of \(record.label)."
      guard picker.runModal() == .OK else { return }
      choice = picker.url
    }
    guard let url = choice, url.isFileURL else { return }
    startJob("Reading \(record.label) locally") { r in
      let fresh = try await Task.detached { try r.probe(url) }.value
      guard fresh.kind == "audio" else { throw Failure("Choose an audio file for this song.") }
      let asset = self.p.media.first { $0.path == fresh.path && $0.kind == "audio" } ?? fresh
      var sound = Sound(asset: asset, role: "Music", gain: 0.23, recording: record)
      if let (peaks, beats, bpm) = try? await Task.detached(operation: { try r.analyze(asset) })
        .value
      {
        sound.peaks = peaks
        sound.beats = beats
        sound.bpm = bpm
      }
      try Task.checkCancellation()
      var project = self.p
      if !project.media.contains(where: { $0.id == asset.id }) { project.media.append(asset) }
      if let i = project.sounds.firstIndex(where: {
        $0.asset.id == asset.id && $0.role == "Music" && $0.recording == nil
      }) {
        // Linking a title should preserve the track identity, fades, mix and usage notes.
        project.sounds[i].recording = record
        if !sound.peaks.isEmpty {
          project.sounds[i].beats = sound.beats
          project.sounds[i].bpm = sound.bpm
          project.sounds[i].peaks = sound.peaks
        }
      } else {
        project.sounds.append(sound)
      }
      if !self.isSaved(record) { project.shortlist = (project.shortlist ?? []) + [record] }
      self.p = project
      self.mediaTab = 1
      self.hideInspector = false
      self.inspector = 2
      self.status = "\(record.label) · Audio linked to timeline"
    }
  }
  func saveTracks(_ rows: [TrackRecord]) {
    do {
      let next = TrackRecord.merge(rows, into: tracks)
      if !test {
        try makeDir(support)
        try write(next.filter { !$0.id.hasPrefix("pick-") }, to: TrackRecord.archive)
      }
      let count = next.count - tracks.count
      tracks = next
      trackReview.removeAll { r in rows.contains(where: { $0.id == r.id }) }
      trackFilter(trackReview.isEmpty ? "Reviewed" : "Inbox")
      status = "\(count) new song observations saved locally"
    } catch { self.error = error.localizedDescription }
  }
  func trackFile(_ rows: [TrackRecord], json: Bool) {
    let pick = NSSavePanel()
    pick.nameFieldStringValue = "Argon Studio - \(trackTab).\(json ? "json":"csv")"
    pick.allowedContentTypes = [json ? .json : .commaSeparatedText]
    guard pick.runModal() == .OK, let url = pick.url else { return }
    do {
      if json {
        try write(rows, to: url)
      } else {
        try TrackRecord.csv(rows).write(to: url, atomically: true, encoding: .utf8)
      }
      status = "Exported \(rows.count) observations"
    } catch { self.error = error.localizedDescription }
  }
  func loadTrackFile() {
    let pick = NSOpenPanel()
    pick.allowedContentTypes = [.json]
    guard pick.runModal() == .OK, let url = pick.url else { return }
    do {
      let rows = try TrackRecord.read(url)
      trackReview = TrackRecord.merge(rows, into: trackReview)
      trackFilter("Inbox")
    } catch { self.error = error.localizedDescription }
  }
  func researchTracks() {
    let a = Provider.codexCLI
    guard keys.contains(a.id), p.allowed.contains(a.id) else {
      page = 2
      providerChoice = .codexCLI
      status = "Enable Codex for this project, then return to Songs"
      return
    }
    let input = TrackRecord.researchPrompt(
      platform: trackTab,
      region: trackTab == "Iranian artists" && trackRegion.isEmpty
        ? "Persian language, Iranian artists. Do not assume audience location" : trackRegion)
    let model = config(a).model
    let ask = NSAlert()
    ask.messageText = "Check recent charts with Codex?"
    ask.informativeText =
      "This sends your region and social platform request to Codex with web search enabled. No project media will be sent. Review the links before saving any results. Account limits may apply."
    ask.addButton(withTitle: "Search the web")
    ask.addButton(withTitle: "Cancel")
    guard ask.runModal() == .alertFirstButtonReturn else { return }
    startJob("Checking recent social charts") { runner in
      let reply = try await Task.detached {
        try runner.appServer(.turn, prompt: input, model: model, research: true) { msg in
          Task { @MainActor in self.log(msg) }
        }.reply
      }.value
      self.history.add("Track research · " + TrackRecord.today, input, reply)
      let findings = try TrackRecord.parseResearch(reply)
      guard !findings.isEmpty else {
        throw Failure(
          "No recent chart entries with usable dates and report links. The response is in History.")
      }
      self.trackReview = TrackRecord.merge(findings, into: self.trackReview)
      self.trackFilter("Inbox")
      self.status = "Check the chart links before adding these suggestions."
    }
  }
}

struct Vinyl: View {
  let track: TrackRecord
  var large = false
  var body: some View {
    let colors = ["85eacd", "a7c7ff", "ff9466", "c4a2ff", "ffe1b0", "f5a1c8"]
    let ink = Color(hex: colors[TrackRecord.moods.firstIndex(of: track.mood ?? "") ?? 0])
    let rotation = Double(track.label.utf8.reduce(0) { $0 + Int($1) } % 60) - 30
    ZStack {
      LinearGradient(
        colors: [ink, ink.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing)
      GeometryReader { g in
        let d = g.size.height * 1.53
        ZStack {
          Circle().fill(
            AngularGradient(
              colors: [.black, .black.opacity(0.67), .black, .black, .black.opacity(0.8), .black],
              center: .center))
          ForEach(0..<(large ? 22 : 6), id: \.self) { i in
            Circle().stroke(.white.opacity(0.12), lineWidth: 0.6).padding(
              d * (0.03 + Double(i) * (large ? 0.013 : 0.046)))
          }
          Circle().fill(ink).padding(d * 0.33)
          Circle().fill(Color.ink).padding(d * 0.473)
        }.frame(width: d, height: d).rotationEffect(.degrees(rotation)).position(
          x: g.size.width * 0.68, y: g.size.height * 0.61)
      }
      if large {
        VStack {
          HStack {
            Text("A").font(.system(size: 31, weight: .black, design: .rounded))
            Spacer()
          }
          Spacer()
          HStack {
            Image(systemName: "music.note").font(.title2)
            Spacer()
          }
        }.padding(15).foregroundStyle(Color.black)
      }
    }.clipShape(RoundedRectangle(cornerRadius: large ? 16 : 7)).accessibilityHidden(true)
  }
}

struct SongsView: View {
  @EnvironmentObject var s: Studio
  @State var add = false
  var body: some View {
    let rows = s.visibleTracks
    let record = rows.first(where: { $0.id == s.trackID }) ?? rows.first
    HStack(spacing: 0) {
      sidebar
      VStack(alignment: .leading, spacing: 15) {
        HStack {
          Text("Trending songs").font(.system(size: 27, weight: .bold))
          Spacer()
          Button {
            add = true
          } label: {
            Label("Add song", systemImage: "plus")
          }
          Menu {
            Button("Copy names and artists") {
              copyText(TrackRecord.unique(rows).map(\.label).joined(separator: "\n"))
              s.status = "Copied \(TrackRecord.unique(rows).count) names and artists"
            }.disabled(rows.isEmpty)
            Button("Export CSV…") { s.trackFile(rows, json: false) }.disabled(rows.isEmpty)
            Button("Export JSON…") { s.trackFile(rows, json: true) }.disabled(rows.isEmpty)
            Divider()
            Button("Import song list…") { s.loadTrackFile() }
          } label: {
            Image(systemName: "ellipsis.circle").font(.title2)
          }.menuStyle(.borderlessButton).fixedSize()
        }
        HStack {
          TextField("Song, artist, country or date", text: $s.trackSearch).textFieldStyle(
            .roundedBorder)
          Picker("Edit", selection: $s.trackMood) {
            ForEach(TrackRecord.moods, id: \.self) { Text($0) }
          }.labelsHidden().frame(width: 121)
        }
        if s.trackTab == "Inbox" {
          HStack {
            Text("Check each report before keeping it.").foregroundStyle(.orange)
            Spacer()
            Button("Save visible") { s.saveTracks(rows) }.disabled(rows.isEmpty)
          }
        } else if s.trackTab == "Iranian artists" {
          Text("Usage totals by artist origin. Audience location and growth are unknown.")
            .foregroundStyle(
              .orange)
        } else {
          Text(
            "\(TrackRecord.unique(rows).count) songs  ·  \(rows.count) reports  ·  See dates for each source"
          ).foregroundStyle(Color.muted).font(.callout)
        }
        if rows.isEmpty {
          Spacer()
          ContentUnavailableView(
            "No songs here yet", systemImage: "music.note.list",
            description: Text("Clear the filters, browse Social or add a new observation."))
          Spacer()
        } else {
          ScrollView {
            LazyVStack(spacing: 4) {
              ForEach(rows) { r in
                songRow(r, selected: record?.id == r.id)
              }
            }
          }
        }
      }.padding(22).frame(maxWidth: .infinity)
      ScrollView {
        if let record { detail(record) }
      }.frame(width: 302).background(Color.panel)
    }.sheet(isPresented: $add) { SongForm().environmentObject(s) }
  }
  var sidebar: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 9) {
        Text("Song finder").font(.title3.bold()).padding(.bottom, 9)
        Text("Reports").kicker()
        ForEach(
          ["Social"] + TrackRecord.platforms + [
            "Iranian artists", "Shortlist", "Reviewed", "Inbox",
          ], id: \.self
        ) { name in
          Button {
            s.trackFilter(name)
          } label: {
            HStack {
              Image(systemName: symbol(name)).frame(width: 17)
              Text(name == "Social" ? "All social" : name).lineLimit(1).minimumScaleFactor(0.85)
              Spacer(minLength: 0)
              if name == "Shortlist" { Text("\(s.p.shortlist?.count ?? 0)") }
              if name == "Inbox" { Text("\(s.trackReview.count)") }
            }
          }.buttonStyle(ActionStyle(active: name == s.trackTab))
        }
        Divider().padding(.vertical, 7)
        Text("For this project").kicker()
        Button {
          s.trackFilter("Social")
          s.trackMood = s.trackSuggestion
        } label: {
          HStack {
            Image(systemName: "wand.and.stars")
            Text(s.trackSuggestion)
            Spacer()
          }
        }.buttonStyle(ActionStyle())
        Text("An edit suggestion based on your brief and cut pace.").font(.caption).foregroundStyle(
          Color.muted)
        Divider().padding(.vertical, 7)
        Text("New reports").kicker()
        TextField("Region or language", text: $s.trackRegion)
        Button {
          s.researchTracks()
        } label: {
          Label("Search with Codex", systemImage: "globe")
        }.buttonStyle(ActionStyle(primary: true))
        Text("Check the last 7 days. Suggestions go to Inbox for review.").font(.caption)
          .foregroundStyle(Color.muted)
      }.padding(18)
    }.frame(width: 213).background(Color.panel)
  }
  func symbol(_ name: String) -> String {
    switch name {
    case "Shortlist": return "heart"
    case "Reviewed": return "checkmark.circle"
    case "Inbox": return "tray"
    case "Social": return "chart.line.uptrend.xyaxis"
    case "Iranian artists": return "waveform"
    default: return "music.note"
    }
  }
  func songRow(_ r: TrackRecord, selected: Bool) -> some View {
    HStack(spacing: 10) {
      Button {
        s.trackID = r.id
      } label: {
        HStack(spacing: 12) {
          Vinyl(track: r).frame(width: 45, height: 45)
          VStack(alignment: .leading, spacing: 4) {
            Text(r.title).font(.headline)
            Text(r.artist).font(.callout).foregroundStyle(Color.muted)
          }.lineLimit(1)
          Spacer(minLength: 5)
          VStack(alignment: .trailing, spacing: 4) {
            Text(r.platform)
            Text(r.observed).foregroundStyle(Color.muted).monospacedDigit()
          }.lineLimit(1).font(.caption)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain)
      Button {
        s.star(r)
      } label: {
        Image(systemName: s.isSaved(r) ? "heart.fill" : "heart").foregroundStyle(
          s.isSaved(r) ? Color.minty : Color.muted)
      }.buttonStyle(.plain).help("Toggle project shortlist")
    }.padding(11).background(
      selected ? Color(hex: "233b36") : Color.panel, in: RoundedRectangle(cornerRadius: 10)
    )
    .contextMenu {
      Button("Copy song and artist") { copyText(r.label) }
      Button("Link audio…") { s.bindAudio(r) }
    }
  }
  func detail(_ r: TrackRecord) -> some View {
    VStack(alignment: .leading, spacing: 13) {
      Vinyl(track: r, large: true).frame(height: 151)
      Text(r.title).font(.title.bold()).textSelection(.enabled)
      Text(r.artist).font(.title3).foregroundStyle(Color.muted).textSelection(.enabled)
      Button {
        copyText(r.label)
        s.status = "Song and artist copied"
      } label: {
        Label("Copy name and artist", systemImage: "doc.on.doc").frame(maxWidth: .infinity)
      }.buttonStyle(ActionStyle(primary: true))
      HStack {
        Text(r.platform).font(.headline)
        Spacer()
        Text(r.observed).font(.caption.monospacedDigit())
      }
      Text(r.region).foregroundStyle(Color.muted)
      Text(r.note).font(.callout).foregroundStyle(Color.muted)
      if let url = r.report { Link("View source ↗", destination: url) }
      if let mood = r.mood {
        Text("Edit idea · \(mood)").font(.caption.bold()).foregroundStyle(Color.minty)
      }
      if s.trackTab == "Inbox" {
        HStack {
          Button("Keep") { s.saveTracks([r]) }
          Button("Dismiss") { s.trackReview.removeAll { $0.id == r.id } }
        }
      }
      Divider()
      Text("Your audio").kicker()
      if let sound = s.p.sounds.first(where: { $0.recording?.identity == r.identity }) {
        Label(sound.asset.name, systemImage: "link").lineLimit(1)
        if !sound.peaks.isEmpty { Wave(sound: sound).frame(height: 42) }
        Button("Open in mixer") {
          s.page = 0
          s.hideInspector = false
          s.inspector = 2
        }
      } else {
        Text("Only the name and artist are listed. Attach a file you can use in this project.")
          .font(.callout).foregroundStyle(Color.muted)
        Button {
          s.bindAudio(r)
        } label: {
          Label("Link audio file…", systemImage: "waveform.badge.plus").frame(maxWidth: .infinity)
        }.buttonStyle(ActionStyle())
        let existing = s.p.media.filter { $0.kind == "audio" }
        if !existing.isEmpty {
          Menu("From project media") {
            ForEach(existing) { a in Button(a.name) { s.bindAudio(r, existing: a) } }
          }
        }
      }
    }.padding(21).frame(maxWidth: .infinity, alignment: .leading)
      .dropDestination(for: URL.self) { urls, _ in
        guard let url = urls.first, url.isFileURL else { return false }
        s.bindAudio(r, file: url)
        return true
      }
  }
}
struct SongForm: View {
  @EnvironmentObject var s: Studio
  @Environment(\.dismiss) var dismiss
  @State var item = TrackRecord(
    title: "", artist: "", platform: "Instagram Reels", region: "Worldwide",
    observed: TrackRecord.today, source: "", note: "Added by you")
  @State var mood = "Any edit"
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Add a song").font(.title.bold())
      Grid(alignment: .leading, verticalSpacing: 12) {
        GridRow {
          Text("Song")
          TextField("Title", text: $item.title)
        }
        GridRow {
          Text("Artist")
          TextField("Artist or group", text: $item.artist)
        }
        GridRow {
          Text("Platform")
          TextField("Platform", text: $item.platform)
        }
        GridRow {
          Text("Region")
          TextField("Country or language", text: $item.region)
        }
        GridRow {
          Text("Date")
          TextField("Report date", text: $item.observed)
        }
        GridRow {
          Text("Report")
          TextField("Optional HTTPS chart URL", text: $item.source)
        }
        GridRow {
          Text("Notes")
          TextField("Why it fits", text: $item.note)
        }
        GridRow {
          Text("Edit idea")
          Picker("", selection: $mood) { ForEach(TrackRecord.moods, id: \.self) { Text($0) } }
            .labelsHidden()
        }
      }
      HStack {
        Spacer()
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Add") {
          item.mood = mood == "Any edit" ? nil : mood
          s.saveTracks([item])
          dismiss()
        }.disabled(!item.valid).keyboardShortcut(.defaultAction)
      }
    }.padding(25).frame(width: 470)
  }
}
