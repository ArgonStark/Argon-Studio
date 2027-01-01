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
  func readMCP(_ request: ReadRequest) {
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
    startJob("Calling " + request.tool.method) { r in
      let result = try await Task.detached { try r.appServer(.readTool, call: request) }.value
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
  @State private var choice = ""
  @State private var input = "{}"
  @State private var search = ""
  var tools: [ReadTool] {
    s.session.inventory.filter { search.isEmpty || $0.id.localizedCaseInsensitiveContains(search) }
  }
  var body: some View {
    DisclosureGroup("MCP tools · \(s.session.inventory.count) declared read-only") {
      VStack(alignment: .leading, spacing: 12) {
        Text(
          "Refresh models to discover tools in your Codex configuration. Check the server and arguments before sending."
        ).font(.caption).foregroundStyle(Color.muted)
        if !s.session.inventory.isEmpty {
          TextField("Find a service or tool", text: $search)
          Picker("Tool", selection: $choice) {
            Text("Choose a tool").tag("")
            ForEach(tools) { tool in Text(tool.service + " · " + tool.method).tag(tool.id) }
          }.onChange(of: choice) { _, _ in
            input = "{}"
            s.mcpResponse = ""
          }
          if let current = tools.first(where: { $0.id == choice }) {
            Text(current.summary).font(.callout)
            DisclosureGroup("Accepted arguments") {
              ScrollView {
                Text(current.schema).font(.system(.caption, design: .monospaced)).textSelection(
                  .enabled)
              }.frame(maxHeight: 160)
            }
            TextEditor(text: $input).font(.system(.body, design: .monospaced)).frame(height: 90)
            Button("Review call") { s.readMCP(ReadRequest(tool: current, input: input)) }
            if !s.mcpResponse.isEmpty {
              Text("Select and copy any reference text you want to use in your prompt.").font(
                .caption)
              ScrollView { Text(s.mcpResponse).textSelection(.enabled) }.frame(maxHeight: 200)
              Button("Clear response") { s.mcpResponse = "" }
            }
          }
        }
      }.padding(.vertical, 12)
    }
  }
}
