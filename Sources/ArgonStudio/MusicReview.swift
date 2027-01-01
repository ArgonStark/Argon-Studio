import SwiftUI

struct MusicUsage: View {
  @Binding var terms: TrackTerms
  @EnvironmentObject var studio: Studio
  var body: some View {
    DisclosureGroup("Recording permissions") {
      VStack(alignment: .leading, spacing: 9) {
        Picker("Status", selection: $terms.basis) {
          ForEach(TrackTerms.Basis.allCases) { Text($0.id).tag($0) }
        }
        if terms.basis == .own || terms.basis == .licensed {
          Toggle("All destinations", isOn: $terms.anyOutlet)
          if !terms.anyOutlet {
            Menu("Select destinations") {
              ForEach(TrackTerms.outlets, id: \.self) { outlet in
                Toggle(
                  outlet,
                  isOn: Binding(
                    get: { terms.outlets.contains(outlet) },
                    set: { on in
                      terms.outlets.removeAll { $0 == outlet }
                      if on { terms.outlets.append(outlet) }
                    }))
              }
            }
            if !terms.outlets.isEmpty {
              Text(terms.outlets.joined(separator: " · ")).font(.caption)
            }
          }
          TextField("Regions, e.g. IT, DE or * for all", text: $terms.regions)
          Toggle("Paid placement covered", isOn: $terms.paid)
          Toggle(
            "Has an end date",
            isOn: Binding(
              get: { terms.expiration != nil }, set: { terms.expiration = $0 ? Date() : nil }))
          if terms.expiration != nil {
            DatePicker(
              "Last day",
              selection: Binding(
                get: { terms.expiration ?? Date() }, set: { terms.expiration = $0 }),
              displayedComponents: .date)
          }
          TextField("Attribution for Credits.txt", text: $terms.attribution, axis: .vertical)
            .lineLimit(1...4)
        }
        Text("Checks use only your entries. Verify the actual terms before publishing.").font(
          .caption
        ).foregroundStyle(Color.muted)
        ForEach(
          terms.concerns(
            destination: studio.p.destination, region: studio.p.publicationRegion ?? "",
            paidUse: studio.p.sponsored ?? false), id: \.self
        ) { item in
          Text(item).font(.caption).foregroundStyle(.orange)
        }
      }.padding(.top, 6)
    }
  }
}

struct MusicPlacement: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    DisclosureGroup("Planned music use") {
      VStack(alignment: .leading, spacing: 8) {
        Picker("Destination", selection: $s.p.destination) {
          if !TrackTerms.outlets.contains(s.p.destination) {
            Text(s.p.destination.isEmpty ? "Choose…" : s.p.destination).tag(s.p.destination)
          }
          ForEach(TrackTerms.outlets, id: \.self) { Text($0).tag($0) }
        }
        TextField(
          "Target region, e.g. IT",
          text: Binding(get: { s.p.publicationRegion ?? "" }, set: { s.p.publicationRegion = $0 }))
        Toggle(
          "Paid placement",
          isOn: Binding(get: { s.p.sponsored ?? false }, set: { s.p.sponsored = $0 }))
        Text("Delivery workflows check each target separately.").font(.caption).foregroundStyle(
          Color.muted)
      }.padding(.top, 6)
    }
  }
}

extension Studio {
  /// Checks never modify the open project. The user can remove separate music stems only from the queued copies.
  func reviewedOutput(_ jobs: [OutputJob]) -> [OutputJob]? {
    guard !test else { return jobs }
    if jobs.contains(where: { job in
      job.project.layers.contains { $0.asset?.drawing?.containsBox == true }
    }) {
      let check = NSAlert()
      check.messageText = "Check overlays in every version"
      check.informativeText =
        "A solid box only covers the picture where and when it is visible. Review every frame, crop, alternate format, thumbnail and source recording for private details. Portable projects include original media."
      check.addButton(withTitle: "Review after export")
      check.addButton(withTitle: "Cancel")
      guard check.runModal() == .alertFirstButtonReturn else { return nil }
    }
    var seen = Set<String>()
    let notes = jobs.flatMap { job in
      job.project.musicIssues.map {
        (job.project.destination.isEmpty ? "Current frame" : job.project.destination) + " · " + $0
      }
    }.filter { seen.insert($0).inserted }
    guard !notes.isEmpty else { return jobs }
    let ask = NSAlert()
    ask.messageText = "Review music before export"
    var text = notes.prefix(6).joined(separator: "\n")
    if notes.count > 6 { text += "\n\(notes.count-6) more notices in the output review." }
    ask.informativeText =
      text
      + "\n\nYou can leave separate music tracks out of flagged copies. Voice, effects, audio embedded in source videos and your timeline stay unchanged. Check the source clips too."
    ask.addButton(withTitle: "Omit music where flagged")
    ask.addButton(withTitle: "Cancel")
    ask.addButton(withTitle: "Keep reviewed mix")
    switch ask.runModal() {
    case .alertFirstButtonReturn:
      return jobs.map { item in
        var copy = item
        if !copy.project.musicIssues.isEmpty { copy.project.omitMusic() }
        return copy
      }
    case .alertThirdButtonReturn: return jobs
    default: return nil
    }
  }
}
