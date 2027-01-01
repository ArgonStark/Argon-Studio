import SwiftUI

private let sections = [
  ("Projects", "square.grid.2x2"), ("Assets", "photo.stack"), ("Delivery", "square.and.arrow.up"),
  ("Calendar", "calendar"),
  ("Templates", "rectangle.on.rectangle"),
  ("Brand kits", "swatchpalette"), ("Characters", "person.2"),
  ("Versions", "clock.arrow.circlepath"),
  ("Archive", "archivebox"),
]
struct WorkspaceView: View {
  @EnvironmentObject var s: Studio
  @State private var filter = ""
  @State private var compare: LibraryRecord?
  var matches: [LibraryRecord] {
    s.records.filter { r in
      if !filter.isEmpty && !(r.title + " " + r.label).localizedCaseInsensitiveContains(filter) {
        return false
      }
      if s.section == "Archive" { return r.archived }
      if r.archived { return false }
      switch s.section {
      case "Templates": return r.kind == .template || r.kind == .scene
      case "Brand kits": return r.kind == .brand
      case "Versions": return r.kind == .version && r.project == s.activeID
      default: return r.kind == .project
      }
    }
  }
  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 6) {
        Text("Workspace").font(.title2.bold()).padding(.bottom, 13)
        ForEach(sections, id: \.0) { section in
          Button {
            filter = ""
            compare = nil
            s.manage(section.0)
          } label: {
            HStack {
              Image(systemName: section.1).frame(width: 19)
              Text(section.0)
              Spacer()
            }.padding(.vertical, 3)
          }.buttonStyle(ActionStyle(active: s.section == section.0))
        }
        Spacer()
        Text("On this Mac").kicker()
        Label(
          s.dirty ? "Saving changes…" : "Saved locally",
          systemImage: s.dirty ? "clock" : "checkmark.circle"
        )
        .foregroundStyle(Color.minty).font(.callout)
        Text(
          "Original media stays in place. Make a portable folder to move a project to another computer."
        ).font(.caption).foregroundStyle(Color.muted)
        Button("Create portable folder…") { s.archive() }
      }.padding(21).frame(width: 216).background(Color.panel)
      Divider()
      ScrollView {
        VStack(alignment: .leading, spacing: 22) {
          HStack {
            Text(s.section).font(.system(size: 28, weight: .bold))
            Spacer()
            if !["Characters", "Calendar", "Delivery", "Assets"].contains(s.section) {
              TextField("Search", text: $filter).textFieldStyle(.roundedBorder).frame(width: 173)
            }
            actions
          }
          switch s.section {
          case "Assets": AssetShelf()
          case "Delivery": DeliveryRoom()
          case "Calendar": CalendarBoard()
          case "Characters": CharacterBoard()
          case "Brand kits": BrandBoard()
          case "Projects": Dashboard()
          case "Versions":
            Text(
              "Snapshots of \(s.p.name) · Restoring keeps your current provider access and spending record."
            ).foregroundStyle(Color.muted)
            if let compare { VersionDiff(item: compare) }
          case "Templates":
            Text(
              "Start a new project from a full timeline or append a saved shot and its graphic layers to this cut. Media links point to the originals."
            ).foregroundStyle(Color.muted)
          default: EmptyView()
          }
          if !["Characters", "Calendar", "Delivery", "Assets"].contains(s.section) {
            if s.section == "Brand kits" { Text("Saved kits").font(.title3.bold()) }
            if s.section == "Projects" { Text("Recent projects").font(.title3.bold()) }
            if matches.isEmpty {
              VStack(spacing: 12) {
                Image(systemName: "tray").font(.largeTitle).foregroundStyle(Color.muted)
                Text(filter.isEmpty ? "Nothing saved here yet." : "No matching entries.")
                  .foregroundStyle(Color.muted)
              }.frame(maxWidth: .infinity).padding(.vertical, 35).card()
            }
            LazyVGrid(
              columns: [GridItem(.adaptive(minimum: 242, maximum: 370), spacing: 17)],
              alignment: .leading, spacing: 17
            ) {
              ForEach(matches) { r in RecordCard(item: r, compare: $compare) }
            }
          }
        }.padding(28).frame(maxWidth: .infinity, alignment: .leading)
      }
    }
  }
  @ViewBuilder var actions: some View {
    switch s.section {
    case "Projects":
      Button("Open file…") { s.open() }.buttonStyle(ActionStyle())
      Button("New project") {
        s.new(Project())
        s.page = 4
      }.buttonStyle(ActionStyle(primary: true))
    case "Templates":
      Button("Save shot") { s.capture(.scene) }.buttonStyle(ActionStyle()).disabled(
        s.current == nil)
      Button("Save timeline") { s.capture(.template) }.buttonStyle(ActionStyle(primary: true))
    case "Brand kits":
      Button("Save kit") { s.capture(.brand) }.buttonStyle(ActionStyle(primary: true))
    case "Versions":
      Button("Save version") { s.capture(.version) }.buttonStyle(ActionStyle(primary: true))
    case "Characters":
      Button("New character") { s.p.cast.append(Persona(name: "New character")) }.buttonStyle(
        ActionStyle(primary: true))
    default: EmptyView()
    }
  }
}

struct Dashboard: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    HStack(alignment: .top, spacing: 25) {
      VStack(alignment: .leading, spacing: 13) {
        Text("Current project").kicker()
        TextField("Project name", text: $s.p.name).font(.title.bold()).textFieldStyle(.plain)
        Text(s.p.brief.isEmpty ? "Write your first prompt or import footage to begin." : s.p.brief)
          .foregroundStyle(Color.muted).lineLimit(2)
        HStack {
          Picker("Stage", selection: $s.p.phase.text("Idea")) {
            ForEach(phases, id: \.self) { Text($0) }
          }.frame(maxWidth: 196)
          Text("\(s.p.clips.count) shots  ·  \(clock(s.p.duration))  ·  \(s.p.ratio)")
            .foregroundStyle(Color.muted)
          Spacer()
        }
        HStack {
          Button("Create") { s.page = 4 }.buttonStyle(ActionStyle(primary: true))
          Button("Open editor") { s.page = 0 }.buttonStyle(ActionStyle())
          Button("Duplicate") { s.duplicateCurrent() }.buttonStyle(ActionStyle())
          Button("Details") { s.present("Project") }.buttonStyle(ActionStyle())
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
      Divider()
      VStack(alignment: .leading, spacing: 10) {
        Text("Production checklist").kicker()
        row("Brief", !s.p.brief.isEmpty || s.p.storyboard != nil)
        row("Picture edit", !s.p.clips.isEmpty)
        row("Captions", !s.p.visibleCaptions.isEmpty)
        row("Post copy", !s.p.post.isEmpty)
        Button("Review \(s.quality().count) preflight notes") {
          s.activeDepartment = "Quality"
          s.present("Desk")
        }.buttonStyle(.link)
      }.frame(width: 200, alignment: .leading)
    }.card(22)
  }
  func row(_ label: String, _ done: Bool) -> some View {
    Label(label, systemImage: done ? "checkmark.circle.fill" : "circle").foregroundStyle(
      done ? Color.minty : Color.muted)
  }
}
struct RecordCard: View {
  @EnvironmentObject var s: Studio
  let item: LibraryRecord
  @Binding var compare: LibraryRecord?
  var action: String {
    if item.archived { return "Unarchive" }
    switch item.kind {
    case .asset: return "Use asset"
    case .brand: return "Apply kit"
    case .scene: return "Append shot"
    case .template: return "Use template"
    case .version: return "Restore"
    case .project: return "Open"
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      ZStack(alignment: .topLeading) {
        if let asset = item.hero {
          Art(asset)
        } else {
          LinearGradient(
            colors: [Color(hex: "254942"), .ink], startPoint: .topLeading, endPoint: .bottomTrailing
          )
          Wordmark().padding(30)
        }
        Text(item.kind == .project ? item.phase : item.kind.rawValue.capitalized).font(
          .caption.bold()
        )
        .padding(.horizontal, 10).padding(.vertical, 6).background(
          .black.opacity(0.66), in: Capsule()
        ).padding(10)
      }.frame(height: 128).clipShape(RoundedRectangle(cornerRadius: 9))
      HStack {
        Text(item.id == s.activeID ? s.p.name : item.title).font(.headline).lineLimit(1)
        Spacer()
        if item.id == s.activeID {
          Image(systemName: "circle.fill").foregroundStyle(Color.minty).font(.caption)
        }
      }
      Text(item.modified.formatted(date: .abbreviated, time: .shortened)).font(.caption)
        .foregroundStyle(Color.muted)
      Text(
        item.kind == .brand
          ? item.label : "\(item.count) shots  ·  \(clock(item.duration))  ·  \(item.ratio)"
      )
      .lineLimit(1).font(.callout).foregroundStyle(Color.muted)
      HStack {
        Button(action) { if item.archived { s.setArchived(item) } else { s.use(item) } }
          .buttonStyle(ActionStyle())
        if item.kind == .version && !item.archived {
          Button("Compare") { compare = item }
        }
        Spacer()
        Menu {
          if !item.archived && item.kind != .brand {
            Button("Open as copy") { s.use(item, duplicate: true) }
          }
          Button(item.archived ? "Unarchive" : "Archive") { s.setArchived(item) }.disabled(
            item.id == s.activeID)
        } label: {
          Image(systemName: "ellipsis.circle").font(.title3)
        }.menuStyle(.borderlessButton).fixedSize()
      }
    }.card(13)
  }
}
struct VersionDiff: View {
  @EnvironmentObject var s: Studio
  let item: LibraryRecord
  @State private var previous: Project?
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(item.title + " compared with the active cut").font(.headline)
        Spacer()
        Button("Open as copy") { s.use(item, duplicate: true) }
      }
      if let previous {
        HStack(alignment: .top, spacing: 20) {
          column("Saved", previous)
          column("Current", s.p)
        }
        let ids = Dictionary(uniqueKeysWithValues: previous.clips.map { ($0.id, $0) })
        let count = s.p.clips.filter { ids[$0.id] != $0 }.count
        let removed = Set(ids.keys).subtracting(s.p.clips.map(\.id)).count
        Text(
          "\(count) new or changed shots · \(removed) removed · \(number(s.p.duration-previous.duration)) seconds difference"
        )
      }
    }.card().task(id: item.id) {
      do { previous = try s.store.read(item.id) } catch { s.error = error.localizedDescription }
    }
  }
  func column(_ title: String, _ q: Project) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("\(title) · \(q.clips.count) shots · \(q.ratio) · \(clock(q.duration))").kicker()
      if let hero = q.clips.first {
        Art(hero.asset).frame(height: 116).clipShape(RoundedRectangle(cornerRadius: 9))
      }
      Text(q.script).lineLimit(4).foregroundStyle(Color.muted)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
