# TinyASRSwift

A lightweight, zero-dependency Swift Package wrapping [dkaraush/tinyasr](https://github.com/dkaraush/tinyasr) (quantized INT4 Zipformer ASR + Silero VAD, Apache-2.0) for native macOS apps.

- **Prebuilt Universal (`arm64` + `x86_64`) `CTinyASR.xcframework`** — drop into Xcode or SwiftPM without requiring a Rust toolchain; supports Universal macOS Archives out of the box.
- **On-demand model downloads with live progress** — download ~31 MB language packs (English + 75 languages) only when needed, automatically decompressed from `.tzf.gz` via system `zlib`.
- **Real-time streaming + Apple Silicon GCD parallelism** — ~155× realtime on Apple Silicon with live partial transcripts, second-pass refinement, punctuation, and end-of-turn detection.
- **Native context biasing** — pass domain vocabulary or project names via `setContext(...)` so technical terms transcribe accurately.
- **Built-in 16 kHz `AVAudioEngine` microphone helper** (`TinyASRMicrophone`).

## Installation

Add `TinyASRSwift` via Swift Package Manager:

```swift
dependencies: [
    .package(url: "https://github.com/davek-ai/TinyASRSwift.git", from: "0.1.1"),
]
```

## Quick Start

```swift
import TinyASRSwift

let manager = TinyASRModelManager()
let english = TinyASRCatalog.defaultEnglishPack

// 1. Download Silero VAD (~1.9 MB) + English pack (~30.7 MB) with progress
let paths = try await manager.download(english) { progress in
    print(progress.stage.rawValue, progress.formattedProgress)
}

// 2. Load model (auto-configures GCD parallelism on Apple Silicon)
let model = try TinyASRModel(asrModelURL: paths.modelURL, vadModelURL: paths.vadURL)

// 3. Start a streaming session with optional domain context biasing
let session = try model.startSession(language: "en")
session.setContext(title: "Dotkeep", description: "Supabase Stripe Anthropic Vercel SwiftUI")

// 4. Stream 16 kHz mono Float32 samples from TinyASRMicrophone
var transcript = TinyASRTranscriptAccumulator()
let mic = TinyASRMicrophone()
try mic.start(onSamples: { samples in
    let events = session.push(samples: samples)
    transcript.apply(events)
    print(transcript.fullText)
}, onLevel: { level in
    // 0...1 audio meter
})
```

## Rebuilding `CTinyASR.xcframework`

Requires Rust (`cargo`, `rustup`) and Xcode Command Line Tools:

```bash
./scripts/build-xcframework.sh
```

## License

Apache License 2.0 — see [LICENSE](LICENSE). Upstream Rust engine and model files by [dkaraush/tinyasr](https://github.com/dkaraush/tinyasr) (Apache-2.0) and [Silero VAD](https://github.com/snakers4/silero-vad) (MIT).
