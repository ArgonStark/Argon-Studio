import Foundation

@main struct ProtocolCheck {
  static func main() throws {
    let real = CommandLine.arguments.contains("--cli")
    let runner = Runner()
    let options = BridgeRules(providers: [.eleven, .router, .fal], count: 2)
    if CommandLine.arguments.contains("--live-demo") {
      let auth = try runner.appServer(.probe)
      guard auth.account.lowercased() == "chatgpt" else {
        print("Live demo skipped. ChatGPT session unavailable. Account mode:", auth.account)
        return
      }
      let project = Project.demo()
      let brief =
        "Create a six-second vertical Earth clip using only two of these images. Use short English captions and two shots of three seconds each."
      let prompt = Storyboard.prompt(brief, project, requestFootage: false)
      let response = try runner.appServer(.turn, prompt: prompt)
      let board = try Storyboard.parse(response.reply, brief: brief, project: project)
      guard board.valid, board.shots.count == 2, board.ratio == "9:16", abs(board.length - 6) < 0.01
      else { throw Failure("Live storyboard differs from requested timing.") }
      print("Live Codex storyboard verified · two shots, 6 seconds, vertical")
      return
    }
    if real {
      let status = try runner.appServer(.probe)
      print("Codex account protocol response:", status.account != "Status unavailable")
      let test = try runner.appServer(.verifyThread, bridge: options)
      print("App Server · dynamic tool registration · no model turn:", test.threadStarted)
      let normal = try runner.appServer(.verifyThread)
      print("Isolated normal thread without a model turn:", normal.threadStarted)
      return
    }
    let mock = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(
      "Tests/AppServerFixture.py"
    ).path
    let image = Data([255, 216, 255, 4, 255, 217])
    let reviewed = try runner.appServer(
      .turn, prompt: "Inspect.", pictures: [image], executable: mock)
    precondition(reviewed.reply.hasSuffix("/Frame-1.jpg") && !fm.fileExists(atPath: reviewed.reply))
    precondition(
      (try? runner.appServer(.turn, team: true, pictures: [image], executable: mock)) == nil)
    print("Isolated Codex JPEG review and cleanup OK")
    let turn = try runner.appServer(
      .turn, prompt: "Plan a narration.", bridge: options, executable: mock)
    precondition(
      turn.reply == "Review the pending request." && turn.proposed.count == 1
        && turn.proposed[0].provider == .eleven)
    let account = try runner.appServer(.status, executable: mock)
    precondition(account.inventory.count == 1 && account.inventory[0].method == "read")
    let call = ReadRequest(tool: account.inventory[0], input: "{}")
    let result = try runner.appServer(.readTool, call: call, executable: mock)
    precondition(result.reply == "fixture only")
    print("Codex dynamic proposals, permission denials, MCP inventory and review OK")
  }
}
