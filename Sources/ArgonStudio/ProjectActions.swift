import SwiftUI

extension Studio {
  func scheduleSave() {
    dirty = true
    backupTask?.cancel()
    backupTask = Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: 220_000_000)
      guard !Task.isCancelled, let self else { return }
      do { try self.flush() } catch {
        self.status = "Auto-save pending · " + error.localizedDescription
      }
    }
  }
  func flush() throws {
    backupTask?.cancel()
    backupTask = nil
    try store.write(p, id: activeID, active: true)
    dirty = false
  }
  func manage(_ target: String = "Projects") {
    do {
      if dirty || records.isEmpty { try flush() }
      records = try store.list()
      section = target
      page = 6
    } catch { self.error = error.localizedDescription }
  }
  func titlePrompt(_ title: String, _ name: String) -> String? {
    let dialog = NSAlert()
    dialog.messageText = title
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 28))
    field.stringValue = name
    dialog.accessoryView = field
    dialog.addButton(withTitle: "Save")
    dialog.addButton(withTitle: "Cancel")
    dialog.window.initialFirstResponder = field
    guard dialog.runModal() == .alertFirstButtonReturn else { return nil }
    let value = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    return value.isEmpty ? nil : value
  }
  func capture(_ kind: RecordType) {
    do {
      var payload = p
      let title: String
      switch kind {
      case .asset: return
      case .brand:
        payload = p.asKit
        title = "Save a brand kit"
      case .scene:
        payload = try p.component(selection)
        title = "Save the selected shot and its graphics"
      case .template:
        payload = p.copyForReuse(title: p.name)
        title = "Save a reusable timeline"
      case .version: title = "Save this version"
      case .project: title = "Duplicate this project"
      }
      guard let label = titlePrompt(title, payload.name) else { return }
      if kind != .version { payload.name = label }
      if kind == .brand { payload.brandName = label }
      try store.write(
        payload, id: UUID(), kind: kind, title: label, owner: kind == .version ? activeID : nil)
      records = try store.list()
      status = "Saved locally · " + label
    } catch { self.error = error.localizedDescription }
  }
  func setArchived(_ record: LibraryRecord) {
    do {
      guard record.id != activeID else {
        throw Failure("Switch to another project before archiving the active one.")
      }
      try store.archive(record.id, !record.archived)
      records = try store.list()
      status = record.archived ? "Restored from archive" : "Archived · Media files stay in place"
    } catch { self.error = error.localizedDescription }
  }
  func use(_ record: LibraryRecord, duplicate: Bool = false) {
    do {
      let project = try store.read(record.id)
      if duplicate || record.kind == .template {
        let prefix = record.kind == .template ? "New · " : "Copy · "
        new(project.copyForReuse(title: prefix + record.title))
        page = project.clips.isEmpty ? 4 : 0
        return
      }
      switch record.kind {
      case .asset:
        try p.insertSaved(project)
        status = "Added " + record.title + " to " + p.name
      case .brand:
        try store.write(
          p, id: UUID(), kind: .version, title: "Before brand kit · " + record.title,
          owner: activeID)
        p.applyKit(project)
        status = "Applied " + record.title + " · previous version saved"
        section = "Brand kits"
      case .scene:
        var q = p
        q.appendComponent(project)
        p = try q.checked()
        choose(p.clips.count - 1)
        page = 0
        status = "Added reusable scene"
      case .version:
        guard record.project == activeID else {
          throw Failure("Open the original project to restore this version.")
        }
        try store.write(
          p, id: UUID(), kind: .version, title: "Before restore · " + p.name, owner: activeID)
        var restored = project
        restored.charges = p.charges
        restored.allowed = p.allowed
        restored.budget = p.budget
        p = restored
        choose(0)
        page = 0
        status = "Restored · " + record.title
      case .template:
        return
      case .project:
        if record.id != activeID { new(project, id: record.id) }
        page = project.clips.isEmpty ? 4 : 0
      }
      try flush()
      records = try store.list()
    } catch { self.error = error.localizedDescription }
  }
  func duplicateCurrent() {
    let copy = p.copyForReuse(title: p.name + " · Copy")
    new(copy)
    manage()
  }
  func updateTask(_ record: LibraryRecord, _ id: UUID) {
    do {
      var project = record.id == activeID ? p : try store.read(record.id)
      guard let i = project.tasks.firstIndex(where: { $0.id == id }) else { return }
      project.tasks[i].done.toggle()
      if record.id == activeID {
        p = project
        try flush()
      } else {
        try store.write(project, id: record.id)
      }
      records = try store.list()
    } catch { self.error = error.localizedDescription }
  }
  func brandStamp() {
    guard let logo = p.logoAsset else { return }
    var mark = Layer(
      asset: logo, duration: max(1, p.duration), x: 0.82, y: 0.12, endX: 0.82, endY: 0.12,
      size: 0.17, opacity: 0.95, fade: false)
    mark.design = "brand"
    if let i = p.layers.firstIndex(where: { $0.design == "brand" }) {
      p.layers[i] = mark
    } else {
      p.layers.append(mark)
    }
    inspector = 3
    hideInspector = false
    page = 0
    status = "Adjust the logo position and duration under Layers"
  }
  func importIdentityImage(for character: UUID? = nil) {
    let open = NSOpenPanel()
    open.allowedContentTypes = [.image]
    guard open.runModal() == .OK, let location = open.url else { return }
    startJob("Adding a local reference") { runner in
      let img = try await Task.detached { try runner.probe(location) }.value
      guard img.kind == "image" else { throw Failure("Choose a still image.") }
      var q = self.p
      q.media.append(img)
      if let character, let idx = q.cast.firstIndex(where: { $0.id == character }) {
        q.cast[idx].reference = img.id
      } else {
        q.logo = img.id
      }
      self.p = q
      self.status = "Reference added to project media"
    }
  }
}

extension Binding where Value == String? {
  func text(_ fallback: String = "") -> Binding<String> {
    Binding<String>(get: { wrappedValue ?? fallback }, set: { wrappedValue = $0 })
  }
}
