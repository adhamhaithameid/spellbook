import SpellbookEngine
import SwiftUI

/// Groups of skills that Spellbook suggests. The person changes one and keeps it as a card.
struct GroupsView: View {
  let state: LibraryState
  @State private var basis = Basis.maker

  var body: some View {
    let all = state.book.groups(basis)
    let groups = all.filter { matches($0) }
    VStack(spacing: 0) {
      Picker("Group by", selection: $basis) {
        Text("Maker").tag(Basis.maker)
        Text("Name").tag(Basis.name)
        Text("Topic").tag(Basis.topic)
      }
      .pickerStyle(.segmented)
      .fixedSize()
      .padding(12)
      if groups.isEmpty, !all.isEmpty {
        ContentUnavailableView.search(text: state.query).frame(maxHeight: .infinity)
      } else if groups.isEmpty {
        ContentUnavailableView(
          "No groups", systemImage: "rectangle.3.group",
          description: Text("A group needs three skills that have something in common.")
        )
        .frame(maxHeight: .infinity)
      } else {
        List(groups, id: \.title) { GroupRow(state: state, group: $0) }
          // Each way of grouping has its own open rows and names.
          .id(basis)
      }
    }
  }

  /// The toolbar search finds a group by its title or by one of its skills.
  func matches(_ group: SkillGroup) -> Bool {
    let query = state.query
    return query.isEmpty || group.title.localizedCaseInsensitiveContains(query)
      || group.cards.contains { $0.localizedCaseInsensitiveContains("skill:\(query)") }
  }
}

struct GroupRow: View {
  let state: LibraryState
  let group: SkillGroup
  @State private var open = false
  @State private var name: String
  @State private var out: Set<String> = []

  init(state: LibraryState, group: SkillGroup) {
    (self.state, self.group) = (state, group)
    _name = State(initialValue: group.title)
  }

  var body: some View {
    let kept = group.cards.filter { !out.contains($0) }
    DisclosureGroup(isExpanded: $open) {
      TextField("Card name", text: $name).frame(maxWidth: 260)
      ForEach(group.cards.compactMap(state.book.card), id: \.id) { card in
        Toggle(
          isOn: Binding(
            get: { !out.contains(card.id) },
            set: { if $0 { out.remove(card.id) } else { out.insert(card.id) } })
        ) {
          Text(card.title)
          Text(card.line).lineLimit(1)
        }
        .toggleStyle(.checkbox)
      }
    } label: {
      HStack {
        Text(group.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
        Text(
          out.isEmpty
            ? "\(group.cards.count) skills" : "\(kept.count) of \(group.cards.count) skills"
        )
        .font(.system(size: 12)).foregroundStyle(.secondary)
        Spacer()
        // The same skills make one card only. A second card would be a copy.
        let saved = state.book.hasCombo(kept)
        Button(saved ? "Saved" : "Make Card") { save(kept) }
          .disabled(saved || kept.count < 2 || name.trimmingCharacters(in: .whitespaces).isEmpty)
          .accessibilityLabel("Make a card from \(group.title)")
      }
    }
  }

  private func save(_ cards: [String]) {
    let title = name.trimmingCharacters(in: .whitespaces)
    let saved = state.book.change("“\(title)” is a card now. It is under Combos.") {
      try $0.saveCombo(name: title, cards: cards)
    }
    if let saved { state.selected = saved }
  }
}
