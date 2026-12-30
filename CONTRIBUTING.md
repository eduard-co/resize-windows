# Contributing

The project is a plain Swift package with no dependencies. Open the folder in Xcode, or use the
command line.

```sh
swift build              # compile
swift test               # run the tests
scripts/build-app.sh     # build "build/Resize Windows.app"
```

Use the app bundle rather than `swift run` to try the app: with `swift run`, macOS asks for
Accessibility access for your terminal instead of for Resize Windows.

## Accessibility access and rebuilding

By default the app gets an ad-hoc signature, which changes with every build. macOS then treats the
new build as a different app, and access can stop working even though its switch still looks on.
Reset it and allow the app again:

```sh
tccutil reset Accessibility com.eduard-co.resize-windows
```

To avoid this, sign with a certificate. A free Apple Development certificate from Xcode works:

```sh
security find-identity -v -p codesigning
CODESIGN_IDENTITY="Apple Development: …" scripts/build-app.sh
```

## Tests

The unit tests run anywhere. One extra test resizes a real TextEdit window; it needs Accessibility
access for your terminal, so it is off by default:

```sh
LIVE_WINDOW_TESTS=1 swift test
```

CI runs all of them on every push.

## Adding a resolution

Add it to `AspectRatio.resolutions` in `Sources/ResizeWindowsCore/Resolution.swift`, in size order,
and to the table in the README. The tests check the order and the ratio.
