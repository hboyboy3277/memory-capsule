# Memory Capsule

![MIT License](https://img.shields.io/badge/license-MIT-green)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue)
![Swift](https://img.shields.io/badge/Swift-AppKit-orange)

A tiny native macOS menu bar monitor that warns you when memory pressure turns into real swap activity.

![Memory Capsule demo](docs/demo.gif)

Memory Capsule keeps the menu bar simple: it shows memory usage as a compact capsule, but it does not panic just because memory usage is high. The warning color changes only when macOS starts writing memory out through pageout/swap activity.

## Why

Many memory monitors turn orange or red at a fixed percentage such as 70% or 80%. On macOS, that can be misleading because the system is designed to cache aggressively and compress memory before performance actually degrades.

Memory Capsule treats swap writes as the meaningful signal:

- Green: no swap writes in the latest sample.
- Orange: macOS has started writing memory out through pageout/swap activity.
- Red: sustained swap pressure. Swap activity appeared in 3 consecutive samples and swap used is at least the larger of 1 GB or 10% of physical memory.

The percentage is still shown because it is useful context. The alert color is based on swap behavior.

## Features

- Native Swift/AppKit app.
- No Electron, Node runtime, or persistent helper script.
- Refreshes every 2 seconds.
- Compact menu bar capsule such as `68%`.
- Brief flash animation when the state rises from green to orange or orange to red.
- Menu details for used, available, wired, compressed, swap used, recent swap writes, and memory state.
- English by default.
- Built-in Simplified Chinese UI: choose `Language -> 简体中文` from the menu.
- Per-user LaunchAgent install for automatic startup after login.

## Install

Requires macOS 13 or later.

1. Download the latest `Memory-Capsule-*.dmg` from [Releases](https://github.com/hboyboy3277/memory-capsule/releases).
2. Open the DMG.
3. Drag `Memory Capsule.app` into `Applications`, then open it.

No Xcode or command line tools are needed to install the app.

> The first releases are not notarized yet. If macOS blocks the app, right-click `Memory Capsule.app`, choose `Open`, then confirm once.

## Development

Most people can ignore this section. It is only for building the app from source.

<details>
<summary>Build from source</summary>

Developer requirements:

- macOS 13 or later
- Xcode command line tools

Build from source:

```sh
make build
```

Package a release build:

```sh
make package
```

Install a local development build:

```sh
make install
```

Run temporarily:

```sh
make run
```

Uninstall:

```sh
make uninstall
```

Clean build output:

```sh
make clean
```

</details>

## Roadmap

- Signed and notarized release builds.
- Historical memory pressure chart.
- More configurable thresholds and notification behavior.
- Optional advanced view for swap, compression, and page activity.

## Contributing

Bug reports, feature ideas, and pull requests are welcome. If you notice confusing behavior, please open an issue with your macOS version, Mac model, memory size, and what Memory Capsule showed.

For code changes, please keep the app native and lightweight. The project intentionally avoids heavy runtimes and background services.

## License

MIT
