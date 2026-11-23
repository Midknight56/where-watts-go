import SwiftUI

/// The send sheet for a job that waits in the queue (a rate schedule): the exact text that will go up, with Send
/// allowed offline because the job sends later. The job logs the payload when it really sends.
struct WattsQueueSheet: View {
  let request: AppModel.SendRequest
  let onSend: () -> Void
  let onNotNow: () -> Void

  var body: some View {
    ScreenFrame(title: S.t("up.title"), close: onNotNow, closeLabel: S.t("up.not_now")) {
      Text(request.title).font(T.bodyBold).foregroundStyle(T.p.text)
      HStack(spacing: T.gap) {
        ChipView(text: request.modelName, kind: .cloud, icon: T.icon.cloud)
        ChipView(text: Bytes.text(request.text.utf8.count))
      }
      SectionTitle(S.t("up.text_exact"))
      Text(request.text).font(T.body).foregroundStyle(T.p.text).textSelection(.enabled)
    } bar: {
      VStack(spacing: T.gap) {
        MainButton(title: S.t("up.send"), id: "up.send", action: onSend)
        Button(S.t("up.not_now"), action: onNotNow).buttonStyle(.sandbagSecond)
      }
      .padding(T.edge)
    }
    .interactiveDismissDisabled()
  }
}
