import WhereWattsGoLogic

enum WattsWording {
  static func cut(_ model: [CutText], thing: WattsThing, saving: Savings, currency: String,
                  strings: DomainStrings) -> (line: FilledCut, usedDraft: Bool) {
    let names = [thing.name]
    let builtIn = builtinCut(thingName: thing.name, strings: strings)
    let candidate = model.first { $0.thingName.utf8.elementsEqual(thing.name.utf8) }
    let checked = candidate.flatMap { checkCutText($0, names: names).ok ? $0 : nil }
    let line = fillCut(checked ?? builtIn, names: names, saving: saving, currency: currency)
    return (line, checked != nil && line.ok)
  }

  static func note(_ model: NoteText?, kind: NoteCase, values: [String: String],
                   strings: DomainStrings) -> (note: FilledNote, usedDraft: Bool) {
    let checked = model.flatMap { checkNoteText($0).ok ? $0 : nil }
    let note = fillNote(checked ?? builtinNote(kind, strings: strings), values: values)
    return (note, checked != nil && note.ok)
  }
}
