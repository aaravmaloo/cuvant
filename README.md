<div align="center">

<br />

<img src="brand/cuvant-icon.png" alt="Cuvant app icon" width="124" height="124" />

<h1>Cuvant</h1>

<p>
  <strong>Say what you want done. Cuvant sees your Mac, uses its own cursor, and does it for you.</strong>
</p>

<p>
  <img src="https://img.shields.io/badge/macOS-15%2B-0B0D12?style=for-the-badge&logo=apple&logoColor=white" alt="macOS 15+" />
  <img src="https://img.shields.io/badge/Swift-6-F05138?style=for-the-badge&logo=swift&logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/Dependencies-Zero-0B0D12?style=for-the-badge" alt="Zero external dependencies" />
  <img src="https://img.shields.io/badge/Voice-Gemini%20Live-1A73E8?style=for-the-badge&logo=googlegemini&logoColor=white" alt="Gemini Live" />
  <img src="https://img.shields.io/badge/Brain-ChatGPT%20%2F%20Codex-10A37F?style=for-the-badge&logo=openai&logoColor=white" alt="ChatGPT via Codex" />
  <img src="https://img.shields.io/badge/Safety-Hold--to--Allow-D62129?style=for-the-badge" alt="Hold-to-allow safety gate" />
</p>

<p>
  <a href="#what-it-does">What it does</a> •
  <a href="#architecture">Architecture</a> •
  <a href="#safety">Safety</a> •
  <a href="#live-canvas">Live canvas</a> •
  <a href="#quick-start">Quick start</a> •
  <a href="#shortcuts-and-cli">Shortcuts &amp; CLI</a> •
  <a href="#configuration">Configuration</a> •
  <a href="#testing">Testing</a>
</p>

<br />

</div>

Cuvant is a macOS menu bar app written in Swift with no external packages. It builds on Apple frameworks (`SwiftUI`, `AppKit`, `ScreenCaptureKit`, `AVFoundation`, `ApplicationServices`, `Carbon`, `Security`, and `CoreImage`).

Press `Ctrl + Space` and say or type a request. Cuvant listens through Gemini Live, looks at your screen, and runs desktop actions through your own ChatGPT plan via local Codex. When a step could send something, delete something, or spend money, it pauses and asks you to hold `Tab` before going ahead.

## What it does

| Area | Behavior |
| :--- | :--- |
| **Voice and typing** | Streams 16 kHz mono PCM16 audio over WebSocket to Gemini Live (`gemini-4-live`) for spoken requests and live transcription. Press `Ctrl + Space` anytime to type in the floating Command Bar without taking focus away from your current app. Typed requests keep working if the mic is off or unreachable. |
| **Own cursor, untouched mouse** | Shows its own animated pointer on screen, scaled to your macOS Accessibility pointer size, with directional lean and click ripples. Standard left-clicks go through Accessibility (`AXPress` or focus) first so your physical mouse stays put. When a real click, drag, or scroll is needed, Cuvant waits until your mouse has been still for `600 ms`, runs the input, and puts your pointer back. |
| **Working alongside you** | You can keep using your Mac while a task runs. Speaking or typing mid-task steers the active turn (`turn/steer`). If you click inside the window Cuvant is about to act on, `UserInputMonitor` catches it and makes the brain look at a fresh screenshot first. |
| **Transparent screen canvas** | Streams JSONL drawing commands (`write`, `stroke`, `arrow`, `circle`, `box`, `change`, `erase`) onto a click-through overlay over every display. Screenshots include the canvas and hide Cuvant's badge and cursor, so the model can see what it drew and fix mistakes. |
| **Two-stage safety gate** | Pairs local rules (`SafetyGate`) with an independent Gemini judge (`gemini-3.1-flash-lite`). Sensitive steps pause in the top pill and ask you to hold `Tab` for `0.5s`, `1.2s`, or `3.0s` depending on risk, so an accidental tap cannot approve them. |
| **Fast and slow modes** | Switch between **Fast** (`hare.fill`, low reasoning effort, fewer steps, 4 to 8 stroke sketches) and **Slow** (`tortoise.fill`, medium effort, extra verification, fuller drawings) from the floating pill or the menu bar. |
| **Screen settling** | Captures with `ScreenCaptureKit`, compares 16×16 luma cells (`FrameSignature` and `ScreenChanges`) until animations settle, waits while browser pages report they are still loading, and reports changed pixel regions to the brain. |
| **Existing accounts** | Runs on your existing ChatGPT plan through a locked-down local `codex app-server` profile plus a free Google AI Studio Gemini API key stored in your macOS Keychain. |

## Architecture

Listening, planning, judging risk, and executing input run as separate pieces so no model gets direct, unchecked control of your Mac.

```mermaid
flowchart LR
    subgraph Input["Input and control"]
        Mic["Microphone (16 kHz PCM16)"]
        Bar["CommandBar (Ctrl + Space)"]
        Monitor["UserInputMonitor (Esc Esc, quiet mouse)"]
    end

    subgraph Ears["Voice"]
        GeminiLive["GeminiLiveClient (gemini-4-live WS)"]
        Voice["VoiceInput (use_computer / stop_computer)"]
    end

    subgraph Brain["Brain"]
        Codex["ComputerBrain (codex app-server, gpt-6.1-terra)"]
    end

    subgraph Operator["Execution and safety"]
        Desktop["DesktopOperator"]
        Gate["SafetyGate (local rules)"]
        Judge["ApprovalJudge (gemini-3.1-flash-lite)"]
        Hold["Approval (Hold Tab / Esc)"]
        Exec["ActionExecutor (AX ElementPresser -> CGEvent)"]
    end

    subgraph Screen["Perception and overlay"]
        Capture["ScreenCapture (ScreenCaptureKit, settle and diff)"]
        Overlay["ScreenOverlay (CanvasView, AgentCursor, answers)"]
    end

    Mic --> GeminiLive --> Voice --> Desktop
    Bar --> Desktop
    Monitor -. "Interrupt / yield" .-> Desktop

    Desktop <-->|"act tool + screenshots"| Codex
    Codex -. "Streaming text and JSONL sketch" .-> Overlay

    Desktop --> Gate
    Gate -->|"allow"| Exec
    Gate -->|"judge"| Judge --> Hold --> Exec
    Gate -->|"password field"| Hold
    Exec --> Capture --> Desktop
```

### Models and roles

| Role | Default model | Transport | Auth and storage |
| :--- | :--- | :--- | :--- |
| **Voice** | `gemini-4-live` | Gemini `BidiGenerateContent` WebSocket (16 kHz PCM16, sliding context compression) | Gemini API key in macOS Keychain |
| **Brain** | `gpt-6.1-terra` | Local `codex app-server` JSON-RPC over stdio (one dynamic tool: `act`) | Your ChatGPT account in an isolated `CODEX_HOME` |
| **Approval judge** | `gemini-3.1-flash-lite` | Gemini REST `generateContent` (structured JSON schema, minimal thinking, 4s timeout) | Gemini API key in macOS Keychain |

Cuvant runs Codex with a separate `CODEX_HOME` at `~/Library/Application Support/Cuvant/codex` using [`Config/codex.toml`](Config/codex.toml). That profile disables every built-in Codex tool (`shell_tool`, `unified_exec`, `web_search`, `computer_use`, `browser_use`, `plugins`, `apps`, `hooks`, `multi_agent`, and the rest) and sets the sandbox to `read-only`. The brain can touch your Mac only through Cuvant's `act` tool, so every action passes through the safety gate.

## Safety

Cuvant treats everything on screen (web pages, emails, chats, UI labels) as untrusted data.

1. **Self-protection.** `SafetyGate` refuses any action aimed at Cuvant's own windows (`target.isCuvant`), so the model cannot click or approve its own prompts.
2. **Password fields.** Typing into an `AXSecureTextField` always asks for approval first, and Cuvant never keeps the typed password in `lastTyped`.
3. **Local pre-filter.** `SafetyGate` flags:
   - clicks, element presses, and drags whose Accessibility label or stated purpose contains sensitive words (`send`, `delete`, `pay`, `buy`, `publish`, `merge`, `deploy`, `allow`, `authorize`, `uninstall`, and others in `Config/config.json`)
   - risky shortcuts (`cmd+return`, `cmd+delete`, `cmd+shift+delete`, `cmd+option+shift+delete`, `cmd+shift+d`, `cmd+q`)
   - pressing `Return` or typing newlines in terminals and chat apps (`Terminal`, `iTerm2`, `Ghostty`, `Warp`, `VS Code`, `Cursor`, `Messages`, `Slack`, `WhatsApp`, `Discord`, `Telegram`, `Microsoft Teams`)
4. **Severity rating and hold-to-allow.** `ApprovalJudge` checks each flagged step against your request and the Accessibility labels read from the screen, with prompt-injection rules in `Config/approval-instruction.md`. Even if you explicitly asked for an action, `high` severity steps still require approval:

   | Severity | Hold `Tab` | Fill color | Examples |
   | :--- | :---: | :---: | :--- |
   | **`none`** | Auto-allowed | None | Opening, reading, searching, scrolling, or opening a compose window or draft |
   | **`low`** | **`0.5s`** | Blue | Easy-to-undo changes such as liking, archiving, moving to Trash, or quitting an app |
   | **`medium`** | **`1.2s`** | Amber | Sending messages or email, posting, clicking Allow or Authorize, installing software, or running mutating commands |
   | **`high`** | **`3.0s`** | Red | Spending money, permanent deletion or overwrite, account or security changes, merging or deploying, or suspected prompt injection |

5. **Fail-safe and kill switch.** If Gemini is unreachable or times out after `4s`, Cuvant falls back to `medium` approval. Pressing `Esc` twice within 1 second stops any running action, refuses pending prompts, and ends the session.

## Live canvas

Cuvant places a borderless, click-through `CanvasView` over every display. When the brain writes a line starting with `{`, `MessageReader` parses it right away and `Pen` draws strokes at hand speed while the rest of the message streams in:

```jsonl
{"title":"Pointing out Export"}
{"circle":"export-btn","around":[1210,60,1290,92],"color":"red"}
{"write":"hint","at":[980,120],"text":"Export as PDF here","size":24}
{"arrow":"to-export","from":[1180,132],"to":[1210,76],"color":"teal"}
{"box":"card","items":["hint"],"color":"black","fill":"white"}
```

| Command | What it does |
| :--- | :--- |
| `title` | Sets the short task title in the Command Bar without drawing on the canvas |
| `write` | Places text at pixel `[x, y]` with auto-contrasting paper or a transparent background |
| `stroke` | Draws an SVG path (`M`, `L`, `H`, `V`, `C`, `S`, `Q`, `T`, `A`, `Z`) with fill and stroke width |
| `arrow` | Draws a curved arrow with an open arrowhead |
| `circle` | Draws an ellipse padded around a `[left, top, right, bottom]` box |
| `box` | Draws a rounded rectangle behind a list of named items |
| `change` | Moves, scales, recolors, or rewords an existing item in place |
| `erase` | Removes one named item (`{"erase":"hint"}`) or clears the whole canvas (`{"erase":"all"}`) |

Drawings stay visible between requests until the brain erases them or you click the eraser button in the Command Bar.

## Quick start

### Prerequisites

- **macOS 15.0 (Sequoia)** or later
- **Swift 6** / Xcode Command Line Tools (`xcode-select --install`)
- **ChatGPT account** with either `codex` on your `PATH` or the [ChatGPT macOS app](https://chatgpt.com/download) installed (Cuvant finds the `codex` binary inside the ChatGPT app bundle)
- **Gemini API key** from [Google AI Studio](https://aistudio.google.com/apikey)

### Build and run

Use [`scripts/bundle.sh`](scripts/bundle.sh) instead of `swift run`. It compiles a release build, sets the current macOS SDK version with `vtool`, copies `Config/` and `brand/Cuvant.icns`, and signs `build/Cuvant.app` with your local `Apple Development` certificate if one is installed so macOS permissions survive rebuilds.

```bash
git clone <repository-url>
cd cuvant
./scripts/bundle.sh
open build/Cuvant.app
```

### First-run setup

On first launch, Cuvant opens a 6-step setup window:

1. **Welcome.** Short overview of voice and cursor operation.
2. **Connect ChatGPT.** Reuses your existing `~/.codex/auth.json` login, or opens a browser sign-in for Cuvant's isolated profile.
3. **Add Gemini API key.** Tests the key against Google's models endpoint and saves it to your macOS Keychain (`service: "Cuvant"`).
4. **Permissions.** Checks and links directly to the three macOS Privacy panels Cuvant needs:

   | Permission | Why Cuvant needs it |
   | :--- | :--- |
   | **Microphone** | Streams 16 kHz audio to Gemini Live during a session |
   | **Accessibility** | Reads UI labels, presses controls via `AXPress`, sends synthetic input, and listens for `Esc Esc` and `Hold Tab` |
   | **Screen Recording** | Captures the active display via `ScreenCaptureKit` while hiding Cuvant's badge and cursor |

5. **Practice.** Lets you try `Ctrl + Space` and `Hold Tab` locally with no network calls or plan usage.
6. **Ready.** Optional **Open at Login** toggle. After that, Cuvant stays in your menu bar.

## Shortcuts and CLI

### Keyboard shortcuts

| Shortcut | Action |
| :--- | :--- |
| **`Ctrl + Space`** | Global shortcut to start a session, or open and close the typed request field |
| **`Hold Tab`** | Approves a gated step (`0.5s` low, `1.2s` medium, `3.0s` high). Clicking and holding **Allow** also works in password fields |
| **`Esc`** | Refuses a pending approval prompt or closes the typing field |
| **`Esc` `Esc`** *(within 1s)* | Emergency stop. Interrupts actions, refuses open approvals, and stops Cuvant from any app |

### CLI modes

You can run the binary inside `Cuvant.app` directly from Terminal.

#### `--ask`

Runs one or more typed requests in order without opening the microphone, and prints timestamped actions, titles, and answers:

```bash
build/Cuvant.app/Contents/MacOS/Cuvant --ask \
  "Open Calculator and compute 42 * 17" \
  "Circle the result on screen"
```

#### `--diagnose`

Checks permissions, config loading, installed app discovery, and `ScreenCaptureKit` capture and settle times. It also runs synthetic clicks, shortcuts, and Unicode typing in a temporary test window (verifying they are not mistaken for physical input) and records 2 seconds of 16 kHz microphone audio. Nothing leaves your Mac.

```bash
build/Cuvant.app/Contents/MacOS/Cuvant --diagnose
```

## Desktop actions

<details>
<summary><strong>All 11 actions in the <code>act</code> tool</strong> (<code>Sources/Cuvant/Brain/ActTool.swift</code>)</summary>

| Action | Arguments | Behavior |
| :--- | :--- | :--- |
| `click` | `x`, `y`, `purpose`, optional `button`, `count`, `modifiers` | Uses Accessibility `AXPress` first for standard left-clicks, and falls back to a quiet-mouse `CGEvent` click on a repeat or special click |
| `click_element` | `id`, `purpose` | Clicks an element by ID from the latest `list_elements` response |
| `list_elements` | *(none)* | Lists up to `150` labeled Accessibility controls in the frontmost app |
| `move` | `x`, `y` | Moves the pointer for hover states after waiting for a quiet mouse |
| `drag` | `x`, `y`, `to_x`, `to_y`, `purpose` | 12-step interpolated mouse drag with a guaranteed mouse-up if cancelled |
| `type_text` | `text` | Types Unicode one key event per character regardless of keyboard layout; newlines press `Return` |
| `press_keys` | `keys`, `purpose` | Presses key combos such as `cmd+l`, `cmd+shift+4`, `tab`, `return`, `escape`, or arrow keys |
| `scroll` | `x`, `y`, `direction`, optional `lines` | Sends line-based horizontal or vertical scroll wheel events at `[x, y]` |
| `open_app` | `name` | Opens or focuses an installed app from `AppCatalog` and waits until it is in front |
| `open_url` | `url` | Opens an `http` or `https` URL in your default browser |
| `wait` | `seconds` | Waits up to `10s` for in-app loading (browser page loads are awaited automatically) |

</details>

## Configuration

Runtime settings and system prompts are stored in [`Config/`](Config/). `bundle.sh` copies this folder into `Cuvant.app/Contents/Resources/Config`, and the standalone binary reads `./Config` directly.

| File | Purpose |
| :--- | :--- |
| [`Config/config.json`](Config/config.json) | Model IDs (`brainModel`, `voiceModel`, `approvalModel`), effort tiers (`fast` and `slow`), screenshot max width (`1920`) and JPEG quality (`0.7`), settle timing, `300s` idle timeout, hold durations, sensitive words, confirm shortcuts, and risky-`Return` bundle IDs |
| [`Config/codex.toml`](Config/codex.toml) | Locked-down Codex feature flags with all built-in tools disabled |
| [`Config/voice-instruction.md`](Config/voice-instruction.md) | System prompt for Gemini Live (speech handoff, small talk, and prompt-injection rules) |
| [`Config/brain-instruction.md`](Config/brain-instruction.md) | System prompt for the brain (Fast and Slow behavior, batching, and canvas commands) |
| [`Config/approval-instruction.md`](Config/approval-instruction.md) | System prompt for Gemini Approval Judge (effect summary, severity rules, and injection checks) |

### Local data and logs

- **Session logs:** `~/Library/Logs/Cuvant/YYYY-MM-DD.log` (`0600` file permissions)
- **Isolated Codex home:** `~/Library/Application Support/Cuvant/codex/`
- **Gemini API key:** macOS Keychain (`service: "Cuvant"`, `account: "Gemini API key"`)

## Project layout

```text
cuvant/
├── Package.swift                 # Swift 6.0 package, macOS 15+, no external dependencies
├── Config/                       # Runtime config, Codex lockdown profile, and Markdown prompts
├── brand/                        # App icon (.icns/.png/.svg), menu bar templates, adaptive marks
├── scripts/
│   ├── bundle.sh                 # Release build, vtool SDK stamp, resource bundle, and codesign
│   └── Info.plist                # Accessory menu bar app metadata and microphone usage text
├── Sources/Cuvant/
│   ├── Actions/                  # ActionExecutor, ElementPresser, SafetyGate, ApprovalJudge, UserInputMonitor
│   ├── App/                      # Entrypoint, AppDelegate, Agent, SessionController, HotKey, Diagnostics, CLI
│   ├── Audio/                    # AVAudioEngine 16 kHz mono PCM16 microphone capture and converter
│   ├── Brain/                    # ComputerBrain, CodexConnection, CodexHome, ChatGPTAccount, ActTool
│   ├── Capture/                  # ScreenCaptureKit capture, FrameSignature settle detection, ScreenChanges diff, AX reader
│   ├── Onboarding/               # 6-step SwiftUI setup wizard and local key practice
│   ├── Overlay/                  # Floating CommandBar pill, ApprovalPrompt hold button, AgentCursor, ScreenOverlay
│   ├── Sketch/                   # Streaming JSONL MessageReader, SVGPath parser, Pen, Canvas, and CanvasView
│   └── Voice/                    # GeminiLiveClient WebSocket, LiveProtocol, VoiceInput, VoiceTools
└── Tests/CuvantTests/            # Offline unit tests and opt-in live Voice, Brain, and Approval suites
```

## Testing

### Offline unit tests

Runs the offline suite covering action parsing, key combos, safety gate rules, live WebSocket protocol parsing, SVG and sketch commands, audio conversion, frame diffs, and onboarding state:

```bash
swift test
```

### Live integration tests

The repo also includes opt-in live suites (`LiveVoiceTests`, `LiveBrainTests`, and `LiveApprovalTests`):
- **Gemini Live** speech handoff using macOS `/usr/bin/say` synthetic audio
- **ChatGPT / Codex** computer-use behavior against rendered synthetic screens (no real clicks touch your desktop)
- **Gemini Approval Judge** severity ratings and prompt-injection checks

Put your `GEMINI_API_KEY` in `.env` (see [`.env.example`](.env.example)), make sure you are signed into Codex, and run:

```bash
cp .env.example .env
# Add GEMINI_API_KEY=... to .env (used only by live tests; the app reads from Keychain)
CUVANT_LIVE_TESTS=1 swift test
```

<div align="center">

<br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="brand/cuvant-mark-white.svg" />
  <source media="(prefers-color-scheme: light)" srcset="brand/cuvant-mark-black.svg" />
  <img src="brand/cuvant-mark-black.svg" alt="Cuvant mark" width="28" height="28" />
</picture>

</div>
