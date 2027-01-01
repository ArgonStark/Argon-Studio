import SwiftUI

struct Badge: View {
  let a: Provider
  var edge: CGFloat = 37
  private static let marks: [Provider: NSImage] = {
    let names: [Provider: String] = [
      .codexCLI: "codex", .eleven: "eleven", .fal: "fal", .runway: "runway", .router: "router",
      .google: "google", .open: "open", .fish: "fish", .claude: "claude",
    ]
    var map = [Provider: NSImage]()
    for (p, name) in names {
      map[p] = NSImage(contentsOf: resources.appendingPathComponent("Providers/\(name).png"))
    }
    return map
  }()
  var body: some View {
    Group {
      if let image = Self.marks[a] {
        Image(nsImage: image).renderingMode(.original).resizable().scaledToFit()
      } else {
        Image(systemName: "cable.connector").font(.system(size: edge * 0.49, weight: .medium))
          .foregroundStyle(Color.muted).frame(width: edge, height: edge).background(Color.tile)
      }
    }.frame(width: edge, height: edge).clipShape(
      RoundedRectangle(cornerRadius: edge * 0.225, style: .continuous)
    )
    .accessibilityLabel(a.id)
  }
}
struct Wordmark: View {
  var edge: CGFloat = 23
  var body: some View {
    HStack(spacing: -edge * 0.217) {
      ForEach(0..<3, id: \.self) { n in
        Rectangle().fill(Color.minty).frame(
          width: edge * 0.217, height: edge * (1 - 0.218 * CGFloat(n))
        )
        .rotationEffect(.degrees(27)).padding(.horizontal, edge * 0.174)
      }
    }.accessibilityHidden(true)
  }
}
struct RunwayLink: View {
  var body: some View {
    Link("Powered by Runway", destination: URL(string: "https://runwayml.com")!).font(.callout)
  }
}
extension Studio {
  func enterStudio(_ target: Int) {
    if !test { UserDefaults.standard.set(true, forKey: "completedWelcome") }
    page = target
  }
  func signInOrConnect(_ signIn: Bool) {
    guard codex != nil else {
      error =
        "Install the Codex app or CLI to use your ChatGPT account. You can also continue offline or connect a provider."
      return
    }
    startJob(signIn ? "Finish signing in through your browser" : "Checking the local Codex account")
    { r in
      self.session = try await Task.detached { try r.appServer(signIn ? .login : .status) }.value
      guard !["Not checked", "Signed out", "Status unavailable"].contains(self.session.account)
      else {
        throw Failure(
          "No active Codex account found. Choose Sign in with ChatGPT or continue offline.")
      }
      self.refreshKeys()
      self.creativeModel = Provider.codexCLI.id
      if !self.p.allowed.contains(Provider.codexCLI.id) {
        self.p.allowed.append(Provider.codexCLI.id)
      }
      self.status = "Codex connected · \(self.session.models.count) models available"
      self.enterStudio(4)
    }
  }
}

struct Welcome: View {
  @EnvironmentObject var s: Studio
  var body: some View {
    ZStack {
      Color.ink
      HStack(spacing: 0) {
        Art(6)
          .overlay(
            LinearGradient(
              colors: [.black.opacity(0.33), .clear, .black.opacity(0.0), .black.opacity(0.93)],
              startPoint: .top, endPoint: .bottom)
          )
          .overlay(alignment: .topLeading) {
            HStack(spacing: 14) {
              Wordmark(edge: 31)
              Text("Argon Studio").font(.system(size: 23, weight: .bold))
            }.padding(42)
          }
          .overlay(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 16) {
              HStack(spacing: 9) {
                Rectangle().fill(Color.minty).frame(width: 37, height: 2)
                Text("BEYOND EARTH   /   03").font(
                  .system(size: 12, weight: .semibold, design: .monospaced)
                ).tracking(1.4)
              }
              Text("What waits beyond the dark?").font(.system(size: 32, weight: .bold))
            }.padding(45)
          }.clipped()
        VStack(alignment: .leading, spacing: 21) {
          Spacer()
          Text("Welcome").font(.system(size: 36, weight: .bold))
          Text("Connect a director for your next video, or start with your own footage.").font(
            .title3
          ).foregroundStyle(Color.muted)
          VStack(spacing: 12) {
            Button {
              s.signInOrConnect(false)
            } label: {
              HStack {
                Badge(a: .codexCLI, edge: 24)
                Text("Use my Codex account")
                Spacer()
                Image(systemName: "arrow.right")
              }.padding(4)
            }.buttonStyle(ActionStyle(primary: true))
            Button {
              s.signInOrConnect(true)
            } label: {
              HStack {
                Badge(a: .open, edge: 23)
                Text("Sign in with ChatGPT")
                Spacer()
                Image(systemName: "arrow.up.right")
              }.padding(4)
            }.buttonStyle(ActionStyle())
            Button {
              s.enterStudio(2)
            } label: {
              HStack(spacing: -4) {
                ForEach([Provider.router, .eleven, .runway], id: \.id) { a in Badge(a: a, edge: 21)
                }
                Text("Connect API keys").padding(.leading, 14)
                Spacer()
                Image(systemName: "chevron.right")
              }.padding(4)
            }.buttonStyle(ActionStyle())
          }
          HStack {
            Rectangle().fill(Color.tile).frame(height: 1)
            Text("or").foregroundStyle(Color.muted)
            Rectangle().fill(Color.tile).frame(height: 1)
          }
          Button {
            s.enterStudio(4)
          } label: {
            Text("Continue offline").font(.headline).frame(maxWidth: .infinity)
          }.buttonStyle(.plain)
          Spacer()
          Text("Built by ArgonSatrk").font(.system(size: 13, weight: .medium)).foregroundStyle(
            Color.muted
          )
          .frame(maxWidth: .infinity).padding(.bottom, 34)
        }.padding(.horizontal, 55).frame(width: 475)
      }
    }
  }
}
