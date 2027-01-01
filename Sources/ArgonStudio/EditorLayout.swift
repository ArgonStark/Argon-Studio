import SwiftUI

struct EditingLayout: Codable, Equatable, Identifiable {
  var name = "Edit"
  var reverse = false
  var timelineFirst = false
  var mediaWidth = 250.0
  var inspectorWidth = 350.0
  var timelineShare = 0.34
  var zoom = 1.0
  var hideMedia = false
  var hideInspector = false
  var tab = 1
  var id: String { name }
  var valid: Bool {
    (1...50).contains(name.count) && (205...420).contains(mediaWidth)
      && (312...540).contains(inspectorWidth)
      && (0.24...0.60).contains(timelineShare) && (1...32).contains(zoom) && (0...3).contains(tab)
  }
  static let defaults = [
    EditingLayout(),
    EditingLayout(name: "Director", reverse: true, inspectorWidth: 420, hideMedia: true, tab: 0),
    EditingLayout(
      name: "Sound", timelineFirst: true, inspectorWidth: 410, timelineShare: 0.44, zoom: 1.6,
      hideMedia: true, tab: 2),
    EditingLayout(
      name: "Graphics", mediaWidth: 225, inspectorWidth: 390, timelineShare: 0.31, tab: 3),
    EditingLayout(name: "Review", timelineShare: 0.25, hideMedia: true, hideInspector: true),
  ]
  func sizes(_ width: CGFloat, height: CGFloat, mediaHidden: Bool, inspectorHidden: Bool) -> (
    media: CGFloat, inspector: CGFloat, track: CGFloat
  ) {
    let free = max(0, width - 458)
    let panel = inspectorHidden ? 0 : min(inspectorWidth, max(312, free - (mediaHidden ? 0 : 205)))
    let media = mediaHidden ? 0 : min(mediaWidth, max(205, free - panel))
    let track = max(182, min(height - 305, height * timelineShare))
    return (media, panel, track)
  }
}

extension Studio {
  func applyLayout(_ layout: EditingLayout) {
    guard layout.valid else { return }
    workspaceLayout = layout
    hideMedia = layout.hideMedia
    hideInspector = layout.hideInspector
    inspector = layout.tab
    status = "Workspace · " + layout.name
  }
  func loadLayouts() {
    if test { return }
    if let data = UserDefaults.standard.data(forKey: "studio.layouts"),
      let decoded = try? JSONDecoder().decode([EditingLayout].self, from: data)
    {
      var seen = Set(EditingLayout.defaults.map(\.name))
      customLayouts = decoded.filter { $0.valid && seen.insert($0.name).inserted }
    }
    if let name = UserDefaults.standard.string(forKey: "studio.defaultLayout"),
      let selected = (EditingLayout.defaults + customLayouts).first(where: { $0.name == name })
    {
      applyLayout(selected)
    }
  }
  func saveLayout(_ name: String, asDefault: Bool) {
    var next = workspaceLayout
    next.tab = inspector
    next.hideMedia = hideMedia
    next.hideInspector = hideInspector
    next.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard next.valid, !EditingLayout.defaults.contains(where: { $0.name == next.name }) else {
      error = "Choose a new layout name of 1–50 characters."
      return
    }
    customLayouts.removeAll { $0.name == next.name }
    customLayouts.append(next)
    if !test, let data = try? JSONEncoder().encode(customLayouts) {
      UserDefaults.standard.set(data, forKey: "studio.layouts")
      if asDefault { UserDefaults.standard.set(next.name, forKey: "studio.defaultLayout") }
    }
    workspaceLayout = next
    status = "Saved workspace · " + next.name
  }
  func removeLayout(_ name: String) {
    customLayouts.removeAll { $0.name == name }
    if !test, let data = try? JSONEncoder().encode(customLayouts) {
      UserDefaults.standard.set(data, forKey: "studio.layouts")
      if UserDefaults.standard.string(forKey: "studio.defaultLayout") == name {
        UserDefaults.standard.removeObject(forKey: "studio.defaultLayout")
      }
    }
  }
}

struct EditingLayoutMenu: View {
  @EnvironmentObject var s: Studio
  @State private var showing = false
  @State private var name = ""
  @State private var launch = false
  var body: some View {
    Button {
      showing = true
    } label: {
      Image(systemName: "rectangle.3.group")
    }.help("Arrange panels and save a workspace").accessibilityLabel("Workspace layouts")
      .popover(isPresented: $showing, arrowEdge: .bottom) {
        VStack(alignment: .leading, spacing: 12) {
          HStack {
            Text("Workspace").font(.title3.bold())
            Spacer()
            Button("Done") { showing = false }
          }
          HStack(spacing: 6) {
            ForEach(EditingLayout.defaults) { preset in
              Button(preset.name) {
                s.applyLayout(preset)
                name = ""
              }
            }
          }.controlSize(.small)
          HStack {
            Toggle("Media", isOn: Binding(get: { !s.hideMedia }, set: { s.hideMedia = !$0 }))
            Toggle(
              "Inspector", isOn: Binding(get: { !s.hideInspector }, set: { s.hideInspector = !$0 }))
          }
          Toggle("Swap side panels", isOn: $s.workspaceLayout.reverse)
          Toggle("Move timeline above viewer", isOn: $s.workspaceLayout.timelineFirst)
          Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
            GridRow {
              Text("Media width")
              Slider(value: $s.workspaceLayout.mediaWidth, in: 205...420, step: 5).disabled(
                s.hideMedia)
            }
            GridRow {
              Text("Inspector width")
              Slider(value: $s.workspaceLayout.inspectorWidth, in: 312...540, step: 4).disabled(
                s.hideInspector)
            }
            GridRow {
              Text("Timeline height")
              Slider(value: $s.workspaceLayout.timelineShare, in: 0.24...0.60, step: 0.01)
            }
          }
          Text("Panel sizes adapt to the window.").font(.caption).foregroundStyle(Color.muted)
          Divider()
          if !s.customLayouts.isEmpty {
            HStack {
              Menu("Saved workspaces") {
                ForEach(s.customLayouts) { item in
                  Button(item.name) {
                    s.applyLayout(item)
                    name = item.name
                  }
                }
              }
              if s.customLayouts.contains(where: { $0.name == name }) {
                Button("Remove") {
                  s.removeLayout(name)
                  name = ""
                }
              }
            }
          }
          TextField("Layout name", text: $name)
          HStack {
            Toggle("Open on launch", isOn: $launch)
            Spacer()
            Button(s.customLayouts.contains(where: { $0.name == name }) ? "Update" : "Save layout")
            {
              s.saveLayout(name, asDefault: launch)
            }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          }
        }.toggleStyle(.checkbox).padding(18).frame(width: 372)
      }
  }
}
