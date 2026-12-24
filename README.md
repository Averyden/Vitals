# Vitals

<p align="center">
  <img src="Vitals/Assets.xcassets/AppIcon.appiconset/icon_256x256@2x.png" width="128" alt="Vitals app icon">
</p>

A macOS menu bar app that shows your **Mac's pulse** — a tiny raymarched blob of liquid light whose heartbeat is your CPU, whose surface ripples with your network traffic, and whose color fades from teal to red as your battery drains.

Not HealthKit, not a heart rate sensor: the *Mac* is the organism, and every signal it needs is freely readable with zero permissions.

```
CPU load        →  heart rate (idle 55 BPM … panicked 165 BPM)
Network traffic →  waves across the surface, boiling under heavy downloads
Memory pressure →  turbulence of the surface noise
Battery level   →  hue (teal when full → red when low; charging shimmers)
User idle       →  hibernation: 22 BPM, dim, 12 fps
```

## Install

Requirements: macOS 13+, Xcode with the macOS SDK.

```bash
git clone https://github.com/Averyden/Vitals && cd Vitals
Tools/install.sh        # builds Release → ~/Applications/Vitals.app and launches it
```

Pin it to the Dock from `~/Applications` if you like — it's a menu bar agent (no Dock icon, no windows), so the blob itself is the app.

Quit via right-click on the blob → *Quit Vitals*, or `pkill -x Vitals`.

## Using it

**Menu bar** — left-click opens the dashboard; right-click opens Pause / Quit.

**Dashboard** — a live render of the same blob, a big BPM readout, a state word (`breathing` → `pounding` → `boiling` → `caffeinated` → `hibernating`), three stat pills, the last 60 seconds of CPU/network/memory/battery/idle as sparklines, and Pause / Settings / Quit.

**Settings** (⌘, or the dashboard's gear):

| Setting | What it does |
|---|---|
| Resting / Peak BPM | idle heart rate, and how hard it panics under load |
| Idle timeout | how soon hibernation kicks in |
| Color mode | Battery (teal→red), Daylight (drifts with time of day), or Fixed hue |
| Blob size | scales the orb itself, live |
| FPS cap | 60 / 30 / 12 — GPU vs. smoothness |
| Launch at login | via `SMAppService` |

## How it works

```
StatsEngine          1 Hz Task on the main actor
  CPU                host_statistics tick deltas
  Memory pressure    host_statistics64 (HOST_VM_INFO64)
  Network            getifaddrs byte deltas, log-normalized
  Battery            IOKit power sources
  Idle               CGEventSource seconds-since-last-input
  → EMA smoothing (fast attack, slow release) → Snapshot

BlobView (MTKView)   renders at 60 fps (12 when dormant)
  advances the beat phase and the noise phase per frame,
  fills a Uniforms struct, draws one fullscreen triangle whose
  fragment shader raymarches the blob: SDF sphere + fbm noise
  displacement + lub-dub beat envelope + traveling ripple waves,
  shaded with fake subsurface, fresnel rim, and a cosine palette.
```

The Metal shader lives as a Swift string in `ShaderSource.swift` and is compiled at runtime — no `.metal` target membership to babysit. `Uniforms.swift` is its byte-exact mirror (stride asserted in Debug).

No permissions are required for anything above; the app is sandboxed off purely so idle-time detection stays simple.

## Repo layout

```
Vitals.xcodeproj          Xcode project (folder-references Vitals/, so new files just work)
Vitals/                   app sources (see "How it works")
Tools/install.sh          build Release → ~/Applications, relaunch
Tools/make-icon.swift     renders the live shader to a 1024² frame and writes the app icon ladder
HANDOFF.md                the original design document, updated as the app was built
```

Regenerating the icon after retuning the shader:

```bash
swift Tools/make-icon.swift
```

## Debugging

```bash
VITALS_LOG=1 <path to app>    # 1 Hz stats dump to stdout
VITALS_BIG=1 <path to app>    # 600×600 debug window with the same renderer
```

Sanity tests: `yes > /dev/null` spikes the BPM within seconds; a large download sends ripples; leaving the machine alone sends it to sleep.
