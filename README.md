<div align="center">

<br />

<img src="brand/cuvant-icon.png" alt="Cuvant app icon" width="124" height="124" />

<h1>Cuvant</h1>

<p>
  <strong>Say what you want done. Cuvant sees your Mac, uses its own cursor, and does it for you.</strong>
</p>

<p>
  <img src="https://img.shields.io/badge/macOS-15%2B-0B0D12?style=flat&logo=apple&logoColor=white" alt="macOS 15+" />
  <img src="https://img.shields.io/badge/Swift-6-F05138?style=flat&logo=swift&logoColor=white" alt="Swift 6" />
</p>

<p>
  <a href="#features">Features</a> •
  <a href="#how-it-works">How it works</a> •
  <a href="#safety">Safety</a> •
  <a href="#quick-start">Quick start</a> •
  <a href="#shortcuts">Shortcuts</a> •
  <a href="#testing">Testing</a>
</p>

<br />

</div>

Cuvant is a native macOS menu bar app for controlling your Mac by voice or text. Press `Ctrl + Space`, say what you need, and Cuvant clicks, types, opens apps, or draws on your screen while you keep working.

## Features

- **Voice or text.** Speak out loud or type in a floating bar without leaving your current app.
- **Keeps your mouse free.** Uses its own on-screen cursor and clicks buttons behind the scenes first, borrowing your pointer only when you stop moving it.
- **Steer mid-task.** Keep using your Mac while it runs, and speak or type anytime to change direction.
- **Draw over any app.** Circles buttons, points with arrows, and sketches ideas on a transparent click-through layer.
- **Hold `Tab` for risky steps.** Pauses before sending, deleting, buying, or typing passwords.
- **Fast and Slow modes.** Pick **Fast** for quick tasks or **Slow** for careful checks and detailed sketches.
- **No extra subscription.** Runs on your existing ChatGPT plan and a free Google Gemini API key.
- **Lightweight and native.** Written in Swift with zero third-party packages.



## How it works

```mermaid
flowchart LR
    You["You (voice or Ctrl + Space)"] --> Voice["Gemini listens"]
    Voice --> Brain["ChatGPT sees screen and plans"]
    Brain --> Safety["Safety check"]
    Safety -->|"Safe"| Mac["Acts or draws on Mac"]
    Safety -->|"Risky"| Hold["Hold Tab to allow"] --> Mac
    Mac -->|"New screenshot"| Brain
```

| Part | Model | Role |
| :--- | :--- | :--- |
| **Voice** | Gemini Live (`gemini-4-live`) | Listens to your mic, answers small talk, and passes tasks to the brain |
| **Brain** | ChatGPT via local Codex (`gpt-6.1-terra`) | Sees your screen, decides what to click or type, and draws on screen |
| **Safety** | Gemini (`gemini-3.1-flash-lite`) | Rates sensitive steps before they run |

Codex runs in a locked-down folder with its built-in tools turned off, so every action passes through Cuvant's safety check.

## Safety

- **Cannot approve itself.** Blocked from clicking its own windows.
- **Passwords always ask.** Password fields always pause for approval and are never saved.
- **Risky actions get checked.** Buttons like Send, Delete, Pay, or Allow, shortcuts like `Cmd + Q` or `Cmd + Delete`, and pressing `Return` in chats or terminals get checked before running.
- **Hold `Tab` to allow.** Longer holds for higher risk prevent accidental taps, and `Esc` twice stops Cuvant from anywhere. If the safety check times out (4s), Cuvant asks you instead of guessing.

| Risk | Hold `Tab` | Examples |
| :--- | :---: | :--- |
| **None** | Auto | Opening apps, reading, searching, scrolling, drafting |
| **Low** | `0.5s` | Liking, archiving, moving to Trash, quitting an app |
| **Medium** | `1.2s` | Sending messages or emails, posting, clicking Allow, installing |
| **High** | `3.0s` | Buying, permanent delete, password or security changes, deploying |

## Quick start

**You need:** macOS 15+, a ChatGPT account (with the [ChatGPT Mac app](https://chatgpt.com/download) or `codex` CLI), and a free [Gemini API key](https://aistudio.google.com/apikey).

### Install with Homebrew

```bash
brew install --cask aaravmaloo/tap/cuvant
```

Since Cuvant is not notarized yet, open **System Settings > Privacy & Security** and click **Open Anyway** on first launch.

### Or build from source

Requires Xcode Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/aaravmaloo/cuvant.git
cd cuvant
./scripts/bundle.sh
open build/Cuvant.app
```

On first launch, a 2-minute setup window connects ChatGPT, saves your Gemini key to Keychain, walks you through Microphone, Accessibility, and Screen Recording permissions, and lets you practice `Ctrl + Space` and `Hold Tab`.

## Shortcuts

| Shortcut | Action |
| :--- | :--- |
| **`Ctrl + Space`** | Start Cuvant, or open and close the typing bar |
| **`Hold Tab`** | Allow a paused step (or click and hold **Allow**) |
| **`Esc`** | Cancel an approval or close the typing bar |
| **`Esc` `Esc`** | Emergency stop from anywhere |


## Testing

```bash
# Offline tests (no API keys needed)
swift test

# Live tests against Gemini and ChatGPT (uses mock screens, needs GEMINI_API_KEY in .env)
cp .env.example .env
CUVANT_LIVE_TESTS=1 swift test
```
