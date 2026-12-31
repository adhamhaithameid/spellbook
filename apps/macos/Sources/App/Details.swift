import SpellbookEngine
import SwiftUI

/// Everything about one card.
struct DetailsView: View {
  let state: LibraryState
  let card: Card
  @State private var asking = false
  @State private var category = ""
  @State private var skill: String?

  private var book: Book { state.book }

  var body: some View {
    let blanks = book.blanks([card.id])
    VStack(spacing: 0) {
      Form {
        Section {
          VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 4) {
              Text(card.title).font(.system(size: 17, weight: .semibold)).textSelection(.enabled)
                .padding(.top, 5)
              Spacer(minLength: 4)
              if card.kind == .prompt { ToolButton("Edit", "pencil", edit) }
              ToolButton(
                card.favourite ? "Remove from favourites" : "Add to favourites",
                card.favourite ? "star.fill" : "star"
              ) { book.change { try $0.setFavourite(card: card.id, on: !card.favourite) } }
            }
            if card.kind != .prompt, !card.text.isEmpty {
              Text(card.text).font(.system(size: 13)).foregroundStyle(.secondary)
                .textSelection(.enabled)
            }
            if !card.maker.isEmpty {
              Text("Made by \(card.maker)").font(.system(size: 12)).foregroundStyle(.secondary)
            }
          }
        }
        if !blanks.isEmpty {
          Section("Blanks") {
            ForEach(blanks, id: \.name) { blank in
              TextField(
                blank.name,
                text: Binding(get: { blank.value }, set: { book.values[blank.name] = $0 }),
                prompt: Text("Type here"))
            }
          }
        }
        Section("Text") {
          Text(book.text([card.id])).font(.system(size: 12, design: .monospaced))
            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
        if card.kind == .skill { installed }
        Section {
          if card.kind != .prompt {
            TextField("Category", text: $category, prompt: Text("None"))
              .onSubmit { book.change("Saved.") { try $0.setCategory(card: card.id, name: category) } }
          }
          if card.kind == .skill {
            Button("Update from skills.sh") {
              Task {
                await book.work("\(card.title) is up to date.") { [title = card.title] in
                  try $0.updateSkill(name: title)
                }
              }
            }
            .disabled(book.busy)
          }
          Button(card.kind == .skill ? "Move to Trash…" : "Delete…", role: .destructive) {
            asking = true
          }
        }
      }
      .formStyle(.grouped)
      HStack {
        Button("Add to Stack") { state.add(card) }.disabled(state.stack.contains(card.id))
        Button {
          state.copy([card.id])
        } label: {
          Text("Copy").frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
      }
      .controlSize(.large).padding(16)
    }
    .onAppear { category = card.category }
    .confirmationDialog(question, isPresented: $asking) {
      Button(card.kind == .skill ? "Move to Trash" : "Delete", role: .destructive) {
        let done = card.kind == .skill ? "\(card.title) is in the Trash." : "Deleted."
        book.change(done) { try $0.delete(card: card.id) }
        state.selected = nil
      }
    } message: {
      Text(
        card.kind == .skill
          ? "All agents lose this skill. You can take it back from the Trash."
          : "You cannot undo this.")
    }
  }

  private var question: String {
    card.kind == .skill ? "Move “\(card.title)” to the Trash?" : "Delete “\(card.title)”?"
  }

  private func edit() {
    let id = card.id.split(separator: ":").last.map(String.init) ?? ""
    state.editing = book.change { try $0.prompt(id: id) } ?? nil
  }

  @ViewBuilder private var installed: some View {
    Section("Available in") {
      ForEach(book.agents, id: \.id) { agent in
        let place = card.locations.first { $0.agent == agent.id }
        Toggle(
          isOn: Binding(
            get: { place != nil },
            set: { on in
              book.change { try $0.setSkillEnabled(name: card.title, agent: agent.id, on: on) }
            })
        ) {
          Text(agent.name)
          if place?.original == true { Text("Original copy") }
        }
        .toggleStyle(.switch).controlSize(.small)
        .disabled(place?.original == true)
      }
    }
    Section {
      DisclosureGroup("Read the skill") {
        Text(Self.markdown(skill ?? "")).font(.system(size: 12)).textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading)
          // A skill is text from another person. Its links must not open.
          .environment(\.openURL, OpenURLAction { _ in .discarded })
          .onAppear {
            skill = book.change { try $0.readSkill(name: card.title) }
          }
      }
    }
  }

  static func markdown(_ text: String) -> AttributedString {
    let options = AttributedString.MarkdownParsingOptions(
      interpretedSyntax: .inlineOnlyPreservingWhitespace)
    return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
  }
}

struct PromptForm: View {
  let state: LibraryState
  @State var prompt: Prompt
  @FocusState private var focused: Bool

  var body: some View {
    VStack(spacing: 0) {
      Form {
        Section(prompt.id.isEmpty ? "New prompt" : "Edit prompt") {
          TextField("Title", text: $prompt.title).focused($focused)
          TextField("Category", text: $prompt.category, prompt: Text("None"))
        }
        Section {
          TextEditor(text: $prompt.body).font(.system(size: 13)).frame(minHeight: 220)
            .scrollContentBackground(.hidden).accessibilityLabel("Text")
        } header: {
          Text("Text")
        } footer: {
          Text("Write {{name}} for a blank that you fill in before the cast.")
            .font(.system(size: 12)).foregroundStyle(.secondary)
        }
      }
      .formStyle(.grouped)
      HStack {
        Button("Cancel") { state.editing = nil }
        Button(action: save) { Text("Save").frame(maxWidth: .infinity) }
          .buttonStyle(.borderedProminent).keyboardShortcut("s")
      }
      .controlSize(.large).padding(16)
    }
    .onAppear { focused = true }
  }

  private func save() {
    guard let id = state.book.change("Saved.", { try $0.savePrompt(prompt: prompt) }) else { return }
    (state.editing, state.selected) = (nil, id)
  }
}

/// Skills from skills.sh.
struct DirectoryView: View {
  let state: LibraryState
  @State private var found: [Listing] = []
  @State private var asked = ""

  var body: some View {
    let installed = Set(state.book.search("", .kind(kind: .skill)).map(\.title))
    Group {
      if state.query.count < 2 {
        ContentUnavailableView(
          "Search skills.sh", systemImage: "magnifyingglass",
          description: Text("Type two letters or more in the search field."))
      } else if found.isEmpty {
        ContentUnavailableView {
          if asked == state.query {
            Label("No skill found", systemImage: "magnifyingglass")
          } else {
            ProgressView()
          }
        } description: {
          Text(asked == state.query ? state.book.message : "")
        }
      } else {
        List(found, id: \.id) { item in
          HStack {
            VStack(alignment: .leading, spacing: 2) {
              Text(item.skill).font(.system(size: 14, weight: .medium))
              Text("\(item.source), \(item.installs.formatted()) installs")
                .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            if installed.contains(item.skill) {
              Label("Installed", systemImage: "checkmark").foregroundStyle(.secondary)
            } else {
              Button("Install") {
                Task {
                  await state.book.work("\(item.skill) is installed.") {
                    try $0.installSkill(source: item.source, skill: item.skill)
                  }
                }
              }
              .disabled(state.book.busy)
              .accessibilityLabel("Install \(item.skill)")
            }
          }
          .padding(.vertical, 4)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .safeAreaInset(edge: .bottom) {
      if !state.book.message.isEmpty, !found.isEmpty {
        Text(state.book.message).font(.system(size: 12)).lineLimit(4).padding(10)
          .frame(maxWidth: .infinity).background(.bar)
      }
    }
    .task(id: state.query) {
      let query = state.query
      guard query.count >= 2 else { return found = [] }
      // Wait until the person stops typing.
      do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
      let result = await state.book.work { try $0.searchDirectory(query: query) }
      guard !Task.isCancelled else { return }
      (found, asked) = (result ?? [], query)
    }
  }
}

extension Listing {
  fileprivate var id: String { "\(source)/\(skill)" }
}
