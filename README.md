<div align="center">

# NotchDeck

**Your MacBook notch, reimagined as an AI agent command deck.**

Monitor multiple AI coding agents at a glance — click to jump to any session instantly.

[![macOS](https://img.shields.io/badge/macOS-14%2B-black?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6-orange?logo=swift&logoColor=white)](https://swift.org)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![Stars](https://img.shields.io/badge/stars-star%20on%20github-yellow?logo=github)](https://github.com/navjotdhanawat/notchdeck/stargazers)
[![Buy Me A Coffee](https://img.shields.io/badge/buy%20me%20a%20coffee-donate-FFDD00?logo=buy-me-a-coffee&logoColor=black)](https://buymeacoffee.com/navjotdhanawat)

<br /><br />
<img src="docs/screenshots/banner.png" alt="NotchDeck live demo" width="750" />

</div>

---

## ✨ What is NotchDeck?

NotchDeck is a native macOS app that turns the MacBook Pro notch into a **live status dashboard** for your AI coding agent sessions.

Running 4 parallel Claude Code sessions? Spinning up a Codex CLI job while Claude edits tests? NotchDeck shows every session's state — **working, needs input, needs permission, done, failed** — right in the notch. One click jumps you to the exact terminal pane. No yabai, no cloud, no telemetry.

---

## 🚀 Features

- 🎯 **Glanceable status** — color-coded dots for every live agent session, always visible in the notch
- ⚡ **Click-to-jump** — focus the exact iTerm2 / WezTerm / Kitty pane in one click
- 🤖 **Multi-agent** — supports Claude Code, Codex CLI, and opencode today; more agents coming
- 💻 **Multi-terminal** — iTerm2, WezTerm, Kitty, and any terminal as fallback
- 💰 **Cost tracking** — live token usage and estimated spend per session
- ⌨️ **Act in place** — approve permissions, approve plans, and answer questions right from the notch (keys `1`/`2`/`3`/`4` + `Esc`)
- 🔔 **Completion sound** — subtle chime when a session finishes
- 🎨 **Themes** — dark, light, minimal, vibrant glassmorphism
- 🔒 **100% local** — no accounts, no cloud, no telemetry; HTTP server binds to `127.0.0.1` only
- 🪵 **Local crash logs** — diagnostics written to `~/Library/Logs/NotchDeck/` on crash; nothing is uploaded
- ⚙️ **Self-configuring** — auto-installs agent hooks on first launch

---

## 📸 Screenshots

### Multi-Session Command Deck (Expanded notch view)
<img src="docs/screenshots/banner.png" alt="NotchDeck multi-session monitoring" width="800" />

### In-Notch Decision Workflows

#### 📋 Action/Task Plans Gate
Inspect progress and approve execution plans directly from your MacBook notch.
<img src="docs/screenshots/plan-gate.png" alt="Task plans gate" width="800" />

#### ❓ Prompt Questions & Clarifications Gate
Clarify details or select configuration details from options with single/multi-choice selects.
<img src="docs/screenshots/ask-gate.png" alt="Prompt questions gate" width="800" />

#### 🔒 Permission Gate
Approve, deny, or grant temporary access for file changes and tool usage with interactive color-coded diff overlays.
<img src="docs/screenshots/permission-gate.png" alt="Permission Gate" width="800" />

---

## 🤖 Supported Agents

| Agent | Status | Cost Tracking |
|-------|--------|--------------|
| [Claude Code](https://claude.ai/code) (Anthropic) | ✅ Supported | ✅ |
| [Codex CLI](https://github.com/openai/codex) (OpenAI) | ✅ Supported | ✅ |
| [opencode](https://opencode.ai) | ✅ Supported | ✅ |
| Gemini CLI (Google) | 🔜 Planned | — |
| Aider | 🔜 Planned | — |
| Custom agents | Via HTTP API | — |

---

## 💻 Supported Terminals

| Terminal | Jump Precision | Status |
|----------|---------------|--------|
| iTerm2 | Exact window → tab → pane | ✅ |
| WezTerm | Exact pane | ✅ |
| Kitty | Exact window | ✅ |
| Terminal.app / Ghostty / others | App raise | ✅ (fallback) |

---

## 📦 Getting Started

### Requirements

- Apple Silicon Mac (M1 or later)
- macOS 14 Sonoma or later
- At least one supported AI agent installed

### Install

**Option A — Homebrew Cask (Recommended)**

```bash
brew install navjotdhanawat/notchdeck/notchdeck
```
*(Or tap first: `brew tap navjotdhanawat/notchdeck && brew install notchdeck`)*

**Option B — Terminal One-Liner (curl)**

```bash
curl -fsSL https://notchdeck.app/api/install | bash
```
*Or via GitHub raw:*
```bash
curl -fsSL https://raw.githubusercontent.com/navjotdhanawat/notchdeck/main/install.sh | bash
```

**Option C — Download DMG**

1. Download `NotchDeck.dmg` from the [Releases page](https://github.com/navjotdhanawat/notchdeck/releases) or [notchdeck.app](https://notchdeck.app)
2. Open the `.dmg` and drag **NotchDeck.app** to `/Applications`
3. Launch NotchDeck

> **macOS Gatekeeper note:** NotchDeck is not yet signed with an Apple Developer certificate, so macOS will block DMG/ad-hoc installations on first launch with *"NotchDeck can't be opened because it is from an unidentified developer."*
>
> To open it anyway:
> 1. In **Finder**, right-click (or Control-click) **NotchDeck.app** → **Open**
> 2. Click **Open** in the dialog that appears
>
> You only need to do this once. After that, it launches normally.
> Alternatively: **System Settings → Privacy & Security → scroll down → click "Open Anyway"**

**Option D — Build from source**

```bash
git clone https://github.com/navjotdhanawat/notchdeck.git
cd notchdeck
swift build -c release
```

### First Run

1. Launch **NotchDeck** — it appears in your MacBook notch
2. NotchDeck auto-detects installed agents and configures hooks
3. Start a new AI agent session in your terminal
4. Watch it appear in the notch instantly 🎉

See [docs/getting-started.md](docs/getting-started.md) for the full setup guide.

---

## ⚙️ How It Works

```
AI Agent Hook  →  notch-bridge  →  localhost HTTP  →  NotchDeck  →  Notch UI
   (fires)         (tiny CLI)        (:7779)          (Swift app)   (DynamicNotchKit)
```

- Agent hooks fire `notch-bridge` on every session event
- `notch-bridge` enriches the event with terminal env vars and POSTs to the app
- NotchDeck updates the notch in real time — no polling, pure event-driven

See [docs/architecture.md](docs/architecture.md) for the full technical breakdown.

---

## 🗺️ Roadmap

**v1 — Core & Act in Place (Shipped · Open Source, Free)**
- [x] Claude Code hook integration
- [x] Codex CLI & opencode adapter support
- [x] iTerm2, WezTerm, Kitty pane-level jumping
- [x] Live cost & token tracking
- [x] Act-in-place decisions (permissions, plan approvals, prompt questions)
- [x] Fast keyboard decision shortcuts (`1`/`2`/`3`/`4` + `Esc`)
- [x] Local crash diagnostics & zero-telemetry privacy
- [x] 10 customizable themes & completion audio chimes

**v2 — Autonomous Agent Orchestration & Intelligence (In Progress)**
- [ ] **Autonomous Claude Agent Steering** — spawn, pause, and steer background Claude Code sessions directly from the notch
- [ ] **Smart Plan Diffs & Summaries** — Claude-powered telemetry parsing and smart context reduction for rapid review
- [ ] **Model Context Protocol (MCP) Inspector** — visualize active MCP tools, resources, and permission policies in place
- [ ] **Session History & Analytics** — searchable transcripts, token burn trends, and exportable audit logs
- [ ] **Global Hotkey & Menu Bar Fallback** — instant toggle (⌘⇧N) and external monitor / menu bar support

**v3 — Multi-Agent Coordination & Remote (Planned)**
- [ ] **Multi-Agent Orchestration** — delegate tasks and route context between parallel Claude Code and coding agents
- [ ] **SSH & Remote Dev Relay** — monitor remote dev containers, VMs, and cloud agent sessions
- [ ] **New Agent Adapters** — Gemini CLI, Aider, Cursor background agents
- [ ] **Ghostty & Warp Native Jumping** — precise pane focus for next-gen terminals
- [ ] **Mobile Companion (iOS)** — push notifications and remote permission sign-off on the go

---

## 💎 Free vs Pro

NotchDeck's core is **open source and free forever** (MIT). Pro unlocks power-user features once they ship.

| Feature | Free | Pro |
|---------|------|-----|
| Agent sessions | Up to 3 | Unlimited |
| Claude Code, Codex CLI & opencode | ✅ | ✅ |
| Click-to-jump terminal focus | ✅ | ✅ |
| Cost & token tracking | ✅ | ✅ |
| Themes | 3 | All (+ custom) |
| Act-in-place decisions | — | ✅ *(v2)* |
| Session history | — | ✅ *(v3)* |
| Priority support | — | ✅ |

**Pro pricing:** $9/month · $79/year — [join the waitlist](https://notchdeck.app) to get notified at launch.

---

## 🤝 Contributing

Contributions are very welcome! The most impactful areas:

- 🤖 **New agent adapters** — implement `AgentProvider` for your favorite agent
- 💻 **New terminal adapters** — implement `TerminalIdentifying` + `TerminalJumping`
- 🐛 **Bug reports** — open an issue with reproduction steps

See [docs/contributing.md](docs/contributing.md) for the full guide.

---

## 📄 License

MIT © [Navjot Dhanawat](https://github.com/navjotdhanawat)

---

<div align="center">
  <sub>Built with ❤️ for developers who run too many agents at once.</sub>
</div>
