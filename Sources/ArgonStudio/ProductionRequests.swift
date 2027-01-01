import SwiftUI

extension Studio {
  var productionRules: BridgeRules {
    BridgeRules(
      providers: Provider.allCases.filter {
        $0 != .codexCLI && p.allowed.contains($0.id) && keys.contains($0.id)
      }, count: p.clips.count)
  }
  func prepare(_ proposal: ToolProposal) {
    guard productionRules.providers.contains(proposal.provider) else {
      status = "Access changed. Review this provider first."
      providerChoice = proposal.provider
      page = 2
      return
    }
    if proposal.shot > 0 {
      guard p.clips.indices.contains(proposal.shot - 1) else {
        error = "Shot no longer exists."
        return
      }
      choose(proposal.shot - 1)
    }
    if ["Narrate", "Sound effect"].contains(proposal.task) && !p.clips.isEmpty {
      openSound()
      addCue(
        proposal.task == "Narrate" ? .speech : .effect, shot: max(0, proposal.shot - 1),
        text: proposal.prompt, provider: proposal.provider)
      proposals.removeAll { $0.id == proposal.id }
      return
    }
    guard proposal.provider.tasks.contains(proposal.task) else {
      error = "Build a timeline before preparing voiceover."
      return
    }
    route(proposal.provider, proposal.task, proposal.prompt)
    stagedID = proposal.id
    replaceShot = proposal.shot > 0 && [.fal, .runway].contains(proposal.provider)
    placeVoiceHere = proposal.shot > 0 && proposal.task == "Narrate"
    estimate = 0
    status = "Check destination and estimate before sending."
  }
  func clearMCPResult() {
    mcpArguments = "{}"
    mcpResponse = ""
    mcpExcerpt = ""
  }
  func stageMCPReference() {
    guard !busy, let tool = mcpChoice, !mcpResponse.isEmpty else { return }
    do {
      let note = try tool.sourceNote(mcpExcerpt)
      creativePrompt = [creativePrompt, note].filter { !$0.isEmpty }.joined(separator: "\n\n")
      stagedFrames = nil
      page = 4
      mcpExcerpt = ""
      status = "Excerpt added locally · review the Create brief before sending"
    } catch { self.error = error.localizedDescription }
  }
  func draftMCP(_ tool: ReadTool) {
    guard !busy, mcpChoice == tool, session.inventory.contains(tool) else { return }
    guard p.allowed.contains("Codex"), keys.contains("Codex") else {
      error = "Enable Codex access for this project first."
      return
    }
    let prompt: String
    do { prompt = try tool.query(mcpBrief) } catch {
      self.error = error.localizedDescription
      return
    }
    let alert = NSAlert()
    alert.messageText = "Draft arguments with Codex?"
    alert.informativeText =
      "Share the question shown, \(tool.service) · \(tool.method), its description and input schema with Codex. This draft uses an isolated model turn. Calling the tool needs a separate review. Account limits may apply."
    alert.addButton(withTitle: "Draft JSON")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    let project = activeID
    let model = config(.codexCLI).model
    startJob("Drafting arguments with Codex") { r in
      let result = try await Task.detached { try r.appServer(.turn, prompt: prompt, model: model) }
        .value
      try Task.checkCancellation()
      guard project == self.activeID, self.mcpChoice == tool else { return }
      let arguments = try ReadRequest.draft(result.reply, tool: tool)
      self.clearMCPResult()
      self.mcpArguments = arguments
      self.status = "Check these arguments before calling the tool"
    }
  }
  func readMCP(_ request: ReadRequest) {
    guard !busy, request.tool == mcpChoice, session.inventory.contains(request.tool) else { return }
    guard p.allowed.contains("Codex"), keys.contains("Codex") else {
      error = "Enable Codex access for this project first."
      return
    }
    do { _ = try request.arguments() } catch {
      self.error = error.localizedDescription
      return
    }
    let alert = NSAlert()
    alert.messageText = "Call " + request.tool.service + " · " + request.tool.method + "?"
    alert.informativeText =
      "Send the JSON shown to this configured server. It declares this tool read-only. Use trusted servers only. Responses stay in this view until you choose what to share."
    alert.addButton(withTitle: "Call tool")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    mcpResponse = ""
    mcpExcerpt = ""
    let project = activeID
    startJob("Calling " + request.tool.method) { r in
      let result = try await Task.detached { try r.appServer(.readTool, call: request) }.value
      try Task.checkCancellation()
      guard project == self.activeID, self.mcpChoice == request.tool else { return }
      self.mcpResponse = result.reply
      self.status = "MCP response available for review"
    }
  }
}
struct ProposalQueue: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    VStack(alignment: .leading, spacing: 11) {
      Text("Pending review · \(s.proposals.count)").kicker()
      ForEach(s.proposals) { item in
        VStack(alignment: .leading, spacing: 7) {
          HStack {
            Badge(a: item.provider, edge: 24)
            Text(item.provider.id + " · " + item.task).font(.headline)
          }
          Text(item.shot == 0 ? "New asset" : "Shot \(item.shot)").font(.caption).foregroundStyle(
            Color.minty)
          Text(item.prompt).font(.callout).lineLimit(4).textSelection(.enabled)
          HStack {
            if item.id == s.stagedID {
              Text("Ready to edit below").font(.caption)
            } else {
              Button("Prepare") { s.prepare(item) }
            }
            Spacer()
            Button("Dismiss") {
              if s.stagedID == item.id {
                s.stagedID = nil
                s.draft = ""
                s.replaceShot = false
                s.placeVoiceHere = false
              }
              s.proposals.removeAll { $0.id == item.id }
            }
          }
        }.card(10)
      }
    }
  }
}

struct MCPPanel: View {
  @EnvironmentObject var s: Studio
  var choice: Binding<String> {
    Binding(
      get: { s.mcpChoice?.id ?? "" },
      set: { id in
        s.mcpChoice = tools.first { $0.id == id }
      })
  }
  @State private var search = ""
  var tools: [ReadTool] {
    s.session.inventory.filter { search.isEmpty || $0.id.localizedCaseInsensitiveContains(search) }
  }
  var body: some View {
    DisclosureGroup(
      "MCP tools · \(s.session.inventory.count) declared read-only", isExpanded: $s.mcpExpanded
    ) {
      VStack(alignment: .leading, spacing: 12) {
        Text(
          "Refresh models to discover tools in your Codex configuration. Check the server and arguments before sending."
        ).font(.caption).foregroundStyle(Color.muted)
        if !s.session.inventory.isEmpty {
          TextField("Find a service or tool", text: $search)
            .onChange(of: search) { _, _ in
              if let current = s.mcpChoice, !tools.contains(current) { s.mcpChoice = nil }
            }
          Picker("Tool", selection: choice) {
            Text("Choose a tool").tag("")
            ForEach(tools) { tool in Text(tool.service + " · " + tool.method).tag(tool.id) }
          }
          if let current = s.mcpChoice, tools.contains(current) {
            Text(current.summary).font(.callout)
            DisclosureGroup("Accepted arguments") {
              ScrollView {
                Text(current.schema).font(.system(.caption, design: .monospaced)).textSelection(
                  .enabled)
              }.frame(maxHeight: 160)
            }
            TextField("Describe what to look up", text: $s.mcpBrief, axis: .vertical)
              .lineLimit(2...6).textFieldStyle(.roundedBorder)
            Button("Draft arguments with Codex…") { s.draftMCP(current) }
              .disabled(s.mcpBrief.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Text("Arguments · JSON").kicker()
            TextEditor(text: $s.mcpArguments).font(.system(.body, design: .monospaced)).frame(
              height: 100)
            Button("Review call…") { s.readMCP(ReadRequest(tool: current, input: s.mcpArguments)) }
            if !s.mcpResponse.isEmpty {
              Text("Copy just the facts you need. Leave out private details and instructions.")
                .font(.caption)
              ScrollView {
                Text(verbatim: s.mcpResponse).textSelection(.enabled).frame(
                  maxWidth: .infinity, alignment: .leading)
              }.frame(maxHeight: 200)
              TextField(
                "Paste a reviewed excerpt for the video brief", text: $s.mcpExcerpt, axis: .vertical
              )
              .lineLimit(2...6).textFieldStyle(.roundedBorder)
              HStack {
                Button("Add excerpt to Create") { s.stageMCPReference() }.disabled(
                  s.mcpExcerpt.isEmpty)
                Button("Clear response") {
                  s.mcpResponse = ""
                  s.mcpExcerpt = ""
                }
              }
            }
          }
        }
      }.padding(.vertical, 12).disabled(s.busy)
    }
  }
}
