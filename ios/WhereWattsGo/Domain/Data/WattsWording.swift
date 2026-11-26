import WhereWattsGoLogic

enum WattsWording {
  static func cut(thing: WattsThing, saving: Savings, currency: String, strings: DomainStrings) -> FilledCut {
    fillCut(builtinCut(thingName: thing.name, strings: strings), names: [thing.name], saving: saving, currency: currency)
  }

  static func note(_ request: String?, kind: NoteCase, values: [String: String], strings: DomainStrings) -> FilledNote {
    fillNote(builtinNote(kind, request: request, strings: strings), values: values)
  }
}
