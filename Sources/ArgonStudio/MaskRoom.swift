import AVKit
import SwiftUI

private struct MaskPlayback: View {
  let file: URL
  @State private var player: AVPlayer?
  var body: some View {
    VideoPlayer(player: player).onAppear { player = AVPlayer(url: file) }.onDisappear {
      player?.pause()
      player = nil
    }
  }
}

private struct MaskDrawing: View {
  @ObservedObject var state: MaskSession
  @State private var draft: CGRect?
  func region(_ a: CGPoint, _ b: CGPoint, _ size: CGSize) -> CGRect {
    let x = max(0, min(1, a.x / size.width))
    let y = max(0, min(1, a.y / size.height))
    let endX = max(0, min(1, b.x / size.width))
    let endY = max(0, min(1, b.y / size.height))
    return CGRect(x: min(x, endX), y: min(y, endY), width: abs(endX - x), height: abs(endY - y))
  }
  func cover(_ box: CGRect, _ size: CGSize, active: Bool) -> some View {
    Rectangle().fill(Color(hex: "101820"))
      .overlay(Rectangle().strokeBorder(active ? .orange : Color.minty, lineWidth: 1.5))
      .frame(width: size.width * box.width, height: size.height * box.height)
      .position(x: size.width * box.midX, y: size.height * box.midY)
  }
  var body: some View {
    if let frame = state.frame, let image = NSImage(data: frame.jpeg) {
      Color.black.aspectRatio(frame.aspect, contentMode: .fit)
        .overlay {
          GeometryReader { g in
            ZStack {
              Image(nsImage: image).resizable().interpolation(.high)
              ForEach(state.current.masks) { mask in
                cover(mask.area, g.size, active: state.hover == mask.id)
              }
              if let draft { cover(draft, g.size, active: true) }
            }.clipped().contentShape(Rectangle())
              .gesture(
                DragGesture(minimumDistance: 2)
                  .onChanged { d in draft = region(d.startLocation, d.location, g.size) }
                  .onEnded { d in
                    let rectangle = region(d.startLocation, d.location, g.size)
                    state.files[state.index].append(ScreenMask(rectangle))
                    draft = nil
                  })
          }
        }.accessibilityLabel("Draw a rectangle on the original frame")
    } else {
      Text("Loading the frame…").foregroundStyle(Color.muted)
    }
  }
}

struct MaskRoom: View {
  @EnvironmentObject var s: Studio
  @ObservedObject var state: MaskSession
  var entry: MaskSource { state.current }
  var n: Int { state.index }
  var copy: Asset? { state.review ? state.copies[n] : nil }
  var available: [Asset] {
    state.sources.filter { item in !state.files.contains(where: { $0.asset.id == item.id }) }
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 15) {
        Button {
          s.page = state.returnPage
        } label: {
          Label(state.returnPage == 12 ? "Review frames" : "Editor", systemImage: "chevron.left")
        }
        Text(state.review ? "Review masked copies" : "Mask private areas").font(.title2.bold())
        Spacer()
        Label("Local files", systemImage: "lock").foregroundStyle(Color.minty)
      }.padding(.horizontal, 20).frame(height: 58).background(Color.panel)
      Divider()
      HStack(spacing: 0) {
        files.frame(width: 220).background(Color.panel)
        Divider()
        VStack(alignment: .leading, spacing: 14) {
          HStack {
            Text(state.review ? "Encoded copy" : "Source before edits").kicker()
            Spacer()
            if let copy {
              Text(copy.audio ? "Audio included" : "Silent").foregroundStyle(
                copy.audio ? .orange : Color.minty)
            } else {
              Text("Drag to cover a region").foregroundStyle(Color.muted)
            }
          }
          ZStack {
            if let copy {
              if copy.kind == "video" {
                MaskPlayback(file: copy.url).id(copy.id)
              } else if let image = NSImage(contentsOf: copy.url) {
                Image(nsImage: image).resizable().scaledToFit()
              }
            } else {
              MaskDrawing(state: state).id(entry.id)
            }
          }.frame(maxWidth: .infinity, maxHeight: .infinity).background(.black)
          if entry.asset.kind == "video" && !state.review {
            HStack {
              Text(clock(entry.time, true)).monospacedDigit()
              Slider(
                value: $state.files[n].time,
                in: entry.start...max(entry.start + 0.001, entry.end - 0.05)
              ) { moving in
                if !moving { s.showMaskSource(state, n) }
              }.help("Move across this range. The boxes remain fixed.")
              Button("Load frame") { s.showMaskSource(state, n) }
            }
            Text(
              "Range \(clock(entry.start,true)) – \(clock(entry.end,true)) · Fixed masks on every frame"
            )
            .foregroundStyle(Color.muted)
          }
          Text(
            state.review
              ? "Check every frame that could show private material, including scrolls and transitions. Listen to retained audio."
              : "Use a generous margin. For scrolling or moving items, cover the entire area they pass through or work on shorter ranges."
          )
          .font(.callout).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
        }.padding(20)
        Divider()
        ScrollView {
          VStack(alignment: .leading, spacing: 14) {
            if let copy { review(copy) } else { controls }
          }.frame(maxWidth: .infinity, alignment: .leading).padding(17)
        }.frame(width: 292).background(Color.panel)
      }
      Divider()
      HStack(spacing: 14) {
        Text(
          state.review
            ? "A new project contains only the reviewed media and any required source credits."
            : "Copies are saved separately. Only masked copies go into the new project."
        ).foregroundStyle(Color.muted)
        Spacer()
        if state.review {
          Button("Adjust masks") {
            state.inspected = []
            state.copies = []
            s.showMaskSource(state, n)
          }
          Button("Use in new project") { s.useMasks(state) }
            .buttonStyle(ActionStyle(primary: true)).disabled(!state.canUse)
        } else {
          Button(state.files.count == 1 ? "Make masked copy" : "Make \(state.files.count) copies") {
            s.renderMasks(state)
          }.buttonStyle(ActionStyle(primary: true)).disabled(!state.ready)
        }
      }.padding(.horizontal, 18).frame(height: 60).background(Color.panel)
    }
  }

  var files: some View {
    VStack(alignment: .leading, spacing: 13) {
      Text("Source order").kicker()
      if !state.review {
        Menu("Add another source") {
          ForEach(available) { a in Button(a.name) { s.addMaskSource(state, asset: a) } }
        }.disabled(available.isEmpty)
      }
      ScrollView {
        LazyVStack(spacing: 10) {
          ForEach(Array(state.files.enumerated()), id: \.element.id) { i, row in
            Button {
              s.showMaskSource(state, i)
            } label: {
              let done = state.review ? state.inspected.contains(state.copies[i].id) : row.ready
              VStack(alignment: .leading, spacing: 7) {
                HStack {
                  Image(systemName: done ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(done ? Color.minty : .orange)
                  Text("Source \(i+1)").fontWeight(.semibold)
                  Spacer()
                }
                Text(state.review ? (done ? "Reviewed" : "Check this copy") : row.asset.name)
                  .lineLimit(1).truncationMode(.middle).foregroundStyle(Color.muted)
                Text(
                  "\(row.masks.count) masks · \(row.asset.kind == "video" ? clock(row.end-row.start):"Image")"
                ).font(.caption)
              }.padding(12).background(
                n == i ? Color.minty.opacity(0.1) : Color.tile,
                in: RoundedRectangle(cornerRadius: 8)
              )
              .overlay(RoundedRectangle(cornerRadius: 8).stroke(i == n ? Color.minty : .clear))
            }.buttonStyle(.plain)
          }
        }.padding(1)
      }
      if !state.review && state.files.count > 1 {
        Button("Remove from batch") {
          var items = state.files
          items.remove(at: n)
          state.resetView(0)
          state.files = items
          s.showMaskSource(state, 0)
        }
      }
    }.padding(14)
  }
  @ViewBuilder func review(_ file: Asset) -> some View {
    Text("Review each copy").kicker()
    Text(
      "The original remains in your previous project. Only this encoded media will be linked. An unmasked area can still reveal private information."
    )
    .fixedSize(horizontal: false, vertical: true)
    if file.audio { Text("This clip contains recording audio.").foregroundStyle(.orange) }
    if file.credit != nil {
      Text("Review the credit included with this media.").foregroundStyle(.orange)
      Text(file.credit?.line ?? "").font(.caption).textSelection(.enabled)
    }
    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }
    Divider()
    Toggle(
      "I reviewed this copy",
      isOn: Binding(
        get: { state.inspected.contains(file.id) },
        set: { checked in
          if checked { state.inspected.insert(file.id) } else { state.inspected.remove(file.id) }
        }))
    Text("\(state.inspected.count) of \(state.files.count) reviewed").foregroundStyle(Color.muted)
    if let next = state.copies.firstIndex(where: { !state.inspected.contains($0.id) }), next != n {
      Button("Next copy") { s.showMaskSource(state, next) }
    }
  }
  var controls: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Regions · \(entry.masks.count)").kicker()
      if entry.asset.audio {
        Toggle("Keep recording audio", isOn: $state.files[n].retainAudio)
        Text("Any voice or notification sound will remain audible.").font(.caption).foregroundStyle(
          Color.muted)
      }
      if n > 0 { Button("Copy regions from previous") { state.copyMasks() } }
      if entry.masks.isEmpty {
        Text("Drag over private text, account names or images. Inspect each copy before using it.")
          .foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
      } else {
        ScrollView {
          LazyVStack(spacing: 7) {
            ForEach(Array(entry.masks.enumerated()), id: \.element.id) { i, box in
              HStack {
                Image(systemName: "rectangle.fill").foregroundStyle(Color.minty)
                Text("Region \(i+1)")
                Spacer()
                Button("Remove") { state.files[n].masks.removeAll { $0.id == box.id } }
              }.onHover { active in state.hover = active ? box.id : nil }
            }
          }
        }.frame(height: min(138, CGFloat(entry.masks.count) * 32))
      }
      Divider()
      Text("Text on this frame").kicker()
      if state.didRead {
        TextField("Filter labels", text: $state.filter)
        if !state.addresses.isEmpty {
          Button("Cover likely email addresses") {
            for label in state.addresses { state.addLabel(label) }
          }
        }
        Text("Choose a line to cover it. Text recognition can miss private information.").font(
          .caption
        ).foregroundStyle(Color.muted)
        if state.candidates.isEmpty {
          Text("No matching labels").foregroundStyle(Color.muted)
        } else {
          LazyVStack(alignment: .leading, spacing: 6) {
            ForEach(state.candidates) { box in
              Button {
                state.addLabel(box)
              } label: {
                HStack {
                  Image(systemName: "plus.rectangle.fill").foregroundStyle(Color.minty)
                  Text(box.text).lineLimit(2).multilineTextAlignment(.leading)
                  Spacer()
                }.padding(8).background(Color.tile, in: RoundedRectangle(cornerRadius: 6))
              }.buttonStyle(.plain)
            }
          }
        }
      } else {
        Button("Read labels locally") { s.showMaskSource(state, n, recognize: true) }
        Text("The label list is temporary. Your project will not contain the detected text.").font(
          .caption
        ).foregroundStyle(Color.muted)
      }
    }.font(.callout)
  }
}
