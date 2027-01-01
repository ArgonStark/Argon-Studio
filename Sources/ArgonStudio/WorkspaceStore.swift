import Foundation
import SQLite3

enum RecordType: String, Codable {
  case project, version, template, brand, scene, asset
}

struct LibraryRecord: Identifiable, Equatable, Codable {
  var id: UUID
  var kind: RecordType
  var project: UUID?
  var title: String
  var modified: Date
  var count: Int
  var duration: Double
  var ratio: String
  var phase: String
  var label: String
  var hero: Asset?
  var tasks: [Commitment]
  var archived = false
}

/// Metadata is read independently of full timelines. The active project pointer
/// and the timeline commit in the same transaction to survive abrupt exits.
final class WorkspaceStore {
  private var db: OpaquePointer?
  private let owned = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

  init(_ path: String) {
    if sqlite3_open_v2(
      path, &db, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil)
      == SQLITE_OK
    {
      sqlite3_busy_timeout(db, 2000)
      let schema = """
        PRAGMA journal_mode = WAL;
        PRAGMA synchronous = FULL;
        CREATE TABLE IF NOT EXISTS records (
         id TEXT PRIMARY KEY, kind TEXT NOT NULL, parent TEXT, updated REAL NOT NULL,
         archived INTEGER NOT NULL DEFAULT 0, header BLOB NOT NULL, payload BLOB NOT NULL);
        CREATE INDEX IF NOT EXISTS by_kind ON records(kind,archived,updated);
        CREATE TABLE IF NOT EXISTS session (slot INTEGER PRIMARY KEY, id TEXT);
        CREATE TABLE IF NOT EXISTS usage_log(
          id TEXT PRIMARY KEY, project TEXT NOT NULL, started REAL NOT NULL, payload BLOB NOT NULL);
        CREATE INDEX IF NOT EXISTS usage_history ON usage_log(project, started DESC);
        """
      sqlite3_exec(db, schema, nil, nil, nil)
    }
  }
  deinit { sqlite3_close(db) }
  private func problem() -> Failure {
    Failure("Project storage · " + String(cString: sqlite3_errmsg(db)))
  }
  private func query(_ sql: String) throws -> OpaquePointer {
    var s: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &s, nil) == SQLITE_OK, let s else { throw problem() }
    return s
  }
  private func bind(_ id: UUID, _ index: Int32, _ s: OpaquePointer) {
    _ = id.uuidString.withCString { sqlite3_bind_text(s, index, $0, -1, owned) }
  }
  private func store(_ data: Data, at index: Int32, in statement: OpaquePointer) throws {
    guard data.count <= Int(Int32.max) else {
      throw Failure("Project metadata exceeds the SQLite record size.")
    }
    let code = data.withUnsafeBytes {
      sqlite3_bind_blob(statement, index, $0.baseAddress, Int32(data.count), owned)
    }
    if code != SQLITE_OK { throw problem() }
  }
  private func bytes(_ index: Int32, _ s: OpaquePointer) throws -> Data {
    guard let content = sqlite3_column_blob(s, index) else { throw problem() }
    return Data(bytes: content, count: Int(sqlite3_column_bytes(s, index)))
  }
  private func run(_ sql: String) throws {
    guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw problem() }
  }
  func write(
    _ p: Project, id: UUID, kind: RecordType = .project, title: String? = nil, owner: UUID? = nil,
    active: Bool = false, reservation: UsageEntry? = nil
  ) throws {
    _ = try p.checked()
    let header = LibraryRecord(
      id: id, kind: kind, project: owner, title: title ?? p.name, modified: Date(),
      count: p.clips.count, duration: p.duration, ratio: p.ratio, phase: p.phase ?? "Idea",
      label: p.brandName ?? p.destination,
      hero: kind == .brand
        ? p.logoAsset : p.clips.first?.asset ?? p.media.first(where: { $0.kind != "audio" }),
      tasks: p.tasks)
    let enc = JSONEncoder()
    let info = try enc.encode(header)
    let data = try enc.encode(p)
    let insert = try query(
      """
      INSERT INTO records(id,kind,parent,updated,header,payload) VALUES(?,?,?,?,?,?)
      ON CONFLICT(id) DO UPDATE SET updated=excluded.updated,header=excluded.header,payload=excluded.payload
      """)
    defer { sqlite3_finalize(insert) }
    bind(id, 1, insert)
    _ = kind.rawValue.withCString { sqlite3_bind_text(insert, 2, $0, -1, owned) }
    if let owner { bind(owner, 3, insert) }
    sqlite3_bind_double(insert, 4, header.modified.timeIntervalSince1970)
    try store(info, at: 5, in: insert)
    try store(data, at: 6, in: insert)
    try run("BEGIN IMMEDIATE")
    do {
      guard sqlite3_step(insert) == SQLITE_DONE else { throw problem() }
      if let reservation {
        guard reservation.project == id, kind == .project else {
          throw Failure("Check the project for this reservation.")
        }
        try saveUsage(reservation)
      }
      if active {
        let stmt = try query("INSERT OR REPLACE INTO session(slot,id) VALUES(1,?)")
        defer { sqlite3_finalize(stmt) }
        bind(id, 1, stmt)
        guard sqlite3_step(stmt) == SQLITE_DONE else { throw problem() }
      }
      try run("COMMIT")
    } catch {
      try? run("ROLLBACK")
      throw error
    }
  }
  func last() throws -> (UUID, Project)? {
    let q = try query("SELECT id FROM session WHERE slot = 1")
    defer { sqlite3_finalize(q) }
    guard sqlite3_step(q) == SQLITE_ROW, let value = sqlite3_column_text(q, 0),
      let id = UUID(uuidString: String(cString: value))
    else { return nil }
    return (id, try read(id))
  }
  func read(_ id: UUID) throws -> Project {
    let q = try query("SELECT payload FROM records WHERE id=?")
    defer { sqlite3_finalize(q) }
    bind(id, 1, q)
    guard sqlite3_step(q) == SQLITE_ROW else { throw Failure("Could not find this project.") }
    return try JSONDecoder().decode(Project.self, from: bytes(0, q)).checked()
  }
  func list() throws -> [LibraryRecord] {
    let q = try query("SELECT header,archived FROM records ORDER BY updated DESC")
    defer { sqlite3_finalize(q) }
    var records = [LibraryRecord]()
    var code = sqlite3_step(q)
    while code == SQLITE_ROW {
      var h = try JSONDecoder().decode(LibraryRecord.self, from: bytes(0, q))
      h.archived = sqlite3_column_int(q, 1) == 1
      records.append(h)
      code = sqlite3_step(q)
    }
    guard code == SQLITE_DONE else { throw problem() }
    return records
  }
  func saveUsage(_ record: UsageEntry) throws {
    guard record.reserved.isFinite, record.reserved >= 0, record.characters >= 0,
      record.action.count <= 100
    else {
      throw Failure("Invalid local usage record.")
    }
    let insert = try query(
      """
      INSERT INTO usage_log (id,project,started,payload) VALUES(?,?,?,?)
      ON CONFLICT(id) DO UPDATE SET payload=excluded.payload WHERE project=excluded.project
      """)
    defer { sqlite3_finalize(insert) }
    bind(record.id, 1, insert)
    bind(record.project, 2, insert)
    sqlite3_bind_double(insert, 3, record.date.timeIntervalSince1970)
    try store(JSONEncoder().encode(record), at: 4, in: insert)
    guard sqlite3_step(insert) == SQLITE_DONE, sqlite3_changes(db) == 1 else { throw problem() }
  }
  func usage(_ id: UUID) throws -> [UsageEntry] {
    let q = try query("SELECT payload FROM usage_log WHERE project=? ORDER BY started DESC")
    defer { sqlite3_finalize(q) }
    bind(id, 1, q)
    var entries = [UsageEntry]()
    var rc = sqlite3_step(q)
    while rc == SQLITE_ROW {
      entries.append(try JSONDecoder().decode(UsageEntry.self, from: bytes(0, q)))
      rc = sqlite3_step(q)
    }
    guard rc == SQLITE_DONE else { throw problem() }
    return entries
  }
  func archive(_ id: UUID, _ state: Bool) throws {
    let stmt = try query("UPDATE records SET archived=? WHERE id=?")
    defer { sqlite3_finalize(stmt) }
    sqlite3_bind_int(stmt, 1, state ? 1 : 0)
    bind(id, 2, stmt)
    guard sqlite3_step(stmt) == SQLITE_DONE else { throw problem() }
  }
}
extension Project {
  func copyForReuse(title: String) -> Project {
    var other = self
    other.name = title
    other.allowed = []
    other.charges = [:]
    other.metrics = []
    other.schedule = nil
    other.phase = "Idea"
    return other
  }
  var asKit: Project {
    var kit = Project()
    kit.name = brandName?.isEmpty == false ? brandName! : name
    kit.brandName = kit.name
    kit.brand = brand
    kit.palette = palette
    kit.logo = logo
    kit.people = people
    kit.font = font
    kit.voiceName = voiceName
    kit.cast = cast
    kit.audience = audience
    kit.mood = mood
    kit.destination = destination
    kit.instructions = instructions
    kit.favorites = favorites
    let refs = Set(cast.flatMap(\.references))
    kit.media = media.filter { refs.contains($0.id) || $0.id == logo }
    return kit
  }
  mutating func applyKit(_ kit: Project) {
    let k = kit.asKit
    brandName = k.name
    brand = k.brand
    palette = k.palette
    people = k.people
    font = k.font
    voiceName = k.voiceName
    cast = k.cast
    logo = k.logo
    audience = k.audience
    mood = k.mood
    destination = k.destination
    instructions = k.instructions
    for a in k.media where !media.contains(where: { $0.id == a.id }) { media.append(a) }
    for f in k.favorites where !favorites.contains(f) { favorites.append(f) }
  }
  func component(_ i: Int) throws -> Project {
    guard clips.indices.contains(i) else { throw Failure("Select a shot first.") }
    let clip = clips[i]
    let start = MediaCore.offsets(clips.map(\.seconds))[i]
    let end = start + clip.seconds
    var part = Project()
    part.name = clip.asset.name
    part.font = font
    part.ratio = ratio
    part.rate = rate
    part.position = position
    part.backdrop = backdrop
    part.subtitleSize = subtitleSize
    part.captionDesign = captionDesign
    part.clips = [clip]
    part.layers = layers.filter { $0.start >= start && $0.start < end }.map { layer in
      var l = layer
      l.start -= start
      l.duration = min(clip.seconds - l.start, l.duration)
      return l
    }
    part.cues = cues.filter { $0.end > start && $0.start < end }.map { cue in
      Cue(start: max(0, cue.start - start), end: min(clip.seconds, cue.end - start), text: cue.text)
    }
    let linked = Set(part.layers.compactMap { $0.artwork?.character })
    part.cast = cast.filter { linked.contains($0.id) }
    let needed = Set(part.cast.flatMap(\.references))
    let references = media.filter { needed.contains($0.id) }
    var known = Set<UUID>()
    part.media = ([clip.asset] + part.layers.compactMap(\.asset) + references).filter {
      known.insert($0.id).inserted
    }
    return try part.checked()
  }
  mutating func appendComponent(_ part: Project) {
    let offset = duration
    if cues.isEmpty && !part.cues.isEmpty { cues = visibleCaptions }
    let fresh = Dictionary(uniqueKeysWithValues: part.clips.map { ($0.id, UUID()) })
    // Reuse an identical design and preserve any local revision as a separate character.
    var roster = [UUID: UUID]()
    for person in part.cast {
      if let existing = cast.first(where: { candidate in
        var normalized = candidate
        normalized.id = person.id
        return normalized == person
      }) {
        roster[person.id] = existing.id
      } else {
        var next = person
        if cast.contains(where: { $0.id == person.id }) { next.id = UUID() }
        cast.append(next)
        roster[person.id] = next.id
      }
    }
    for l in part.layers {
      var other = l
      if var pin = other.marker, let shot = fresh[pin.shot] {
        pin.shot = shot
        other.marker = pin
      }
      if var pin = other.artwork, let shot = fresh[pin.shot] {
        pin.shot = shot
        pin.character = roster[pin.character] ?? pin.character
        other.artwork = pin
      }
      other.id = UUID()
      other.start += offset
      layers.append(other)
    }
    for a in part.media where !media.contains(where: { $0.id == a.id }) { media.append(a) }
    if !part.cues.isEmpty || !cues.isEmpty {
      for c in part.visibleCaptions {
        cues.append(Cue(start: offset + c.start, end: offset + c.end, text: c.text))
      }
    }
    for clip in part.clips {
      var c = clip
      c.id = fresh[clip.id] ?? UUID()
      clips.append(c)
    }
  }
}

extension Project {
  func nextEpisode(_ title: String) -> Project {
    var q = Project()
    q.applyKit(asKit)
    q.name = title
    q.ratio = ratio
    q.fit = fit
    q.rate = rate
    q.captionDesign = captionDesign
    q.burn = burn
    q.position = position
    q.subtitleX = subtitleX
    q.subtitleWidth = subtitleWidth
    q.subtitleSize = subtitleSize
    q.backdrop = backdrop
    q.duck = duck
    if var brief = episode {
      brief.subject = ""
      brief.opening = ""
      brief.facts = ""
      brief.closing = ""
      brief.sources = []
      q.episode = brief
    }
    return q
  }
}
