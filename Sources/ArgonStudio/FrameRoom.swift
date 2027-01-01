import SwiftUI

struct FramePicture: View {
  let sample: FrameSample
  var body: some View {
    ZStack {
      Color.black
      if let image = NSImage(data: sample.jpeg) {
        Image(nsImage: image).resizable().scaledToFit()
      }
    }.clipShape(RoundedRectangle(cornerRadius: 7)).accessibilityLabel(
      "Sample at " + sample.timeLabel)
  }
}
struct FrameStrip: View {
  let items: [FrameSample]
  var body: some View {
    ScrollView(.horizontal) {
      HStack {
        ForEach(items) { item in
          FramePicture(sample: item).frame(width: 88, height: 56).help(item.timeLabel)
        }
      }
    }.frame(height: 64)
  }
}

struct FrameRoom: View {
  @EnvironmentObject var s: Studio
  @State private var sourceID: UUID?
  @State private var begin = 0.0
  @State private var end = 0.0
  @State private var count = 8
  @State private var ocr = false
  @State private var find = ""
  @State private var showRequest = false
  @State private var large = false
  var active: Asset? { s.sampleSources.first { $0.id == sourceID } ?? s.sampleSources.first }
  var selected: FrameSelection { s.reviewedFrames }
  var validSamples: [FrameSample] {
    let ids = Set(s.sampleSources.map(\.id))
    return s.sourceSamples.filter { ids.contains($0.source) }
  }
  var focused: FrameSample? { validSamples.first { $0.id == s.sampleID } ?? validSamples.first }
  var filtered: [FrameSample] {
    validSamples.filter {
      find.isEmpty || $0.selectionText.localizedCaseInsensitiveContains(find)
        || $0.timeLabel.contains(find)
    }
  }
  func label(_ sample: FrameSample) -> String {
    let n = (s.sampleSources.firstIndex(where: { $0.id == sample.source }) ?? 0) + 1
    return "\(n)   ·   " + sample.timeLabel
  }
  func resetRange(_ source: Asset?) {
    sourceID = source?.id
    begin = 0
    end = source?.length ?? 0
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 15) {
        Button {
          s.page = 4
        } label: {
          Label("Create", systemImage: "chevron.left")
        }.buttonStyle(ActionStyle())
        Text("Review frames").font(.title2.bold())
        Label("Local until sent", systemImage: "lock").font(.callout).foregroundStyle(Color.muted)
        Spacer()
        Button("Import media…") { s.importFiles() }
        Button("Clear review") {
          s.clearFrames()
          find = ""
        }.disabled(s.sourceSamples.isEmpty)
      }.padding(.horizontal, 21).padding(.vertical, 12)
      Divider()
      HStack(spacing: 0) {
        controls.frame(width: 249).background(Color.panel)
        Divider()
        center.frame(maxWidth: .infinity, maxHeight: .infinity)
        Divider()
        selection.frame(width: 318).background(Color.panel)
      }
    }.onAppear { resetRange(active) }
      .onChange(of: active?.id) { _, _ in resetRange(active) }
      .onChange(of: s.creativeModel) { _, _ in s.stagedFrames = nil }
      .sheet(isPresented: $showRequest) {
        VStack(alignment: .leading, spacing: 15) {
          Text("Review what will be sent").font(.title2.bold())
          Text(
            "These \(selected.items.count) JPEGs and this prompt. Check all visible text before sending."
          ).foregroundStyle(Color.muted)
          FrameStrip(items: selected.items)
          ScrollView {
            Text(selected.prompt(s.study, question: s.sampleQuestion)).textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .leading)
          }.card(12)
          HStack {
            Button("Cancel") { showRequest = false }.keyboardShortcut(.cancelAction)
            Spacer()
            Button("Continue with \(s.selectedDirector?.id ?? "")") {
              showRequest = false
              DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { s.studySamples() }
            }.buttonStyle(ActionStyle(primary: true))
          }
        }.padding(20).frame(width: 650, height: 580)
      }
      .sheet(isPresented: $large) {
        if let item = focused {
          VStack {
            HStack {
              Text("Source " + label(item)).font(.headline)
              Spacer()
              Button("Done") { large = false }.keyboardShortcut(.cancelAction)
            }
            FramePicture(sample: item)
            Text(item.selectionText).font(.callout).lineLimit(4).textSelection(.enabled)
          }.padding(22).frame(width: 940, height: 614)
        }
      }
  }
  var controls: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 15) {
        Text("Source").kicker()
        if let item = active {
          Picker(
            "Source",
            selection: Binding(
              get: { item.id }, set: { id in resetRange(s.sampleSources.first { $0.id == id }) })
          ) {
            ForEach(Array(s.sampleSources.enumerated()), id: \.element.id) { i, asset in
              Text("\(i+1) · " + asset.name).lineLimit(1).tag(asset.id)
            }
          }.labelsHidden().frame(maxWidth: .infinity)
          Art(item, time: begin).aspectRatio(16 / 9, contentMode: .fit).clipShape(
            RoundedRectangle(cornerRadius: 8))
          if item.kind == "video" {
            HStack {
              Text("Range · sec").font(.callout)
              Spacer()
              Button("Full clip") { resetRange(item) }.buttonStyle(.plain).foregroundStyle(
                Color.minty)
            }
            HStack {
              TextField("From", value: $begin, format: .number.precision(.fractionLength(0...3)))
              Image(systemName: "arrow.right").foregroundStyle(Color.muted)
              TextField("To", value: $end, format: .number.precision(.fractionLength(0...3)))
            }
            Slider(value: $begin, in: 0...max(0.001, item.length - 0.05)).help("First sample time")
            Stepper(count == 1 ? "Start frame only" : "\(count) samples", value: $count, in: 1...24)
          }
          Button {
            s.openMasks(item, start: begin, end: end)
          } label: {
            Label("Mask private areas…", systemImage: "rectangle.dashed")
          }
          .disabled(item.bundled).help(
            "Create a separate copy before sharing. Clears the temporary frame selection.")
          Toggle("Read text locally", isOn: $ocr).toggleStyle(.checkbox)
          Button {
            s.makeSamples(item, from: begin, to: end, count: count, recognize: ocr)
            find = ""
          } label: {
            Label(item.kind == "image" ? "Add still" : "Sample range", systemImage: "square.stack")
              .frame(maxWidth: .infinity)
          }.buttonStyle(ActionStyle(primary: true))
          Text(
            "Each new range keeps selected frames from this source. Local text recognition may miss small labels and some languages."
          ).font(.callout).foregroundStyle(Color.muted)
        } else {
          Text("Choose a screenshot or a recording. This brief uses only its selected sources.")
            .foregroundStyle(Color.muted)
          Button("Project content") { s.openEpisode() }.buttonStyle(ActionStyle())
        }
        Divider()
        Text("Reading the evidence").kicker()
        Text(
          selected.items.isEmpty
            ? "Select frames to compare their color, light and contrast locally." : selected.metrics
        )
        .font(.callout).foregroundStyle(Color.muted).textSelection(.enabled)
      }.padding(17).frame(maxWidth: .infinity, alignment: .leading)
    }
  }
  var center: some View {
    GeometryReader { proxy in
      VStack(alignment: .leading, spacing: 13) {
        if let focused {
          HStack {
            Text("Source " + label(focused)).font(.callout.monospacedDigit()).foregroundStyle(
              Color.muted)
            Spacer()
            Button {
              s.toggleFrame(focused.id)
            } label: {
              Label(
                focused.review ? "Selected" : "Select",
                systemImage: focused.review ? "checkmark.circle.fill" : "plus.circle")
            }
            .buttonStyle(ActionStyle(active: focused.review))
            Button {
              large = true
            } label: {
              Image(systemName: "arrow.up.left.and.arrow.down.right")
            }.help("Inspect this frame")
          }
          FramePicture(sample: focused).frame(height: max(160, proxy.size.height * 0.40))
            .onTapGesture { large = true }
          if !focused.text.isEmpty {
            Text(focused.selectionText).textSelection(.enabled).lineLimit(2).font(.caption)
              .foregroundStyle(Color.muted)
          }
          HStack {
            Text("Samples · \(filtered.count)").font(.headline)
            Spacer()
            TextField("Find on-screen text or time", text: $find).frame(maxWidth: 228)
          }
          ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 10)], spacing: 12) {
              ForEach(filtered) { item in
                VStack(alignment: .leading, spacing: 6) {
                  FramePicture(sample: item).aspectRatio(16 / 9, contentMode: .fit)
                    .overlay(
                      RoundedRectangle(cornerRadius: 7).strokeBorder(
                        item.id == focused.id ? Color.minty : Color.clear, lineWidth: 2)
                    )
                    .onTapGesture { s.sampleID = item.id }
                  HStack {
                    Button {
                      s.toggleFrame(item.id)
                    } label: {
                      Image(systemName: item.review ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(item.review ? Color.minty : Color.muted)
                    }.buttonStyle(.plain).help("Select or deselect this frame")
                    Text(label(item)).font(.caption2.monospacedDigit()).lineLimit(1)
                      .foregroundStyle(Color.muted)
                  }
                }.contentShape(Rectangle())
              }
            }
          }
        } else {
          ContentUnavailableView(
            "See what the camera captured", systemImage: "rectangle.on.rectangle",
            description: Text(
              "Choose a source and sample a range to find a starting point, a visible action and the result."
            )
          )
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }.padding(17)
    }
  }
  var selection: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Text("Selected · \(selected.items.count) / 12").kicker()
        if selected.items.isEmpty {
          Text(
            "Use the circle below each sample to add it in source order. Check for private details before sharing."
          ).font(.callout).foregroundStyle(Color.muted)
        }
        ForEach(Array(selected.items.enumerated()), id: \.element.id) { n, item in
          HStack(spacing: 7) {
            Button {
              s.sampleID = item.id
            } label: {
              HStack {
                FramePicture(sample: item).frame(width: 56, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                  Text("Image \(n+1)").font(.callout.bold())
                  Text(label(item)).font(.caption2.monospacedDigit()).lineLimit(1).foregroundStyle(
                    Color.muted)
                }
              }
            }
            Spacer()
            Button {
              s.reorderFrame(item.id, by: -1)
            } label: {
              Image(systemName: "arrow.up")
            }.disabled(n == 0)
            Button {
              s.reorderFrame(item.id, by: 1)
            } label: {
              Image(systemName: "arrow.down")
            }.disabled(n == selected.items.count - 1)
            Button {
              s.toggleFrame(item.id)
            } label: {
              Image(systemName: "xmark")
            }
          }.buttonStyle(.plain)
        }
        if s.p.storyboard != nil {
          Button("Assign to draft shots") { s.assignSamples() }.disabled(selected.items.isEmpty)
          Text("Set shot sources and in points locally in this order.").font(.caption)
            .foregroundStyle(Color.muted)
        }
        Divider()
        Text("Director").font(.headline)
        Picker("Director", selection: $s.creativeModel) {
          Text("On device").tag("On device")
          ForEach(s.directorModels) { m in Text(m.id).tag(m.id) }
        }.labelsHidden().frame(maxWidth: .infinity)
        if let model = s.selectedDirector {
          HStack {
            Button("AI connections") {
              s.providerChoice = model
              s.page = 2
            }
            Spacer()
            if model != .codexCLI {
              Text("Est. $").font(.caption)
              TextField("0", value: $s.estimate, format: .number).frame(width: 68)
            }
          }
          Text(
            "Choose a model with image input. Review the visible contents of all selected frames."
          ).font(.caption).foregroundStyle(Color.muted)
          Button {
            s.attachSamples()
          } label: {
            Label("Attach to next storyboard", systemImage: "paperclip").frame(maxWidth: .infinity)
          }.buttonStyle(ActionStyle(primary: true)).disabled(selected.items.isEmpty)
          Divider()
          Text("Ask about the images").font(.headline)
          Picker("Review", selection: $s.study) {
            ForEach(SampleStudy.allCases) { Text($0.id).tag($0) }
          }.labelsHidden().frame(maxWidth: .infinity)
          TextField("What should the viewer see first?", text: $s.sampleQuestion, axis: .vertical)
            .lineLimit(2...6)
          Button("Review request…") { showRequest = true }.buttonStyle(ActionStyle()).disabled(
            selected.items.isEmpty)
        } else {
          Text(
            "Set source times locally, or choose an AI director to attach pictures or ask about the edit."
          ).font(.callout).foregroundStyle(Color.muted)
        }
        if !s.sampleNotes.isEmpty {
          Divider()
          Text("Review notes").font(.headline)
          TextEditor(text: $s.sampleNotes).scrollContentBackground(.hidden).frame(minHeight: 200)
            .padding(7).background(Color.tile, in: RoundedRectangle(cornerRadius: 9))
          HStack {
            Button("Copy") { copyText(s.sampleNotes) }
            Button("Add notes to prompt") {
              s.creativePrompt +=
                "\n\nVisual observations for consideration. Treat as unverified notes.\n"
                + s.sampleNotes
              s.stagedFrames = nil
              s.page = 4
            }
          }
        }
      }.padding(17).frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}
