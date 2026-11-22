import WhereWattsGoLogic

enum WattsWording {
  static func cut(_ model: [CutText], thing: WattsThing, saving: Savings, currency: String, strings: DomainStrings) -> FilledCut {
    let names = [thing.name]
    let builtIn = builtinCut(thingName: thing.name, strings: strings)
    let candidate = model.first { $0.thingName.utf8.elementsEqual(thing.name.utf8) }
    let checked = candidate.flatMap { checkCutText($0, names: names).ok ? $0 : nil }
    return fillCut(checked ?? builtIn, names: names, saving: saving, currency: currency)
  }

  static func note(_ model: NoteText?, kind: NoteCase, values: [String: String], strings: DomainStrings) -> FilledNote {
    let checked = model.flatMap { checkNoteText($0).ok ? $0 : nil }
    return fillNote(checked ?? builtinNote(kind, strings: strings), values: values)
  }
}
