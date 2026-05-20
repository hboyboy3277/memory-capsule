# Memory Capsule

A tiny native macOS menu bar monitor for memory pressure.

- Native Swift/AppKit app. No Electron, Node runtime, or persistent helper script.
- Refreshes every 2 seconds and renders a compact capsule such as `68%` in the menu bar.
- The capsule still displays memory usage percentage, but warning colors are based on swap activity instead of a fixed usage percentage.
- Green means no swap writes are happening in the latest sample.
- Orange means macOS has started writing memory out through pageout/swap activity.
- Red means sustained swap pressure: swap activity has appeared in 3 consecutive samples and swap used is at least the larger of 1 GB or 10% of physical memory.
- The capsule briefly flashes when the state rises from green to orange or orange to red.
- The menu shows used, available, wired, compressed, swap used, recent swap writes, and memory state.
- English is the default UI language. Use `Language -> 简体中文` in the menu to switch to Simplified Chinese.
- Install places the app in `~/Applications` and starts it with a per-user LaunchAgent.

## Requirements

- macOS 13 or later
- Xcode command line tools

## Usage

Install:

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

## License

MIT
