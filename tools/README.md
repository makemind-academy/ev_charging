# tools

What every `verify.py` in this tree imports. Nothing here is a sample.

- `appplayer.py` — drives one AppPlayer over its debug MCP (port 7931): registers a server app or installs a bundle,
  restarts the player, opens the app from the launcher, reads the painted text, taps, types, screenshots. The same
  player a reader has; the driver only presses what a finger would.
- `mcpclient.py` — a minimal MCP client over stdio or streamable HTTP, for the claims a sample makes about its server
  alone (what it refuses, what two tools return in sequence). `serve_http` starts a server in `--http=<port>` mode and
  stops its whole process group.
- `serve_bundle.dart` — copied into a server's `bin/` when the server serves its own pages: registers `ui://app`,
  `ui://app/info` and `ui://pages/<name>` from a `.mbd` folder next to it.

## Requirements

- AppPlayer on the computer that runs the sample. Get AppPlayer for your computer from Market
  (https://market.appplayer.app/get/appplayer-pro), or build it yourself from the public source (https://academy.makemind.dev/en/guides/appplayer-build-from-source). The driver works with
  either and finds the one in `/Applications` on its own.

  To build it yourself you need the Flutter SDK and Xcode. Built this way on an Apple silicon Mac with Flutter 3.50 and
  Xcode 27.2:

  ```bash
  git clone https://github.com/app-appplayer/appplayer
  cd appplayer
  flutter build macos --release --no-tree-shake-icons
  export APPPLAYER_APP="$PWD/build/macos/Build/Products/Release/AppPlayer.app"
  ```

  Without `--no-tree-shake-icons` the build stops at `Avoid non-constant invocations of IconData`. The app carries
  code for both Apple silicon and Intel and is signed for this Mac only.

  If `flutter build macos` stops at `FlutterMacOS does not contain architectures "arm64 x86_64"` (seen with Flutter
  3.44), build for Apple silicon only in two steps:

  ```bash
  flutter build macos --release --config-only --no-tree-shake-icons
  xcodebuild -workspace macos/Runner.xcworkspace -scheme Runner -configuration Release \
    -derivedDataPath build/macos ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build
  ```

  `APPPLAYER_APP` defaults to the first of `/Applications/AppPlayer Pro.app` and `/Applications/AppPlayer.app`, so
  copying the built app there works too. The driver switches on Settings → Developer → Debug MCP itself before it
  launches the player, and picks the debug port that player listens on.

  If a sample's tile opens and stays on the spinner, the player is waiting for permission to read the folder the
  sample is in. A freshly built app has to be allowed into Desktop, Documents and Downloads once (the system asks, or
  System Settings → Privacy & Security → Files and Folders); a sample cloned anywhere else opens without asking.
- One player. The driver kills whatever owns the port and relaunches that app; it never starts a second instance.
- Dart SDK on `PATH` for the servers; a C compiler for the simulators (`cc`).
