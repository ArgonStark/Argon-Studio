import SwiftUI

extension Studio {
  func refreshDirectory(_ service: Provider) {
    guard keys.contains(service.id) else { return }
    let alert = NSAlert()
    alert.messageText = "Fetch the model directory?"
    alert.informativeText =
      "This sends your saved key to \(service.id) to read available models. It sends no project data."
    alert.addButton(withTitle: "Load models")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    startJob("Loading " + service.id + " models") { _ in
      let api = Client(
        provider: service, config: self.config(service), key: try Vault.get(self.keyID(service)))
      let directory = try await api.directory()
      guard !directory.isEmpty else {
        throw Failure("No models returned. You can still enter a model ID.")
      }
      self.directories[service] = directory
      self.status = "Received \(directory.count) model IDs. Check support for your chosen task."
    }
  }
  func suggestedCost(_ provider: Provider, _ input: String) -> Double? {
    let text = directories[provider]?.first(where: { $0.id == config(provider).model })
    return text?.estimate(input, completion: 2048)
  }
}
struct ModelBrowser: View {
  @EnvironmentObject var s: Studio
  @State var search = ""
  var service: Provider { s.providerChoice }
  var list: [TextModel] { s.directories[service] ?? [] }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Button(list.isEmpty ? "Load available models" : "Refresh models") {
        s.refreshDirectory(service)
      }
      if !list.isEmpty {
        TextField("Find model by name or ID", text: $search).textFieldStyle(.roundedBorder)
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 5) {
            ForEach(
              list.filter {
                search.isEmpty || ($0.label + " " + $0.id).localizedCaseInsensitiveContains(search)
              }
            ) { choice in
              Button {
                var c = s.config(service)
                c.model = choice.id
                s.configs[service.id] = c
              } label: {
                HStack {
                  VStack(alignment: .leading, spacing: 3) {
                    Text(choice.label).font(.headline)
                    Text(choice.details).font(.caption).foregroundStyle(Color.muted)
                  }
                  Spacer()
                  if choice.id == s.config(service).model {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.minty)
                  }
                }.padding(9).background(Color.tile, in: RoundedRectangle(cornerRadius: 8))
              }.buttonStyle(.plain)
            }
          }
        }.frame(maxHeight: 194)
        Text(
          "Choose a text model compatible with chat, then save settings. Some IDs support other tasks."
        ).font(.caption).foregroundStyle(Color.muted)
      }
      if let usage = s.usageNotes[service] {
        Text(usage).font(.caption).foregroundStyle(Color.minty)
      }
    }
  }
}
struct PriceSuggestion: View {
  @EnvironmentObject var s: Studio
  let provider: Provider
  let input: String
  var body: some View {
    if let amount = s.suggestedCost(provider, input), amount > 0 {
      VStack(alignment: .leading, spacing: 4) {
        Button("Estimate ≈ $\(String(format:"%.4f",amount))") {
          s.estimate = ceil(amount * 10000) / 10000
        }
        Text("Approximate input length plus 2,048 output tokens. Billing can vary.").font(.caption2)
          .foregroundStyle(Color.muted)
      }
    }
  }
}
