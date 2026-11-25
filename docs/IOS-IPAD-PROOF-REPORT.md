# Where Watts Go iPad proof

The model gate's Try it proof captures the main screen and crops to the first app window, converting its frame from points to pixels at the screen scale. This keeps the centered iPhone window intact on iPad. If the app fills the screen, the test attaches the original capture. The proof still checks for the On this device chip.

The proof skips on a simulator unless `PHONE_FAKE=1` is set in the test runner. Set `TEST_RUNNER_PHONE_FAKE=1` on `xcodebuild test` to exercise the scripted path. Physical devices run the real model by default.

The proof file type-checked for both device and simulator with Xcode 27.2. The SDK reports a deprecation warning for `UIScreen.main.scale`, which supplies the display scale to the test runner outside the app's window scene.

The simulator build-for-testing attempt wrote its [build log](../../build-ip-where-watts-go/build.log) to the requested derived-data directory. Xcode stopped during Swift package manifest evaluation because the session denied its child sandbox. CoreSimulator is also inaccessible in this session. The simulator lane and physical iPad run still need to verify the UI and attachment.
