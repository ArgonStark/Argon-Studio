import Foundation

extension Project {
  mutating func remap(_ fn: (Asset) throws -> Asset) rethrows {
    media = try media.map(fn)
    for i in clips.indices { clips[i].asset = try fn(clips[i].asset) }
    for i in sounds.indices { sounds[i].asset = try fn(sounds[i].asset) }
    for i in layers.indices { if let a = layers[i].asset { layers[i].asset = try fn(a) } }
  }
  func package(at dir: URL) throws {
    let media = dir.appendingPathComponent("Media")
    try makeDir(media)
    var copy = self
    var paths = [String: String]()
    func local(_ a: Asset) throws -> Asset {
      if a.path.hasPrefix("sample:") { return a }
      var q = a
      if let name = paths[a.path] {
        q.path = name
        return q
      }
      let file = media.appendingPathComponent(UUID().uuidString + "." + a.url.pathExtension)
      try fm.copyItem(at: a.url, to: file)
      q.path = "Media/" + file.lastPathComponent
      paths[a.path] = q.path
      return q
    }
    try copy.remap(local)
    copy.allowed = []
    try write(copy, to: dir.appendingPathComponent("Project.argon"))
    if !copy.credits.isEmpty {
      try copy.credits.write(
        to: dir.appendingPathComponent("Credits.txt"), atomically: true, encoding: .utf8)
    }
  }
}

extension Project {
  static func loadFile(_ url: URL, portableOnly: Bool = false) throws -> (Project, Bool) {
    let input = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
    guard input.isRegularFile == true, let size = input.fileSize, size < 160_000_000 else {
      throw Failure("Choose an Argon project file under 160 MB.")
    }
    var project = try JSONDecoder().decode(Project.self, from: Data(contentsOf: url))
    let folder = url.deletingLastPathComponent().resolvingSymlinksInPath()
    let allowed = folder.appendingPathComponent("Media").standardizedFileURL
    var portable = false
    try project.remap { asset in
      if asset.bundled { return asset }
      if portableOnly && !asset.path.hasPrefix("Media/") {
        throw Failure(
          "Choose File → Projects and versions → Create portable folder first.")
      }
      var out = asset
      if asset.path.hasPrefix("Media/") {
        guard !asset.path.contains(".."), asset.path.split(separator: "/").count == 2 else {
          throw Failure("Unsafe media reference.")
        }
        let path = folder.appendingPathComponent(asset.path).standardizedFileURL
          .resolvingSymlinksInPath()
        guard path.deletingLastPathComponent().path == allowed.path else {
          throw Failure("Media escapes the portable folder.")
        }
        if portableOnly {
          let literal = folder.appendingPathComponent(asset.path).standardizedFileURL
          guard literal.path == path.path,
            try literal.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
          else {
            throw Failure("The package must contain regular media files without symbolic links.")
          }
        }
        out.path = path.path
        portable = true
      }
      guard out.path.hasPrefix("/"), !out.path.contains("\u{0}"),
        ["image", "audio", "video"].contains(out.kind)
      else { throw Failure("Unsupported media reference.") }
      return out
    }
    // Imported documents cannot enable external providers.
    project.allowed = []
    return (try project.checked(), portable)
  }
}
