import AVKit
import AppKit
import SwiftUI

@main @MainActor final class Application: NSObject, NSApplicationDelegate {
  static let shared = Application()
  var window: NSWindow!
  var studio: Studio!
  private var pendingDocument: URL?
  func application(_ sender: NSApplication, open urls: [URL]) {
    guard let file = urls.first(where: { $0.isFileURL && $0.pathExtension.lowercased() == "argon" })
    else { return }
    guard let studio else {
      pendingDocument = file
      return
    }
    guard !studio.test else { return }
    if studio.busy {
      studio.error = "Finish the active task before opening another project."
      return
    }
    window.makeKeyAndOrderFront(nil)
    studio.loadDocument(file)
    if urls.count > 1 {
      studio.status = "Opened the first document. Use File → Open for another project."
    }
  }
  static func main() {
    if CommandLine.arguments.dropFirst().first == "--studio" {
      exit(StudioCLI.run(Array(CommandLine.arguments.dropFirst(2))))
    }
    let app = NSApplication.shared
    app.delegate = shared
    app.setActivationPolicy(.regular)
    app.run()
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    if studio.busy || studio.rendering != nil {
      let alert = NSAlert()
      alert.messageText = "Stop active tasks and quit?"
      alert.informativeText =
        "Unfinished exports will be lost. Remote jobs may continue and incur charges."
      alert.addButton(withTitle: "Keep working")
      alert.addButton(withTitle: "Quit")
      if alert.runModal() == .alertFirstButtonReturn { return .terminateCancel }
    }
    if !studio.test && studio.dirty {
      do { try studio.flush() } catch {
        let alert = NSAlert()
        alert.messageText = "Could not save the current project"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "Keep working")
        alert.addButton(withTitle: "Quit without saving")
        if alert.runModal() == .alertFirstButtonReturn { return .terminateCancel }
      }
    }
    return .terminateNow
  }
  func applicationWillTerminate(_ note: Notification) {
    if !studio.test { try? studio.flush() }
    studio.stop()
    studio.renderRunner?.cancel()
    studio.invalidate()
  }
  func applicationDidFinishLaunching(_ note: Notification) {
    let tutorialDemo = CommandLine.arguments.contains("--studio-tutorial-check")
    let check = tutorialDemo || CommandLine.arguments.contains("--studio-check")
    studio = Studio(test: check)
    let host = NSHostingView(rootView: Root().environmentObject(studio))
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1430, height: 885),
      styleMask: [.titled, .resizable, .closable, .miniaturizable], backing: .buffered, defer: false
    )
    window.title = tutorialDemo ? "Argon Studio · Isolated test session" : "Argon Studio"
    window.titlebarAppearsTransparent = true
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .darkAqua)
    window.backgroundColor = NSColor(calibratedWhite: 0.11, alpha: 1)
    window.contentView = host
    window.minSize = NSSize(width: 1100, height: 750)
    let screen = (NSScreen.main?.visibleFrame.size ?? CGSize(width: 1440, height: 900))
    window.setContentSize(
      NSSize(width: min(screen.width - 25, 1520), height: min(screen.height - 45, 940)))
    window.center()
    window.setFrameAutosaveName(check ? "Test Window" : "Studio Window")
    menu()
    window.makeKeyAndOrderFront(nil)
    if tutorialDemo {
      studio.openTutorial(CommandLine.arguments.contains("--fa"))
    } else if check {
      Task { await self.check(host) }
    } else {
      NSApp.activate(ignoringOtherApps: true)
      if let pending = pendingDocument {
        pendingDocument = nil
        application(NSApp, open: [pending])
      }
    }
  }
  func check(_ v: NSView) async {
    do {
      guard studio.library.count >= 419,
        studio.library.allSatisfy({
          $0.demo.beats.count == 3 && $0.poster != nil && $0.movie != nil
        })
      else { throw Failure("Missing creative library") }
      let dir = URL(fileURLWithPath: CommandLine.arguments.last!)
      studio.checkFolder = dir
      for i in 0...24 {
        if i == 6 {
          studio.setBoard(
            Storyboard.local("یک ریلز ۱۵ ثانیه‌ای فارسی از غروب با رنگ گرم بساز", project: studio.p))
          precondition(studio.p.storyboard?.ratio == "9:16" && studio.p.storyboard?.length == 15)
          studio.creativePrompt = studio.p.storyboard!.brief
          studio.sourceMode = 2
        } else if i == 20 {
          studio.openEpisode(.demo)
          studio.episodeForm = ContentBrief(
            kind: .demo, subject: "A board in three steps", opening: "Start with the finished cut.",
            facts: "Open your project.\nChoose a clip.\nAdd a caption.",
            closing: "Try it on your next edit.", runtime: 20, ratio: "16:9",
            audience: "Independent creators", narrate: false, effects: true)
        } else if i == 21 {
          studio.makeEpisode(false)
          guard studio.p.storyboard?.shots.count == 5 else {
            throw Failure("Episode was not prepared.")
          }
        } else if i == 22 {
          let original = studio.p
          let effectURL = dir.appendingPathComponent("Check-\(UUID()).wav")
          try Runner.effect("Soft tap", seconds: 0.22).data.write(to: effectURL)
          let effectAsset = try Runner().probe(effectURL)
          var testCut = original
          testCut.sounds = [
            Sound(asset: effectAsset, role: "Effect", generatedCue: UUID()),
            Sound(asset: effectAsset, role: "Effect"),
          ]
          testCut.media.append(effectAsset)
          studio.p = testCut
          studio.boardTimeline(append: false)
          precondition(
            studio.p.sounds.map(\.id) == [testCut.sounds[1].id]
              && studio.p.media.contains(effectAsset))
          studio.p = original
          studio.boardTimeline(append: false)
          precondition(studio.page == 10 && studio.p.fit && studio.cueList.count == 2)
          studio.planEffects = true
          studio.openSound(captions: studio.p.visibleCaptions)
          studio.p.soundNotes =
            "A calm voice for the walkthrough. Add a soft tap on each action and leave the opening quiet."
          studio.voiceOptions.service = .router
          studio.soundModel = "Codex"
          guard studio.cueList.count == 7 else { throw Failure("Sound draft incomplete.") }
          print("Project use cases, sound cues and screen framing OK")
        } else if i == 23 {
          let tour = resources.appendingPathComponent("Prompts/media/studio-feature-demo.mp4")
          let media = try Runner().probe(tour)
          studio.p.media.append(media)
          studio.openFrames()
          studio.makeSamples(media, from: 1, to: 24, count: 8, recognize: false)
          while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
          guard studio.sourceSamples.count == 8 else {
            throw Failure("Sampling failed · " + (studio.error ?? "no samples"))
          }
          for n in [1, 3, 5] { studio.toggleFrame(studio.sourceSamples[n].id) }
          studio.sampleID = studio.sourceSamples[3].id
          studio.creativeModel = "Codex"
          guard studio.requestFrames.items.isEmpty && studio.reviewedFrames.items.count == 3 else {
            throw Failure("Unexpected automatic upload")
          }
          studio.attachSamples()
          precondition(
            studio.directorRequest.contains("Image 2 = source 1")
              && studio.requestFrames.pictures.count == 3)
          studio.creativeModel = "OpenRouter"
          precondition(studio.requestFrames.pictures.isEmpty)
          studio.openFrames()
          studio.creativeModel = "Codex"
          studio.sampleQuestion = "Which frame makes the result clear first?"
          print("Explicit attachments, sample scoping and visual review OK")
        } else if i == 24 {
          let screen = studio.p.media.first { $0.name.hasSuffix("studio-feature-demo.mp4") }!
          studio.p.clips[0].asset = screen
          studio.p.clips[0].caption = ""
          studio.p.clips[0].start = 5
          studio.choose(0)
          studio.p.burn = false
          studio.openDrawing()
          while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
          guard studio.drawing.guide != nil else {
            throw Failure("Guide unavailable · " + (studio.error ?? ""))
          }
          studio.drawing.apply(.guide, at: InkPoint(0.54, 0.45))
          studio.drawing.index = 8
          studio.drawing.add(copy: true)
          precondition(studio.drawing.book.cels.count == 13)
          studio.drawing.undo(false)
          precondition(studio.drawing.book.cels.count == 12)
          studio.drawing.index = 9
        } else if i >= 18 {
          studio.page = 9
          studio.community.load()
          while studio.community.syncing { try await Task.sleep(nanoseconds: 50_000_000) }
          guard let snapshot = studio.community.snapshot, snapshot.catalog.library.count >= 419,
            snapshot.catalog.styles.count >= 40
          else { throw Failure("Missing community catalog") }
          if i == 19 {
            studio.community.group = "Persian hooks"
            studio.community.chosen = "persian-mistake"
            let card = snapshot.catalog.styles.first { $0.id == "orbit-identity" }!
            _ = try await studio.community.io.asset(card, video: true, source: nil)
            print("Offline Community Prompts and custom video OK")
          }
        } else if i == 17 {
          studio.p.tag(studio.p.media[0], text: "hero, eclipse")
          studio.manage("Assets")
        } else if i >= 14 {
          if i == 14 {
            studio.p.variants = CutVariant.drafts(
              topic: "Earth", persian: false, goal: "Discussion")
            studio.p.metrics = [
              Metric(label: "Demo · Opening A", views: 1120, shares: 47, seconds: 7),
              Metric(label: "Demo · Opening B", views: 950, shares: 56, seconds: 11),
            ]
            studio.variantCovers(studio.p.variants)
            while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
            guard studio.testFrames.count == 3 else {
              throw Failure(studio.error ?? "Missing variant frames.")
            }
            let jobs = try studio.prepareJobs(
              DeliveryRecipe.presets[3], variants: studio.p.variants, folder: dir)
            precondition(
              jobs.count == 9 && jobs[0].project.ratio == "9:16" && jobs[1].project.ratio == "4:5"
                && jobs[2].project.ratio == "16:9")
            studio.recipe = DeliveryRecipe.presets[3]
          }
          studio.deliverySection = ["Versions", "Workflows", "Results"][i - 14]
          studio.manage("Delivery")
        } else if i == 13 {
          studio.openLanguages()
        } else if i == 12 {
          studio.page = 0
          studio.choose(2)
          studio.guide = PlatformGuide.all[1]
          studio.overlayGuide = true
          studio.p.ratio = "9:16"
          studio.p.position = 0.66
          studio.fitCaptions()
          studio.inspector = 1
        } else if i == 11 {
          studio.openMotion()
        } else if i > 6 {
          if i == 7 {
            var sample = Project.demo()
            sample.brandName = "Orbital"
            sample.phase = "Editing"
            sample.brief =
              "Travel from the launch pad to the edge of our solar system in 30 seconds."
            sample.tasks = [Commitment(title: "Review opening shot", destination: "Shorts")]
            sample.cast = [
              Persona(
                name: "Mission lead", silhouette: "Reflective helmet and a gold-tinted visor.",
                wardrobe: "White flight suit with dark blue gloves.", reference: sample.media[1].id)
            ]
            studio.p = sample
            try studio.flush()
            try studio.store.write(sample.asKit, id: UUID(), kind: .brand)
            var mini = sample.copyForReuse(title: "Ice & light")
            mini.clips = [mini.clips[3]]
            mini.ratio = "9:16"
            mini.phase = "Review"
            try studio.store.write(mini, id: UUID())
            try studio.store.write(
              mini, id: UUID(), kind: .version, title: "Short opening", owner: studio.activeID)
            mini.name = "Northern skies"
            mini.clips = [sample.clips[5]]
            mini.phase = "Ready"
            try studio.store.write(mini, id: UUID())
          }
          studio.manage(["Projects", "Brand kits", "Characters", "Calendar"][i - 7])
        } else {
          studio.page = i
        }
        try await Task.sleep(nanoseconds: 700_000_000)
        v.layoutSubtreeIfNeeded()
        guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else {
          throw Failure("Snapshot failed")
        }
        v.cacheDisplay(in: v.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(
          to: dir.appendingPathComponent("Native-\(i).png"))
      }
      studio.commitDrawing(asCopy: false, edge: 270)
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      guard let layer = studio.p.layers.last, layer.asset?.drawing?.name == "Draw an arrow" else {
        throw Failure(studio.error ?? "Drawing missing.")
      }
      studio.openDrawing(layer: layer)
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      studio.drawing.apply(.click, at: InkPoint(0.45, 0.32))
      studio.commitDrawing(asCopy: false, edge: 270)
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      precondition(
        studio.p.layers.last?.id == layer.id
          && studio.p.layers.last?.asset?.drawing?.name == "Click pulse")
      print("Drawing editor, transparency guide, undo and replacing one layer OK")
      let localFX = studio.cueList.filter { $0.kind == .effect }
      studio.submitSounds(localFX, options: studio.voiceOptions, requests: [:])
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      guard studio.p.sounds.count == 2,
        studio.p.sounds.allSatisfy({ $0.role == "Effect" && !$0.peaks.isEmpty })
      else { throw Failure(studio.error ?? "Effects missing.") }
      studio.submitSounds([localFX[1]], options: studio.voiceOptions, requests: [:])
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      precondition(studio.p.sounds.count == 2)
      print("Sound studio generates and replaces an individual effect")
      studio.p = Project.demo()
      let sample = MachineSample()
      guard sample.memory > 0, sample.free > 0 else { throw Failure("System sample unavailable") }
      print("System metrics OK · GPU", sample.gpu, sample.percent as Any)
      for kit in EngineKit.allCases {
        let data = try kit.payload(studio.p, edge: 540, seconds: 1, samples: 3)
        let dst = dir.appendingPathComponent(UUID().uuidString)
        try kit.export(dst, code: kit.code, config: data, buildWith: nil)
        guard fm.fileExists(atPath: dst.appendingPathComponent(kit.entry).path) else {
          throw Failure("Kit missing code")
        }
      }
      print("Engine project generation OK")
      studio.overlayGuide = false
      studio.p.ratio = "16:9"
      let cache = QuickPlayer()
      await cache.refresh(project: studio.p, shot: 1)
      guard let preview = cache.view, preview.isMuted else {
        throw Failure("Shot proxy failed · " + cache.issue)
      }
      for _ in 0..<60 where preview.currentItem?.status != .readyToPlay {
        try await Task.sleep(nanoseconds: 50_000_000)
      }
      guard preview.currentItem?.status == .readyToPlay else {
        throw Failure(
          "Preview cannot play · "
            + (preview.currentItem?.error?.localizedDescription ?? "AVPlayer not ready"))
      }
      cache.clear()
      print("Muted live shot loop OK")
      for layout in EditingLayout.defaults {
        studio.applyLayout(layout)
        let size = layout.sizes(
          1100, height: 620, mediaHidden: layout.hideMedia, inspectorHidden: layout.hideInspector)
        precondition(size.media + size.inspector <= 650 && size.track >= 180)
      }
      studio.workspaceLayout.timelineFirst = true
      studio.saveLayout("Testing", asDefault: false)
      precondition(studio.customLayouts.count == 1 && studio.customLayouts[0].timelineFirst)
      studio.removeLayout("Testing")
      studio.applyLayout(EditingLayout.defaults[0])
      studio.seek(7.25)
      precondition(studio.selection == 2 && studio.currentTime == 7.25)
      studio.splitHere()
      precondition(studio.p.clips[2].seconds == 1.25 && studio.p.clips.count == 7)
      studio.undo()
      precondition(studio.p.clips.count == 6)
      print("Layout presets, timeline seek and split at exact frame OK")
      studio.choose(2)
      studio.page = 0
      studio.inspector = 1
      studio.splitHere()
      precondition(studio.p.clips.count == 7)
      studio.undo()
      precondition(studio.p.clips.count == 6)
      studio.redo()
      precondition(studio.p.clips.count == 7)
      var q = Project.demo()
      q.clips = Array(q.clips.prefix(1))
      q.clips[0].seconds = 0.9
      let jobs = (0..<2).map { i in
        OutputJob(
          project: q, folder: dir.appendingPathComponent(UUID().uuidString), all: ["16:9"],
          size: 360, loopSeconds: i == 0 ? 0.15 : nil, titleCard: i == 0 ? "Opening A" : nil)
      }
      studio.queue = jobs
      studio.processQueue()
      while studio.rendering != nil { try await Task.sleep(nanoseconds: 100_000_000) }
      guard studio.renderLog.count == 2, studio.renderLog.allSatisfy({ $0.hasPrefix("Complete") })
      else { throw Failure(studio.renderLog.joined()) }
      for job in jobs {
        let review = try String(
          contentsOf: job.folder.appendingPathComponent("Video-16x9.review.txt"), encoding: .utf8)
        precondition(review.contains("Review notes"))
      }
      for suffix in ["loop.mp4", "loop.srt", "title.jpg"] {
        guard
          fm.fileExists(atPath: jobs[0].folder.appendingPathComponent("Video-16x9." + suffix).path)
        else { throw Failure("Missing delivery " + suffix) }
      }
      print("Render queue, 9 variant targets, title, loop and review reports OK")
      studio.compare()
      while studio.busy { try await Task.sleep(nanoseconds: 100_000_000) }
      guard studio.comparisons.count == 2 else { throw Failure(studio.error ?? "A/B test failed") }
      studio.showing = false
      studio.page = 0
      studio.animatic("First shot\nنمای دوم")
      precondition(studio.p.clips.count == 2)
      let folder = dir.appendingPathComponent(UUID().uuidString)
      try studio.p.package(at: folder)
      let audit = try JSONDecoder().decode(
        Project.self, from: Data(contentsOf: folder.appendingPathComponent("Project.argon")))
      precondition(audit.clips.count == 2)
      print("A/B frame render, animatic and portable archive OK")
      studio.history.add("Test", "سلام", "Demo")
      precondition(studio.history.read("سلام").count == 1)
      studio.openTutorial(true)
      while studio.busy { try await Task.sleep(nanoseconds: 100_000_000) }
      guard studio.p.clips.count == 6, studio.p.layers.count == 6, studio.p.sounds.count == 6,
        studio.p.soundDraft?.count == 12,
        studio.p.layers.allSatisfy({ $0.marker != nil }), studio.live
      else {
        throw Failure(studio.error ?? "Local tutorial did not open.")
      }
      let before = studio.p
      studio.move(1)
      precondition(studio.p.layers[0].start == 5.0)
      studio.undo()
      precondition(studio.p == before)
      studio.choose(0)
      for _ in 0..<80 {
        if studio.livePlayer != nil { break }
        try await Task.sleep(nanoseconds: 100_000_000)
      }
      try await Task.sleep(nanoseconds: 400_000_000)
      v.layoutSubtreeIfNeeded()
      guard let snapshot = v.bitmapImageRepForCachingDisplay(in: v.bounds) else {
        throw Failure("Tutorial snapshot failed.")
      }
      v.cacheDisplay(in: v.bounds, to: snapshot)
      try snapshot.representation(using: .png, properties: [:])!.write(
        to: dir.appendingPathComponent("Native-25.png"))
      guard let player = studio.livePlayer else {
        throw Failure(studio.error ?? "No tutorial proxy.")
      }
      for _ in 0..<60 {
        if player.currentItem?.status == .readyToPlay && player.currentTime().seconds > 0.08 {
          break
        }
        try await Task.sleep(nanoseconds: 50_000_000)
      }
      guard let item = player.currentItem, item.status == .readyToPlay,
        player.currentTime().seconds > 0.08
      else {
        throw Failure("Tutorial playback did not advance.")
      }
      let generator = AVAssetImageGenerator(asset: item.asset)
      let frame = try await generator.image(at: player.currentTime()).image
      guard frame.width >= 240 && frame.height > frame.width else {
        throw Failure("Tutorial frame missing.")
      }
      try NSBitmapImageRep(cgImage: frame).representation(using: .png, properties: [:])!.write(
        to: dir.appendingPathComponent("Native-25-frame.png"))
      studio.task = "Plan edit"
      studio.draft = "Shot 3, screen detail, focus 80% 50%, zoom 4x"
      studio.reviewOnDevice()
      guard studio.plan?.shots[2].detail?.magnification == 4, studio.p == before else {
        throw Failure(studio.error ?? "Local edit did not stage correctly.")
      }
      studio.addPointer(.guide)
      while studio.busy { try await Task.sleep(nanoseconds: 100_000_000) }
      guard studio.p.layers.count == 6,
        studio.p.layers.last?.asset?.drawing?.name == InkPreset.guide.id
      else {
        throw Failure(studio.error ?? "Pointer replacement failed.")
      }
      print(
        "Tutorial, live detail preview, shot-bound pointers, moved cues and drawing replacement OK")
      studio.keys.insert(Provider.router.id)
      studio.p.allowed = [Provider.router.id]
      let isolated = Client(
        provider: .router, config: Config(.router), key: "isolated-offline-test")
      let answer = try await studio.metered(isolated, "Storyboard", estimate: 0.24, characters: 140)
      { api in
        await api.report(["usage": ["total_tokens": 70, "cost": 0.013]])
        return "Confirmed"
      }
      do {
        let _: String = try await studio.metered(
          isolated, "Translate", estimate: 0.05, characters: 40
        ) { _ in
          throw Failure("Simulated transport error")
        }
        preconditionFailure("A failed request was marked complete")
      } catch {}
      do {
        let _: String = try await studio.metered(isolated, "Write", estimate: 1000, characters: 2) {
          _ in
          preconditionFailure("A request over budget was allowed to run")
        }
        preconditionFailure("Missing budget error")
      } catch {}
      let spent = try studio.store.usage(studio.activeID)
      precondition(
        answer == "Confirmed" && spent.count == 2 && spent[0].status == .uncertain
          && spent[1].usage.total == 70)
      precondition(abs(studio.p.spend - 0.29) < 0.000001)
      for i in [0, 2] {
        let sheet = NSHostingView(rootView: UsageMonitor(section: i).environmentObject(studio!))
        sheet.frame = CGRect(x: 20, y: 20, width: 860, height: 600)
        v.addSubview(sheet)
        try await Task.sleep(nanoseconds: 350_000_000)
        sheet.layoutSubtreeIfNeeded()
        guard let rep = sheet.bitmapImageRepForCachingDisplay(in: sheet.bounds) else {
          throw Failure("Missing usage screen")
        }
        sheet.cacheDisplay(in: sheet.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(
          to: dir.appendingPathComponent("Native-\(26+i).png"))
        sheet.removeFromSuperview()
      }
      print("Mocked successful, uncertain and over-budget requests and usage screens OK")
      func screen(_ index: Int) async throws {
        try await Task.sleep(nanoseconds: 500_000_000)
        v.layoutSubtreeIfNeeded()
        guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else {
          throw Failure("Native snapshot unavailable.")
        }
        v.cacheDisplay(in: v.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(
          to: dir.appendingPathComponent("Native-\(index).png"))
      }
      let mock = ReadTool(
        service: "Example", method: "releaseLog", summary: "Recent published releases.",
        schema: #"{"type":"object","required":["project","limit"]}"#)
      studio.session.inventory = [mock]
      studio.mcpChoice = mock
      studio.mcpExpanded = true
      studio.providerChoice = .codexCLI
      studio.page = 2
      studio.mcpBrief = "Get the last 3 releases for Orbit."
      studio.mcpArguments = #"{"project":"Orbit","limit":3}"#
      studio.mcpResponse = "New drawing tools. Private draft text."
      studio.mcpExcerpt = "New drawing tools."
      try await screen(27)
      studio.stageMCPReference()
      precondition(
        studio.page == 4 && studio.creativePrompt.contains("New drawing tools.")
          && !studio.creativePrompt.contains("Private draft text.") && studio.mcpExcerpt.isEmpty)
      studio.mcpChoice = nil
      precondition(studio.mcpArguments == "{}" && studio.mcpResponse.isEmpty)
      print("MCP review, manual excerpt and tool change OK")
      let bundled = try studio.extensions.list()
      guard bundled.items.count >= 9, bundled.skipped == 0 else {
        throw Failure("Missing extension files.")
      }
      studio.page = 14
      try await screen(29)
      studio.extensionID = "numbers-to-motion"
      try await screen(30)
      let clipCount = studio.p.clips.count
      for item in bundled.items {
        let ext = item.manifest
        if ext.target == .engine { continue }
        let original = studio.p
        try studio.stageExtension(ext, values: ext.samples)
        guard !studio.busy, studio.p.clips.count == clipCount, !studio.showing else {
          throw Failure("Unexpected extension action.")
        }
        switch ext.target {
        case .director: precondition(studio.page == 4 && !studio.creativePrompt.isEmpty)
        case .reference:
          precondition(studio.page == 2 && studio.mcpChoice == nil && !studio.mcpBrief.isEmpty)
        case .motion: precondition(studio.page == 7 && studio.animation == ext.motion)
        case .delivery: precondition(studio.page == 6 && studio.deliverySection == "Workflows")
        case .sound: precondition(studio.page == 10 && !(studio.p.soundNotes ?? "").isEmpty)
        case .edit: precondition(studio.page == 0 && studio.plan != nil && studio.p == original)
        case .engine: break
        }
      }
      studio.extensionID = "build-progress"
      studio.page = 14
      try await screen(31)
      studio.importFiles([resources.appendingPathComponent("Engines/Progress.mp4")])
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      guard studio.p.clips.count == clipCount + 1, let result = studio.p.clips.last,
        !result.asset.audio, abs(result.seconds - 3) < 0.01
      else { throw Failure("Engine sample did not import.") }
      print("Bundled extension routing, native proposal review and external job import OK")
      studio.new(.demo())
      studio.manage("Characters")
      try await screen(32)
      studio.generateGuide(name: "Sprig", palette: 0)
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      guard let guide = studio.p.cast.first, guide.poses?.count == 2, studio.page == 15 else {
        throw Failure(studio.error ?? "Guide creation failed.")
      }
      let state = studio.castEdit
      for (n, pose) in guide.artworkOptions.enumerated() {
        state.shots = [studio.p.clips[n].id]
        state.poseID = pose.id
        state.scale = 0.31
        state.position = n == 1 ? .right : .left
        studio.linkArtwork(guide)
      }
      state.shots = Set(studio.p.clips.prefix(3).map(\.id))
      studio.proveCast(guide)
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      guard let table = state.proof, table.takes.count == 3, state.send.isEmpty else {
        throw Failure(studio.error ?? "Continuity sheet failed.")
      }
      state.send = [table.takes[1].id]
      state.question =
        "Check the leaves and accent colors. Does the character hide important details?"
      studio.creativeModel = "Codex"
      try await screen(33)
      studio.p.clips[0].grade = "Borealis"
      precondition(state.proof == nil && state.send.isEmpty)
      studio.undo()
      precondition(studio.p.artworkWarnings.isEmpty && studio.p.layers.count == 3)
      let reference = studio.p.media.first { $0.id == guide.reference }!
      let shotTotal = studio.p.clips.count
      studio.prepareArtwork(guide, source: reference)
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      guard let input = studio.artworkInput, input.source == reference, input.bytes.count > 1000,
        !input.portrait, studio.task == "Image to video", studio.provider == .runway,
        studio.p.clips.count == shotTotal
      else { throw Failure(studio.error ?? "Pose input missing.") }
      try await screen(34)
      studio.route(.codexCLI, "Write", "")
      precondition(studio.artworkInput == nil)
      print(
        "Guide creation, pose assignment, local review, invalidation, animation input and undo OK")
      let firstScreen = try Runner().probe(resources.appendingPathComponent("Tutorial/guide.jpg"))
      let secondScreen = try Runner().probe(
        resources.appendingPathComponent("Tutorial/continuity.jpg"))
      var steps = Project()
      steps.name = "Screen workshop"
      steps.brandName = "Argon Studio"
      steps.media = [firstScreen, secondScreen]
      steps.storyboard = Storyboard(
        brief: "Teach the character workflow.", title: "A familiar guide", ratio: "9:16",
        shots: [
          ShotIdea(
            title: "Choose a palette", caption: "Create your first guide.", keywords: "",
            seconds: 3, assetID: firstScreen.id, voiceover: "Give your guide three expressions.",
            focusLabel: "Create three poses"),
          ShotIdea(
            title: "Link your drawing", caption: "Pick the right pose.", keywords: "", seconds: 3,
            assetID: secondScreen.id, voiceover: "Choose the right pose for each step.",
            focusLabel: "Link to 3 shots"),
          ShotIdea(
            title: "Review the cut", caption: "Check your colors.", keywords: "", seconds: 3,
            assetID: secondScreen.id, voiceover: "Compare every shot with the original.",
            focusLabel: "Render frames"),
        ])
      studio.new(steps)
      let sourceProject = studio.activeID
      studio.openScreenCut()
      guard let assembly = studio.screenSession else { throw Failure("No screen workshop.") }
      assembly.cut.addClicks = true
      studio.scanScreens(assembly, all: true)
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      guard assembly.cut.focusedCount == 3, assembly.cut.unresolved == 0,
        assembly.matches.count > 0
      else { throw Failure(studio.error ?? "Control search failed.") }
      try await screen(35)
      studio.applyScreenCut(assembly)
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      guard studio.activeID != sourceProject, studio.p.clips.count == 3, studio.p.layers.count == 3,
        studio.p.soundDraft?.count == 6, studio.p.sounds.count == 3, studio.p.allowed.isEmpty,
        let previous = studio.current?.detail
      else { throw Failure(studio.error ?? "First cut failed.") }
      studio.live = false
      studio.openScreenCut(single: previous)
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      guard let search = studio.screenSession, let image = search.result else {
        throw Failure(studio.error ?? "Frame read failed.")
      }
      search.query = "Characters"
      guard let characters = search.matches.first else { throw Failure("Missing label.") }
      search.selectLabel(characters)
      try await screen(36)
      studio.applyScreenCut(search)
      precondition(
        studio.page == 0 && studio.current?.detail != previous && studio.screenSession == nil
          && image.labels.count > 3)
      studio.undo()
      precondition(studio.current?.detail == previous)
      print("Local Vision, three automatic close-ups, per-shot selection, new project and undo OK")
      studio.page = 12
      studio.openMasks(firstScreen)
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      guard let masking = studio.maskSession, masking.frame != nil, studio.page == 17 else {
        throw Failure(studio.error ?? "Mask review could not load.")
      }
      studio.showMaskSource(masking, 0, recognize: true)
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      guard let hit = masking.candidates.first(where: { $0.text.lowercased().contains("poses") })
      else {
        throw Failure(studio.error ?? "Visible label was missed.")
      }
      masking.addLabel(hit)
      masking.files[0].append(ScreenMask(CGRect(x: 0.41, y: 0.035, width: 0.18, height: 0.055)))
      masking.filter = "poses"
      try await screen(37)
      studio.addMaskSource(masking, asset: secondScreen)
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      masking.copyMasks()
      precondition(masking.ready && masking.files.count == 2)
      studio.renderMasks(masking)
      while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
      guard masking.review && !masking.canUse else {
        throw Failure(studio.error ?? "Missing review step.")
      }
      try await screen(38)
      masking.inspected = Set(masking.copies.map(\.id))
      studio.useMasks(masking)
      precondition(
        studio.p.allowed.isEmpty && studio.p.clips.count == 2 && studio.p.media == masking.copies
          && !studio.p.media.contains(firstScreen) && !studio.p.media.contains(secondScreen)
          && studio.sourceSamples.isEmpty)
      print(
        "Local masks, label selection, multiple sources, encoded review and isolated project OK")
      print(
        "NATIVE CHECK PASS \(studio.library.count) entries, native screens, undo/redo and journal")
      exit(0)
    } catch {
      print(error.localizedDescription)
      exit(1)
    }
  }
  func menu() {
    let main = NSMenu()
    func submenu(_ name: String) -> NSMenu {
      let top = main.addItem(withTitle: name, action: nil, keyEquivalent: "")
      let m = NSMenu(title: name)
      top.submenu = m
      return m
    }
    func add(_ m: NSMenu, _ title: String, _ key: String, _ selector: Selector) {
      m.addItem(withTitle: title, action: selector, keyEquivalent: key)
    }
    let a = submenu("Argon Studio")
    add(a, "About Argon Studio", "", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
    add(a, "Hide Argon Studio", "h", #selector(NSApplication.hide(_:)))
    add(a, "Quit Argon Studio", "q", #selector(NSApplication.terminate(_:)))
    let file = submenu("File")
    for (idx, title) in [
      "New project", "Open…", "Save", "Save as…", "Import media…", "Export…", "Project details",
      "Show local data", "Undo timeline", "Redo timeline", "Creative tools",
      "Projects and versions",
    ].enumerated() {
      let item = file.addItem(
        withTitle: title, action: #selector(action(_:)),
        keyEquivalent: ["n", "o", "s", "S", "i", "e", "p", "", "z", "Z", "k", "t"][idx])
      item.target = self
      item.tag = idx
    }
    let edit = submenu("Edit")
    add(edit, "Cut", "x", #selector(NSText.cut(_:)))
    add(edit, "Copy", "c", #selector(NSText.copy(_:)))
    add(edit, "Paste", "v", #selector(NSText.paste(_:)))
    add(edit, "Select All", "a", #selector(NSText.selectAll(_:)))
    let timeline = submenu("Timeline")
    for (index, shortcut) in [
      ("Split shot", "b"), ("Previous frame", "["), ("Next frame", "]"),
      ("Previous shot", "{"), ("Next shot", "}"), ("Sound studio", "u"),
    ].enumerated() {
      let item = timeline.addItem(
        withTitle: shortcut.0, action: #selector(action(_:)), keyEquivalent: shortcut.1)
      item.target = self
      item.tag = index + 12
    }
    let codex = submenu("Codex")
    for (index, title) in ["Copy project prompt", "Show Codex skill in Finder"].enumerated() {
      let item = codex.addItem(withTitle: title, action: #selector(action(_:)), keyEquivalent: "")
      item.target = self
      item.tag = 18 + index
    }
    let w = submenu("Window")
    add(w, "Minimize", "m", #selector(NSWindow.miniaturize(_:)))
    add(w, "Close", "w", #selector(NSWindow.performClose(_:)))
    NSApp.windowsMenu = w
    NSApp.mainMenu = main
  }
  @objc func action(_ sender: NSMenuItem) {
    let s = studio!
    guard !s.busy, !s.showing else { return }
    switch sender.tag {
    case 0:
      s.new(Project())
      s.page = 4
    case 1: s.open()
    case 2: s.save()
    case 3: s.save(as: true)
    case 4: s.importFiles()
    case 5: if !s.p.clips.isEmpty { s.present("Export") }
    case 6: s.present("Project")
    case 7: NSWorkspace.shared.open(support)
    case 8: s.undo()
    case 9: s.redo()
    case 11: s.manage()
    case 12: if s.page == 0 { s.splitHere() }
    case 13, 14:
      guard s.page == 0 else { return }
      let distance = (sender.tag == 13 ? -1.0 : 1) / Double(s.p.fps)
      s.seek((s.currentTime ?? s.start) + distance)
    case 15, 16:
      if s.page == 0 { s.choose(s.selection + (sender.tag == 15 ? -1 : 1)) }
    case 17: s.openSound()
    case 18:
      copyText(StudioCLI.projectPrompt)
      s.status = "Prompt copied. Paste into Codex and add your project files."
    case 19: NSWorkspace.shared.activateFileViewerSelecting([StudioCLI.skill])

    default: s.present("Desk")
    }
  }
}
