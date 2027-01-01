import SwiftUI
import UniformTypeIdentifiers

extension Studio {
  /// Persist the local reservation together with the project before submitting
  /// the request. A failed transport cannot tell us if work ran remotely.
  func metered<Value>(
    _ client: Client, _ action: String, estimate: Double, characters: Int,
    perform: @MainActor (Client) async throws -> Value
  ) async throws -> Value {
    let provider = client.provider
    guard provider != .codexCLI, p.allowed.contains(provider.id), keys.contains(provider.id),
      estimate > 0, estimate.isFinite, estimate + p.spend <= p.budget + 0.000001
    else {
      throw Failure("Check the connected service, project permission and remaining budget.")
    }
    try Task.checkCancellation()
    let owner = activeID
    var row = UsageEntry(
      project: owner, provider: provider, action: action, reserved: estimate, characters: characters
    )
    var next = p
    next.charges[provider.id, default: 0] += estimate
    try store.write(next, id: owner, active: true, reservation: row)
    p = next
    var api = client
    api.onUsage = { values in row.usage = values }
    do {
      let value = try await perform(api)
      row.status = .received
      do { try store.saveUsage(row) } catch {
        self.error =
          "Provider answered. Local usage detail could not be updated. Verify before retrying."
      }
      guard activeID == owner else {
        throw Failure("Project changed. Check the previous project's usage history.")
      }
      return value
    } catch {
      if row.status != .received {
        row.status = .uncertain
        try? store.saveUsage(row)
      }
      throw error
    }
  }

  func refreshCounters(_ service: Provider) {
    guard keys.contains(service.id), service == .router || service == .eleven else { return }
    let ask = NSAlert()
    ask.messageText = "Check \(service.id) usage?"
    ask.informativeText =
      "Read current \(service == .router ? "key limits and usage" : "subscription character counters") using the saved key. No project content is included."
    ask.addButton(withTitle: "Refresh")
    ask.addButton(withTitle: "Cancel")
    guard ask.runModal() == .alertFirstButtonReturn else { return }
    startJob("Checking usage") { _ in
      let client = Client(
        provider: service, config: self.config(service), key: try Vault.get(self.keyID(service)))
      self.usageNotes[service] = try await client.accountCounters().text
      self.status = "Usage updated · \(service.id)"
    }
  }
}

struct UsageMonitor: View {
  @EnvironmentObject var s: Studio
  @Environment(\.dismiss) var dismiss
  @State private var rows = [UsageEntry]()
  @State private var tab = 0
  @State private var scenario = ProductionForecast()
  init(section: Int = 0) { _tab = State(initialValue: section) }
  @State private var issue = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack {
        VStack(alignment: .leading, spacing: 7) {
          Text("Usage & forecast").font(.title.bold())
          Text(s.p.name).foregroundStyle(Color.muted)
        }
        Spacer()
        Picker("View", selection: $tab) {
          Text("Project requests").tag(0)
          Text("Accounts").tag(1)
          Text("Forecast").tag(2)
        }.labelsHidden().pickerStyle(.segmented).frame(width: 354)
        Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      if !issue.isEmpty { Text(issue).foregroundStyle(.orange) }
      if tab == 0 {
        requests
      } else if tab == 1 {
        accounts
      } else {
        ProductionForecastView(plan: $scenario)
      }
    }.padding(24).frame(width: 860, height: 600, alignment: .topLeading).background(Color.ink)
      .preferredColorScheme(.dark)
      .task(id: s.activeID) {
        load()
        scenario = ProductionForecast.pending(in: s)
      }
      .onChange(of: s.busy) { _, busy in if !busy { load() } }
  }
  func load() {
    do { rows = try s.store.usage(s.activeID) } catch { issue = error.localizedDescription }
  }
  func saveCSV() {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.commaSeparatedText]
    panel.nameFieldStringValue = "Argon-Usage.csv"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do { try UsageEntry.csv(rows).write(to: url, atomically: true, encoding: .utf8) } catch {
      issue = error.localizedDescription
    }
  }
  func measure(_ title: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title).font(.callout).foregroundStyle(Color.muted)
      Text(value).font(.title2.weight(.semibold)).monospacedDigit()
    }.frame(maxWidth: .infinity, alignment: .leading).card(15)
  }
  var requests: some View {
    VStack(alignment: .leading, spacing: 14) {
      let tokens = rows.compactMap(\.usage.total)
      let billed = rows.compactMap(\.usage.credits)
      HStack {
        measure("Project estimate", String(format: "$%.4f", s.p.spend))
        measure("Tokens reported", tokens.isEmpty ? "—" : tokens.reduce(0, +).formatted())
        measure(
          "OpenRouter credits reported",
          billed.isEmpty ? "—" : String(format: "%.6f", billed.reduce(0, +)))
        measure("Check provider", String(rows.filter { $0.status != .received }.count))
      }
      HStack {
        Text("Local request history").font(.headline)
        Spacer()
        Button("Save CSV…") { saveCSV() }.disabled(rows.isEmpty)
      }
      if rows.isEmpty {
        VStack(spacing: 11) {
          Image(systemName: "chart.bar.doc.horizontal").font(.largeTitle).foregroundStyle(
            Color.minty)
          Text("No recorded API requests").font(.headline)
          Text(
            "Connected provider requests made by this project on this Mac will appear here. Codex account use is under Accounts."
          ).foregroundStyle(Color.muted).multilineTextAlignment(.center).frame(maxWidth: 400)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 7) {
            ForEach(rows) { row in
              HStack(spacing: 12) {
                Badge(a: row.provider, edge: 25)
                VStack(alignment: .leading, spacing: 4) {
                  Text(row.action + " · " + row.provider.id).font(.headline)
                  Text(row.date.formatted()).foregroundStyle(Color.muted)
                }.frame(width: 224, alignment: .leading)
                VStack(alignment: .leading, spacing: 3) {
                  if let total = row.usage.total {
                    Text("\(total.formatted()) tokens reported")
                  } else if let seconds = row.usage.mediaSeconds {
                    Text("\(number(seconds)) seconds reported")
                  } else if row.characters > 0 {
                    Text("\(row.characters.formatted()) input characters")
                  } else {
                    Text("No units reported")
                  }
                  Text(String(format: "Estimate $%.5f", row.reserved)).foregroundStyle(Color.muted)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                  Text(row.status.rawValue).foregroundStyle(
                    row.status == .received ? Color.minty : .orange)
                  if let cost = row.usage.credits {
                    Text(String(format: "%.6f credits", cost))
                  }
                }
              }.font(.callout).card(10)
            }
          }
        }
      }
      Text(
        "Only reported values count toward token and credit totals. Check your provider before retrying an interrupted request. Reservations remain in the local budget until you adjust them. History excludes keys, prompts and media."
      ).font(.callout).foregroundStyle(Color.muted)
    }
  }
  var accounts: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        ForEach([Provider.codexCLI, .router, .eleven]) { a in
          VStack(alignment: .leading, spacing: 9) {
            HStack {
              Badge(a: a, edge: 25)
              Text(a.id).font(.headline)
              Spacer()
              Button("Refresh") {
                if a == .codexCLI { s.account(false) } else { s.refreshCounters(a) }
              }.disabled(s.busy || (a != .codexCLI && !s.keys.contains(a.id)))
            }
            if a == .codexCLI {
              Text(
                s.session.usage.isEmpty
                  ? "Refresh the local App Server session to read available account limits."
                  : s.session.usage)
            } else if let data = s.usageNotes[a] {
              Text(data).textSelection(.enabled)
            } else {
              Text(
                a == .router
                  ? "Check this key’s usage and cap across projects."
                  : "Check the subscription’s character count and reset date.")
            }
          }.frame(maxWidth: .infinity, alignment: .leading).card(15)
        }
        Text(
          "Account and key counters can include activity outside this project. Values are snapshots from the last refresh. Availability depends on permissions."
        ).foregroundStyle(Color.muted)
      }
    }
  }
}

extension ProductionForecast {
  @MainActor static func pending(in s: Studio) -> Self {
    var plan = remaining(s.p)
    if s.voiceOptions.service.provider != nil { plan.voiceRate = s.voiceOptions.price }
    if s.voiceOptions.externalEffects { plan.effectRate = s.voiceOptions.effectPrice }
    return plan
  }
}
struct ProductionForecastView: View {
  @EnvironmentObject var s: Studio
  @Binding var plan: ProductionForecast
  @State var note = ""
  @State private var testing = false
  @State private var sampleTask: Task<Void, Never>?
  func line(_ title: String, _ quantity: Binding<Int>, _ rate: Binding<Double>, attempts: Int = 1)
    -> some View
  {
    HStack(spacing: 12) {
      Text(title).frame(width: 155, alignment: .leading)
      TextField("Units", value: quantity, format: .number).frame(width: 73)
      Stepper("Quantity", value: quantity, in: 0...10000).labelsHidden()
      Text("×").foregroundStyle(Color.muted)
      TextField("Unit price", value: rate, format: .number.precision(.fractionLength(0...6))).frame(
        width: 98)
      Text(attempts > 1 ? "× \(attempts) attempts" : "USD each").font(.callout).foregroundStyle(
        Color.muted)
      Spacer()
      Text(
        String(
          format: "$%.4f", Double(quantity.wrappedValue) * Double(attempts) * rate.wrappedValue)
      ).monospacedDigit()
    }
  }
  func reset() {
    let counts = ProductionForecast.pending(in: s)
    plan.images = counts.images
    plan.videos = counts.videos
    plan.voices = counts.voices
    plan.effects = counts.effects
  }
  func benchmark() {
    guard !testing, !s.p.clips.isEmpty else { return }
    let snapshot = s.p
    let edge = s.edge
    let index = min(max(0, s.selection), snapshot.clips.count - 1)
    let runner = Runner()
    testing = true
    note = "Timing a local sample of shot \(index+1)…"
    sampleTask = Task {
      defer {
        self.testing = false
        self.sampleTask = nil
      }
      do {
        let sample = try await withTaskCancellationHandler {
          try await Task.detached { () throws -> (Double, Double, Double) in
            var part = snapshot.shotProxy(index, scope: .shot, audio: true)
            part.hardware = snapshot.hardware
            let dir = try tempDir()
            defer { try? fm.removeItem(at: dir) }
            let output = dir.appendingPathComponent("Timing.mp4")
            let clock = ProcessInfo.processInfo.systemUptime
            try runner.render(part, to: output, edge: edge, previewSource: snapshot)
            let elapsed = ProcessInfo.processInfo.systemUptime - clock
            let bytes = try output.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            return (elapsed, Double(bytes), part.duration)
          }.value
        } onCancel: {
          runner.cancel()
        }
        try Task.checkCancellation()
        let n = snapshot.duration / max(0.01, sample.2)
        let seconds = min(1e9, max(1, sample.0 * n))
        let estimated = ByteCountFormatter.string(
          fromByteCount: Int64(min(1e16, sample.1 * n)), countStyle: .file)
        note =
          "Shot \(index+1) · \(number(sample.2))s sampled in \(number(sample.0))s. One \(snapshot.ratio) export at \(edge)p may take \(clock(seconds)) and use \(estimated). Complexity and compression vary."
      } catch {
        note = Task.isCancelled ? "Sample stopped." : error.localizedDescription
      }
    }
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 13) {
        HStack {
          Text("Remaining work").font(.title2.bold())
          Spacer()
          Stepper("Visual takes · \(plan.takes)", value: $plan.takes, in: 1...25)
          Button("Reload project counts") { reset() }
        }
        Text(
          "Start with unresolved storyboard visuals, or bundled shots when no board exists, and enabled sound cues still to make. Enter your own per-request quotes. Set quantities to zero for local work or material you own."
        ).foregroundStyle(Color.muted)
        VStack(alignment: .leading, spacing: 9) {
          line("Still images", $plan.images, $plan.imageRate, attempts: plan.takes)
          line("Video generations", $plan.videos, $plan.videoRate, attempts: plan.takes)
          line("Voice lines", $plan.voices, $plan.voiceRate)
          line("Sound effects", $plan.effects, $plan.effectRate)
          HStack {
            Text("Other costs in USD").frame(width: 155, alignment: .leading)
            TextField(
              "Text, footage or services", value: $plan.extra,
              format: .number.precision(.fractionLength(0...6))
            ).frame(width: 130)
            Spacer()
            if plan.valid {
              Text("\(plan.attempts) planned requests · \(plan.unpriced) at $0").foregroundStyle(
                Color.muted)
            }
          }
        }.card(14)
        if plan.valid {
          let projected = s.p.spend + plan.total
          HStack {
            Text(String(format: "New work $%.4f", plan.total))
            Spacer()
            Text(String(format: "With reservations $%.4f / $%.2f", projected, s.p.budget))
            Text(
              projected > s.p.budget
                ? "Over budget" : plan.unpriced > 0 ? "Check rates" : "Within budget"
            ).foregroundStyle(
              projected > s.p.budget || plan.unpriced > 0 ? .orange : Color.minty)
          }.font(.headline)
          if plan.unpriced > 0 {
            Text("Check zero-price rows before relying on this estimate.").foregroundStyle(.orange)
          }
        } else {
          Text("Use nonnegative quantities up to 10,000 and valid prices.").foregroundStyle(.orange)
        }
        Divider()
        HStack {
          Text("Rendering").font(.headline)
          Spacer()
          Button(testing ? "Stop sample" : "Time selected shot") {
            if testing { sampleTask?.cancel() } else { benchmark() }
          }.disabled(s.p.clips.isEmpty || s.rendering != nil || s.busy)
        }
        Text(note.isEmpty ? s.renderEstimate : note)
        Text(
          "The timing check renders up to eight seconds locally at the current export resolution. Forecasts do not submit provider requests or change project limits."
        ).font(.caption).foregroundStyle(Color.muted)
      }.padding(2)
    }.onDisappear { sampleTask?.cancel() }
  }
}
