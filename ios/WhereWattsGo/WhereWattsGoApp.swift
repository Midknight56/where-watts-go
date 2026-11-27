import SwiftUI

@main
struct WhereWattsGoApp: App {
  @State private var app: AppModel
  @State private var nav: Nav
  @State private var watts: WattsNavigation
  @State private var ask = WattsAsk.shared

  init() {
    _ = S.table
    T.registerFonts()
    let routes = WattsNavigation()
    let shellNav = Nav()
    _nav = State(initialValue: shellNav)
    _watts = State(initialValue: routes)
    let model: AppModel
    if Launch.fresh {
      // Like a reinstall: the kit gives a new sign in, so forget the last run's owner too, or the new id reads as an
      // account switch that reloads the store in the middle of setup.
      UserDefaults.standard.removeObject(forKey: AppModel.ownerKey)
      let temp = FileManager.default.temporaryDirectory.appending(path: "where-watts-go-fresh-\(UUID().uuidString)")
      model = AppModel(folder: temp, online: !Launch.offline)
    } else {
      model = AppModel(online: !Launch.offline)
    }
    #if DEBUG
    if let out = Launch.value("-renderIcon") { Icon.render(to: out); exit(0) }
    if Launch.screen == "S2" { model.prefs.tourDone = true; model.savePrefs() }
    if Launch.seed { model.startWorkspace(name: S.nameHint, fields: WorkspaceSample.fields) }
    WattsDebug.prepare(model, routes: routes, nav: shellNav)
    _app = State(initialValue: ShellTestScenario.launched?.prepare(model) ?? model)
    #else
    _app = State(initialValue: model)
    #endif
  }

  var body: some Scene {
    WindowGroup {
      root
        .environment(app)
        .environment(nav)
        .environment(watts)
        .preferredColorScheme(T.p.hasDark ? nil : .light)
        .tint(T.p.accent)
        .onOpenURL { GoogleSignInReturn.handle($0) }
        .sheet(item: Binding(get: { nav.sheet == .ledger ? nil : ask.request }, set: { ask.request = $0 })) { request in
          if ask.queued {
            WattsQueueSheet(request: request, onSend: { ask.finish(true) }, onNotNow: { ask.finish(false) })
          } else {
            SendSheet(request: request, onSend: { ask.finish(true) }, onNotNow: { ask.finish(false) }).environment(app)
          }
        }
        .sheet(isPresented: .constant(!app.syncConflicts.isEmpty)) {
          if let c = app.syncConflicts.first { ConflictSheet(change: c).environment(app) }
        }
    }
  }

  @ViewBuilder private var root: some View {
    #if DEBUG
    let view = Group {
      if let scenario = ShellTestScenario.launched {
        scenario.root(app: app)
      } else {
        RootView()
      }
    }
    if Launch.textScale != nil {
      view.dynamicTypeSize(.xxxLarge)
    } else {
      view
    }
    #else
    RootView()
    #endif
  }
}

/// An existing workspace always opens the main tabs.
struct RootView: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @State private var launched = false

  var body: some View {
    @Bindable var nav = nav
    Group {
      if app.storeUnreadable {
        // A damaged or locked file: say so and save nothing until it reads (never start empty over it).
        VStack(alignment: .leading, spacing: T.gap) {
          ErrorLine(text: S.t("err.load"))
          Button(S.t("common.retry")) { app.retryLoad() }.buttonStyle(.sandbag).accessibilityIdentifier("store-retry")
        }
        .padding(T.pad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(T.p.background)
      } else if let workspace = app.workspace {
        MainTabs(workspace: workspace)
      } else if !app.prefs.tourDone {
        TourScreen { app.finishTour(skipped: $0) }
      } else {
        SetupScreen { nav.tab = .home }
      }
    }
    .background(T.p.background.ignoresSafeArea())
    .frame(maxWidth: Launch.value("-width").flatMap(Double.init).map { CGFloat($0) } ?? .infinity)
    .fullScreenCover(item: $nav.sheet) { sheet in
      SheetHost(sheet: sheet)
        .environment(app).environment(nav)
        .preferredColorScheme(T.p.hasDark ? nil : .light)
        .tint(T.p.accent)
    }
    .onAppear {
      guard !launched else { return }
      launched = true
      Launcher.apply(nav: nav)
    }
  }
}

struct MainTabs: View {
  let workspace: Workspace
  @Environment(Nav.self) private var nav
  @Environment(WattsNavigation.self) private var watts
  /// The tabs step aside while the keyboard is up, so they never sit on the field being typed in.
  @State private var keyboardUp = false

  var body: some View {
    VStack(spacing: T.space.none) {
      // A task screen (any opened route) brings its own header with Back and drops the tab bar.
      if watts.path.isEmpty {
        TopBar(title: nil, showStatus: { nav.sheet = .status }, openLedger: { nav.sheet = .ledger })
      }
      if let route = watts.path.last {
        WattsDestination(route: route).id(route)
      } else {
        Group {
          switch nav.tab {
          case .home: HomeScreen(workspace: workspace)
          case .bills: WattsBills()
          case .meter: WattsMeter()
          case .more: MoreScreen()
          }
        }
        .padding(.top, T.gap)
      }
      if !keyboardUp && watts.path.isEmpty {
        BottomBar(tab: Binding(get: { nav.tab }, set: { tab in
          watts.path.removeAll()
          nav.tab = tab
        }))
        .layoutPriority(1)
      }
    }
    .background(T.p.background.ignoresSafeArea())
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
  }
}
