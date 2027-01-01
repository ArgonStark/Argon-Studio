import SwiftUI
import UniformTypeIdentifiers

extension ContentRoom {
  func readNotes() {
    let open = NSOpenPanel()
    open.title = "Choose a README, release notes or script"
    open.allowedContentTypes = [
      .plainText, .utf8PlainText, UTType(filenameExtension: "md") ?? .text,
      UTType(filenameExtension: "markdown") ?? .text,
    ]
    open.prompt = "Review lines"
    open.allowsMultipleSelection = false
    open.resolvesAliases = false
    guard open.runModal() == .OK, let url = open.url else { return }
    do { sourceDocument = try BriefDocument(url: url) } catch {
      s.error = error.localizedDescription
    }
  }
}

struct SourceReview: View {
  let doc: BriefDocument
  @Binding var facts: String
  @Environment(\.dismiss) var dismiss
  @State private var selected = Set<Int>()
  @State private var filter = ""
  @State private var draft = ""
  @State private var review = false

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .center, spacing: 15) {
        Image(systemName: "doc.text.magnifyingglass").font(.title).foregroundStyle(Color.minty)
        VStack(alignment: .leading, spacing: 4) {
          Text(review ? "Review your material" : "Choose lines to use").font(.title2.bold())
          Text(doc.name + "  ·  Local preview").font(.callout).foregroundStyle(Color.muted)
            .lineLimit(1)
        }
        Spacer()
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      if review {
        Text(
          "Edit the selected words before adding them. Check facts, private details and rights. Only this excerpt will be added to your brief."
        ).foregroundStyle(Color.muted)
        TextEditor(text: $draft).scrollContentBackground(.hidden).font(.body).padding(12)
          .background(Color.tile, in: RoundedRectangle(cornerRadius: 12))
          .accessibilityLabel("Edited notes")
      } else {
        TextField("Search this document", text: $filter).textFieldStyle(.roundedBorder)
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 5) {
            ForEach(
              doc.rows.filter { filter.isEmpty || $0.text.localizedCaseInsensitiveContains(filter) }
            ) { row in
              let on = selected.contains(row.id)
              Button {
                if on { selected.remove(row.id) } else { selected.insert(row.id) }
              } label: {
                HStack(alignment: .firstTextBaseline, spacing: 11) {
                  Image(systemName: on ? "checkmark.square.fill" : "square")
                    .foregroundStyle(on ? Color.minty : Color.muted)
                  Text(String(row.id)).monospacedDigit().font(.caption).foregroundStyle(Color.muted)
                    .frame(width: 34, alignment: .trailing)
                  Text(row.text).font(row.heading ? .headline : .body)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                  Spacer(minLength: 2)
                }.padding(10).frame(maxWidth: .infinity)
                  .background(
                    on ? Color.minty.opacity(0.1) : Color.tile,
                    in: RoundedRectangle(cornerRadius: 8)
                  )
                  .contentShape(Rectangle())
              }.buttonStyle(.plain).accessibilityValue(on ? "Selected" : "Not selected")
            }
          }
        }
        Text(
          "\(doc.omitted) lines omitted, including any detected code blocks or sensitive patterns. Check every line yourself. No document or file path is attached."
        ).font(.callout).foregroundStyle(Color.muted)
      }
      Divider()
      HStack {
        if review {
          Button("Back") { review = false }
          Spacer()
          let combined = [facts, draft].filter {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
          }.joined(separator: "\n")
          Text("\(combined.count) / 64,000").foregroundStyle(Color.muted)
          Button("Add to brief") {
            facts = combined
            dismiss()
          }
          .buttonStyle(ActionStyle(primary: true))
          .disabled(
            draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || combined.count > 64000)
        } else {
          Button("Clear selection") { selected = [] }.disabled(selected.isEmpty)
          Spacer()
          Text("\(selected.count) selected").foregroundStyle(Color.muted)
          Button("Review excerpt") {
            draft = doc.excerpt(selected)
            review = true
          }.buttonStyle(ActionStyle(primary: true)).disabled(selected.isEmpty)
        }
      }
    }.padding(22).frame(width: 719, height: 554)
  }
}
