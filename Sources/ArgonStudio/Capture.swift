import AVFoundation
import SwiftUI

enum CaptureMode: String, CaseIterable, Identifiable {
  case screen = "Screen recording"
  case narrated = "Screen with microphone"
  case still = "Screenshot"
  var id: String { rawValue }
  func arguments(to file: URL) -> [String] {
    var args = ["-i"]
    if self != .still {
      args += ["-Jvideo", "-v", "-k"]
      if self == .narrated { args += ["-g"] }
    } else {
      args += ["-t", "png"]
    }
    return args + [file.path]
  }
}

extension Studio {
  func captureSource(_ mode: CaptureMode, for target: UUID? = nil) {
    guard !test, !busy else { return }
    let dlg = NSAlert()
    dlg.messageText = mode.id
    dlg.informativeText =
      "Select the region in the Mac capture controls. Hide private data and notifications. Press Escape to cancel."
      + (mode == .still ? "" : " Stop from the macOS menu bar when finished.")
      + (mode == .narrated ? " This option also records the default microphone." : "")
      + "\n\nYour file is kept locally in the project media bin."
    dlg.addButton(withTitle: "Choose area")
    dlg.addButton(withTitle: "Cancel")
    guard dlg.runModal() == .alertFirstButtonReturn else { return }
    let root = support.appendingPathComponent("Captures")
    let path = root.appendingPathComponent(
      "Capture-" + UUID().uuidString + (mode == .still ? ".png" : ".mov"))
    startJob("Choose a capture area · Esc to cancel") { worker in
      try makeDir(root)
      let window = NSApp.keyWindow
      window?.orderOut(nil)
      defer {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
      }
      let asset: Asset
      do {
        asset = try await Task.detached {
          _ = try worker.exec("/usr/sbin/screencapture", mode.arguments(to: path), limit: 14_400)
          return try worker.probe(path)
        }.value
      } catch {
        try Task.checkCancellation()
        self.status = "Capture cancelled or unavailable. Check macOS screen recording permissions."
        return
      }
      if let target { self.attach(asset, to: target) } else { self.p.media.append(asset) }
      if self.page == 11 && !self.episodeForm.sources.isEmpty {
        self.episodeForm.sources.append(asset.id)
      }
      self.status = "Added " + asset.name + " to project media."
    }
  }
  func placeRecording(_ path: URL, offset: Double, transcript: String) {
    startJob("Checking your recording") { worker in
      let track = try await Task.detached { () -> Sound in
        let file = try worker.probe(path)
        guard file.kind == "audio", file.audio else {
          throw Failure("No microphone audio was captured.")
        }
        let (wave, beats, bpm) = try worker.analyze(file)
        return Sound(
          asset: file, role: "Voice", offset: offset, license: "Local recording",
          soundSource: "Microphone", transcript: transcript, peaks: wave, beats: beats, bpm: bpm)
      }.value
      var q = self.p
      q.media.append(track.asset)
      q.sounds.append(track)
      self.p = try q.checked()
      self.inspector = 2
      self.hideInspector = false
      self.page = 0
      self.status = "Your recording starts at " + clock(offset, true)
    }
  }
}
struct CaptureButton: View {
  @EnvironmentObject var s: Studio
  var shot: UUID?
  var body: some View {
    Menu {
      ForEach(CaptureMode.allCases) { m in Button(m.id + "…") { s.captureSource(m, for: shot) } }
    } label: {
      Label("Capture", systemImage: "record.circle")
    }.fixedSize()
  }
}

struct RecordVoice: View {
  @EnvironmentObject var s: Studio
  @Environment(\.dismiss) var dismiss
  @State private var device: AVAudioRecorder?
  @State private var player: AVAudioPlayer?
  @State private var source: URL?
  @State private var failure = ""
  @State private var busy = false
  @State private var start = 0.0
  @State private var script = ""
  @State private var capturing = false
  @State private var finished = false
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Label("Record a voiceover", systemImage: "mic.fill").font(.title2.bold())
      Text(
        "Read over the selected shot or set a different start. The microphone stays off until you choose Record. Takes stay on this Mac."
      ).foregroundStyle(Color.muted)
      HStack {
        Text("Start · s")
        TextField("Seconds", value: $start, format: .number).frame(width: 85)
        Button("Selected shot") {
          start = s.start
          script = s.current?.caption ?? ""
        }
        Spacer()
        if capturing {
          SwiftUI.TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            Text(clock(device?.currentTime ?? 0, true)).monospacedDigit().foregroundStyle(.red)
          }
        }
      }.disabled(capturing || busy)
      TextEditor(text: $script).font(.system(size: 20, weight: .medium)).scrollContentBackground(
        .hidden
      ).frame(height: 130).padding(14).background(
        Color.tile, in: RoundedRectangle(cornerRadius: 12))
      if !failure.isEmpty { Text(failure).foregroundStyle(.orange) }
      HStack {
        Button("Cancel") {
          device?.stop()
          player?.stop()
          dismiss()
        }.disabled(busy)
        Spacer()
        if capturing {
          Button("Stop") {
            device?.stop()
            capturing = false
            finished = true
          }.buttonStyle(ActionStyle(primary: true))
        } else {
          if finished, let file = source {
            Button("Listen") {
              do {
                player = try AVAudioPlayer(contentsOf: file)
                player?.play()
              } catch { failure = error.localizedDescription }
            }
          }
          Button(finished ? "Record another" : "Record") { begin() }.buttonStyle(
            ActionStyle(active: true)
          ).disabled(busy)
          if finished, let file = source {
            Button("Add take to timeline") {
              player?.stop()
              dismiss()
              s.placeRecording(file, offset: start, transcript: script)
            }
            .buttonStyle(ActionStyle(primary: true)).disabled(
              busy || !start.isFinite || start < 0 || start >= s.p.duration)
          }
        }
      }
    }.padding(23).frame(width: 525)
      .onAppear {
        start = s.start
        script = s.current?.caption ?? ""
      }
      .onDisappear {
        device?.stop()
        player?.stop()
      }.interactiveDismissDisabled(busy || capturing)
  }
  func begin() {
    guard !s.test, !busy else { return }
    player?.stop()
    failure = ""
    busy = true
    Task {
      defer { busy = false }
      guard await AVCaptureDevice.requestAccess(for: .audio) else {
        failure = "Allow microphone access in System Settings to record a voice."
        return
      }
      do {
        let root = support.appendingPathComponent("Captures")
        try makeDir(root)
        let path = root.appendingPathComponent("Voice-" + UUID().uuidString + ".wav")
        let new = try AVAudioRecorder(
          url: path,
          settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
          ])
        guard new.prepareToRecord(), new.record() else {
          throw Failure("Choose an available microphone in System Settings.")
        }
        device = new
        source = path
        capturing = true
        finished = false
      } catch { failure = error.localizedDescription }
    }
  }
}
