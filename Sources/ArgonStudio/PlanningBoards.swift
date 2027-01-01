import SwiftUI

struct CalendarBoard: View {
  @EnvironmentObject var s: Studio
  @State private var entry = Commitment()
  @State private var completed = false
  var upcoming: [(LibraryRecord, Commitment)] {
    s.records.filter { $0.kind == .project && !$0.archived }.flatMap { r in
      r.tasks.filter { completed || !$0.done }.map { (r, $0) }
    }.sorted { $0.1.due < $1.1.due }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Schedule work for " + s.p.name).font(.title3.bold())
      HStack {
        TextField("Milestone or post title", text: $entry.title)
        TextField("Channel", text: $entry.destination).frame(width: 151)
        DatePicker("Due", selection: $entry.due).labelsHidden()
        Button("Add") {
          s.p.tasks.append(entry)
          entry = Commitment()
          s.manage("Calendar")
        }.buttonStyle(ActionStyle(primary: true)).disabled(
          entry.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
      Text("Planning only. Times use this Mac’s time zone. Adding a date never publishes a post.")
        .foregroundStyle(Color.muted)
      if !s.p.tasks.isEmpty {
        DisclosureGroup("Edit this project's schedule") {
          ForEach($s.p.tasks) { $task in
            HStack {
              TextField("Title", text: $task.title)
              TextField("Channel", text: $task.destination).frame(width: 145)
              DatePicker("Due", selection: $task.due).labelsHidden()
              Button("Remove") {
                let id = task.id
                s.p.tasks.removeAll { $0.id == id }
                s.manage("Calendar")
              }
            }
          }
          Button("Update agenda") { s.manage("Calendar") }
        }
      }
    }.card(21).onAppear { entry.destination = s.p.destination }
    HStack {
      Text("All active projects").font(.title2.bold())
      Spacer()
      Toggle("Show completed", isOn: $completed)
    }
    if upcoming.isEmpty {
      Text("No scheduled work. Add your next milestone above.").foregroundStyle(Color.muted)
    }
    ForEach(Array(upcoming.enumerated()), id: \.offset) { _, pair in
      let (r, t) = pair
      HStack(spacing: 17) {
        Button {
          s.updateTask(r, t.id)
        } label: {
          Image(systemName: t.done ? "checkmark.circle.fill" : "circle").font(.title2)
            .foregroundStyle(Color.minty)
        }.buttonStyle(.plain)
        VStack(alignment: .leading, spacing: 4) {
          Text(t.title).font(.headline).strikethrough(t.done)
          Text([r.title, t.destination].filter { !$0.isEmpty }.joined(separator: " · "))
            .foregroundStyle(Color.muted)
        }
        Spacer()
        Text(t.due.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(
          t.due < .now && !t.done ? Color.orange : Color.muted)
        Button("Open") { s.use(r) }
      }.card()
    }
  }
}

struct BrandBoard: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Visual identity · " + s.p.name).font(.title3.bold())
      HStack(alignment: .top, spacing: 20) {
        VStack(alignment: .leading, spacing: 10) {
          if let logo = s.p.logoAsset {
            Art(logo).frame(width: 154, height: 94).clipShape(RoundedRectangle(cornerRadius: 9))
            Button("Place on timeline") { s.brandStamp() }.disabled(s.p.clips.isEmpty)
          }
          Button(s.p.logoAsset == nil ? "Choose logo…" : "Replace logo…") {
            s.importIdentityImage()
          }.buttonStyle(ActionStyle())
          if s.p.logo != nil { Button("Detach logo") { s.p.logo = nil } }
        }.frame(width: 165, alignment: .leading)
        VStack(alignment: .leading, spacing: 10) {
          TextField("Brand name", text: $s.p.brandName.text())
          TextField("Audience", text: $s.p.audience)
          TextField("Colors, materials and logo usage", text: $s.p.palette)
          HStack {
            Picker("Typeface", selection: $s.p.font) {
              ForEach((["System"] + NSFontManager.shared.availableFonts.sorted()), id: \.self) {
                Text($0)
              }
            }.frame(maxWidth: 278)
            TextField("Voice or performance direction", text: $s.p.voiceName.text())
          }
          TextField("Brand tone, vocabulary and purpose", text: $s.p.brand, axis: .vertical)
            .lineLimit(2...5)
          TextField("Persistent instructions", text: $s.p.instructions, axis: .vertical).lineLimit(
            2...5)
        }
      }
      Text(
        "Changes edit this project's brief. Save a kit to reuse it with your chosen font, logo, characters and saved library directions."
      ).foregroundStyle(Color.muted)
      HStack {
        Button("Choose a palette") {
          s.resetGallery("Color grades")
          s.page = 1
        }
        Button("Character sheets") { s.manage("Characters") }
        Button("Open production desk") {
          s.activeDepartment = "Brief"
          s.present("Desk")
        }
      }
    }.card(21)
  }
}
struct CharacterBoard: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    GuideBuilder()
    Text(
      "Define recurring original characters. Their written details travel with the project brief and brand kit. Reference images stay local unless you choose an image-based action."
    ).foregroundStyle(Color.muted)
    if s.p.cast.isEmpty {
      VStack(alignment: .leading, spacing: 13) {
        Text("Keep a consistent cast across shots").font(.title2.bold())
        Text("Start from your own reference image or a design direction in the library.")
        HStack {
          Button("Browse character styles") {
            s.resetGallery("Characters")
            s.page = 1
          }.buttonStyle(ActionStyle())
          Button("Draft character notes with Codex") { s.briefAction(6) }.buttonStyle(ActionStyle())
        }
      }.frame(maxWidth: .infinity, alignment: .leading).card(24)
    }
    ForEach($s.p.cast) { $person in
      VStack(alignment: .leading, spacing: 11) {
        HStack(alignment: .top, spacing: 18) {
          VStack(spacing: 9) {
            if let a = s.p.media.first(where: { $0.id == person.reference }) {
              Art(a).frame(width: 176, height: 205).clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
              Image(systemName: "person.fill").font(.system(size: 46)).foregroundStyle(Color.muted)
                .frame(width: 176, height: 145).background(
                  Color.ink, in: RoundedRectangle(cornerRadius: 12))
            }
            Button("Add reference…") { s.importIdentityImage(for: person.id) }
            Button("Continuity…") { s.openCast(person) }.buttonStyle(ActionStyle(active: true))
              .disabled(person.reference == nil)
            Menu("From project") {
              ForEach(s.p.media.filter { $0.kind == "image" }) { a in
                Button(a.name) { person.reference = a.id }
              }
            }.frame(width: 164)
          }
          VStack(alignment: .leading, spacing: 12) {
            TextField("Name", text: $person.name).font(.title3.bold())
            TextField(
              "Build, facial features, posture and proportions", text: $person.silhouette,
              axis: .vertical
            ).lineLimit(2...4)
            TextField("Wardrobe, props and colors", text: $person.wardrobe, axis: .vertical)
              .lineLimit(2...4)
            TextField("Voice, expressions and gestures", text: $person.voice)
            TextField("Avoid changing…", text: $person.avoid)
            PosePicker(person: $person)
            HStack {
              Button("Storyboard prompt") {
                s.creativePrompt =
                  "Plan three shots of this original character. Match the design throughout.\n"
                  + person.direction
                s.reviseMode = false
                s.page = 4
              }
              Button("Draft reference image") {
                s.route(
                  .fal, "Generate image",
                  "Original character sheet · front, side and three-quarter view. "
                    + person.direction)
              }
              Spacer()
              Button("Remove") {
                let id = person.id
                s.uncast(id)
              }
            }
          }
        }
      }.card(20)
    }
  }
}
