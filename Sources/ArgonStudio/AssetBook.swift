import Foundation

extension Project {
  var allAssets: [Asset] {
    var ids = Set<UUID>()
    return (media + clips.map(\.asset) + layers.compactMap(\.asset) + sounds.map(\.asset)).filter {
      ids.insert($0.id).inserted
    }
  }
  func uses(_ a: Asset) -> Int {
    let id = a.id
    var n = clips.filter { $0.asset.id == id }.count + sounds.filter { $0.asset.id == id }.count
    n += layers.filter { $0.asset?.id == id }.count
    n += variants.filter { $0.source == id }.count
    n += cast.filter { $0.references.contains(id) }.count
    n += storyboard?.shots.filter { $0.assetID == id }.count ?? 0
    return n + (logo == id ? 1 : 0)
  }
  func notes(_ asset: Asset) -> String { annotations?[asset.id.uuidString] ?? "" }
  mutating func tag(_ a: Asset, text: String) {
    var notes = annotations ?? [:]
    if text.isEmpty {
      notes.removeValue(forKey: a.id.uuidString)
    } else {
      notes[a.id.uuidString] = text
    }
    annotations = notes.isEmpty ? nil : notes
  }
  func relinking(_ old: Asset, to incoming: Asset) throws -> Project {
    guard incoming.kind == old.kind else { throw Failure("Choose another \(old.kind) file.") }
    guard !sounds.contains(where: { $0.asset.id == old.id && $0.trim >= incoming.length }) else {
      throw Failure("Replacement audio ends before a trim point.")
    }
    guard
      !clips.contains(where: {
        $0.asset.id == old.id && $0.start + $0.elapsedSource($0.seconds) > incoming.length + 0.03
          && incoming.kind == "video"
      })
    else { throw Failure("The replacement is too short for the existing trims.") }
    guard
      !layers.contains(where: {
        $0.asset?.id == old.id && incoming.kind == "video"
          && ($0.timeOrigin ?? 0) + $0.duration > incoming.length + 0.04
      })
    else { throw Failure("The replacement is too short for the existing layer.") }
    var q = self
    var a = incoming
    a.id = old.id
    a.credit = old.credit
    a.animation = old.animation
    a.drawing = old.drawing
    q.remap { $0.id == old.id ? a : $0 }
    for i in q.sounds.indices where q.sounds[i].asset.id == a.id {
      q.sounds[i].peaks = []
      q.sounds[i].beats = []
      q.sounds[i].bpm = 0
      if q.sounds[i].role == "Music" && old.path != incoming.path {
        q.sounds[i].terms.basis = .unchecked
      }
    }
    return try q.checked()
  }
  func libraryItem(_ asset: Asset) -> Project {
    var q = Project()
    q.name = asset.name
    q.media = [asset]
    q.tag(asset, text: notes(asset))
    q.destination = asset.kind.capitalized + " · " + notes(asset)
    if let sound = sounds.first(where: { $0.asset.id == asset.id }) {
      q.sounds = [
        Sound(
          asset: asset, role: sound.role, gain: sound.gain, license: sound.license,
          recording: sound.recording, musicTerms: sound.musicTerms)
      ]
      q.destination = sound.role + " · " + notes(asset)
    }
    return q
  }
  mutating func insertSaved(_ item: Project) throws {
    guard let asset = item.media.first else { throw Failure("Missing saved asset.") }
    if !media.contains(where: { $0.id == asset.id }) {
      media.append(asset)
      tag(asset, text: item.notes(asset))
    }
    if let sound = item.sounds.first, let source = media.first(where: { $0.id == asset.id }) {
      var draft = sound
      draft.asset = source
      draft.id = UUID()
      sounds.append(draft)
    }
  }
  mutating func removeUnused(_ asset: Asset) {
    guard uses(asset) == 0 else { return }
    media.removeAll { $0.id == asset.id }
    tag(asset, text: "")
  }
}
