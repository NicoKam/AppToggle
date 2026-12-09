# KeyboardShortcuts 3.1.0

Upstream: https://github.com/sindresorhus/KeyboardShortcuts/tree/3.1.0  
Commit: `772133d9dbe800fdac0473226822994c5c162c58`  
License: MIT, see `license`.

The upstream package was resolved and checked out by SwiftPM. This directory keeps the upstream sources, resources, and license for offline builds. The local CLT lacks the SwiftUI `Entry` and Preview macro plugins, so the vendored copy uses an equivalent `EnvironmentKey`, drops development-only previews and the upstream test target, and finds its resource bundle under a packaged app’s `Contents/Resources` before falling back to SwiftPM’s derived location. AppToggle uses the library’s shortcut parser, formatter, and system conflict check. The app's one Carbon adapter owns registration and exposes the actual OSStatus.
