# TurnScope Demo

**Tap Stop while an AI agent is sending your invite. Did it go out?** This iPhone app answers that question honestly in every case. It is the runnable companion to [TurnScope](https://github.com/rajatslakhina/agent-turn-cancellation-kit), a Swift package that makes "Stop" end one agent turn, without killing the session, cancelling an irreversible tool at the wrong moment, or corrupting the next request.

[![CI](https://github.com/rajatslakhina/agent-turn-cancellation-demo-app/actions/workflows/ci.yml/badge.svg)](https://github.com/rajatslakhina/agent-turn-cancellation-demo-app/actions/workflows/ci.yml)

<p align="center">
  <img src="Demo/Screenshots/stop-after-commit.png" width="260" alt="Stop tapped right after send_invites committed: the invite completes, the ledger shows 1 invite actually sent, and the follow-up turn quotes the tool result">
  <img src="Demo/Screenshots/stop-before-commit.png" width="260" alt="Stop tapped before send_invites committed: the invite is not performed and the ledger shows 0 invites sent">
  <img src="Demo/Screenshots/next-request.png" width="260" alt="The Next request pane: the exact history the next request carries, with a check that every tool_use has a tool_result">
</p>

## Why this matters

In-app agents now call tools that act on the user's behalf, and the Stop button is where that gets dangerous. An agent halfway through "hold a table and invite the team" is running three kinds of action: some can be cancelled safely, some can be retried, and one cannot be undone once it starts. A Stop that treats them all the same causes one of two failures. Either the user can't tell whether the invite went out, or the conversation breaks and the next prompt fails.

The app runs each case, one per launch. The screen shows two things: a session-wide ledger of what *really* happened (counted inside the tools themselves), and for each tool call, the `tool_result` the model will be told. You can check that they agree.

## What you're looking at

The scripted agent plans a dinner with three tools, one of each class:

| Tool | Class | What Stop does to it |
|---|---|---|
| `search_restaurants` | pure | Discarded. There is no effect to clean up. |
| `hold_table` | idempotent | Cancelled. The model is told how to retry with the same idempotency key, so a backend that deduplicates by key won't apply it twice. (The demo's tool has no backend.) |
| `send_invites` | side-effecting | Before its point of no return, it is not performed, provably. After it, the call is allowed to finish and is reported as already sent. |

- **Stop after commit** (first screenshot). Stop arrives right after `send_invites` passes its point of no return. The invite still completes: the ledger reads *Invites actually sent: 1*, and the tool result says *"Completed before the stop took effect"*. The session keeps working. The follow-up turn ("Did the invite go out?") runs normally, and the scripted model answers by quoting that `tool_result` from the request history.
- **Stop before commit** (second). Stop arrives while `send_invites` is still preparing. The stop closes the tool's commit gate and cancels it, so the tool never reaches its point of no return (`commit()` would throw if it did). The ledger reads *0*, and the model is told *"Not performed … It had no effect."* The table hold had already finished, so it is kept.
- **Next request** (third). This pane shows every message and block the next request will carry, tool inputs included, built by the library from the recorded turns, with a check that every `tool_use` has its `tool_result`.

<p align="center">
  <img src="Demo/Screenshots/outcome-unknown.png" width="160" alt="A 1 second grace period is shorter than the 1.5 second send: the outcome is reported as unknown with the idempotency key, and the ledger later shows the invite really went out">
  <img src="Demo/Screenshots/stop-during-hold.png" width="160" alt="Stop during the idempotent hold_table: the model is told the request may have reached the server and how to retry with the same idempotency key">
  <img src="Demo/Screenshots/search-timed-out.png" width="160" alt="search_restaurants overruns its deadline: it is cancelled with no effect, and the scripted model adapts and carries on">
  <img src="Demo/Screenshots/stop-during-stream.png" width="160" alt="Stop mid-sentence: the partial answer is kept and marked as cut off by Stop">
  <img src="Demo/Screenshots/stop-during-search.png" width="160" alt="Stop during the pure search: it is discarded with no effect">
</p>

The second row of screenshots covers the other outcomes:

- **Outcome unknown.** The grace period (1 s) is shorter than the send (1.5 s), so the Stop stops waiting. The model is told the outcome is *unknown* and is given the idempotency key to check with. The ledger, which re-reads the tools' counters every half second, later shows that the invite really went out.
- **Stop during the hold.** The model is told the hold *may* have reached the server, and how to retry with the same key. `send_invites` never ran. It appears as a **NOT RUN** row, showing the `tool_result` the model still receives for it.
- **Search timed out.** The pure search overran its deadline and was cancelled with no effect. The scripted model reads that result and carries on.
- **Stop mid-sentence.** The partial answer is kept and saved to the transcript, marked as interrupted.
- **Stop during the search.** The pure search is discarded. There was nothing to undo.

## How to run it

1. `git clone https://github.com/rajatslakhina/agent-turn-cancellation-demo-app.git`
2. Open `Demo.xcodeproj` in Xcode. It was tested locally with Xcode 27.2, and CI builds it with the default Xcode of GitHub's `macos-26` runner. Xcode resolves the TurnScope package from GitHub.
3. Select the `Demo` scheme and an iOS 18+ Simulator, then Build & Run.
4. Tap **Send**, then tap **Stop** at any moment and watch each tool react.

To reproduce a screenshot without tapping, add launch arguments in *Edit Scheme → Run → Arguments*:

| Scenario | Arguments |
|---|---|
| Stop after commit, then ask a follow-up | `-autoStart YES -autoStop afterCommit -followUp YES` |
| Stop before commit, then ask a follow-up | `-autoStart YES -autoStop beforeCommit -followUp YES` |
| The next request's history | add `-pane nextRequest` to either of the above |
| Outcome unknown | `-autoStart YES -autoStop afterCommit -postCommitGrace 1` |
| Stop during the hold / during the search | `-autoStart YES -autoStop duringHold` (or `duringSearch`) |
| Search times out | `-autoStart YES -slowSearch YES` |
| Stop mid-sentence | `-autoStart YES -autoStop duringStream` |

## How it's built, and the trade-offs

- **Two repos, on purpose.** This repo holds only the app: `Demo.xcodeproj`, `Demo/DemoApp.swift` and its icon. The library lives in [agent-turn-cancellation-kit](https://github.com/rajatslakhina/agent-turn-cancellation-kit) and is consumed as a remote Swift package that requires 2.x from `2.1.9` (`upToNextMajorVersion`). The committed `Package.resolved` pins exactly 2.1.9. This is the way a product team depends on a platform team's SDK. The rejected alternative was a single repo with an example app inside the package. That is simpler to change, but it can't show the release-pinned remote dependency, and SwiftPM executable targets don't produce real `.app` bundles.
- **The console lives in the library, not here, for convenience.** `AgentConsoleView`, its view model and the scripted scenario ship in the library's `TurnScopeUI` product, so one `swift test` run in the library's CI drives every scenario above. The rejected alternative was a cleaner boundary: a local Swift package in this repo, tested here. The cost of this choice is real. Changing the demo's behaviour needs a library release, and demo-only types are public API of the library.
- **The app owns its policy and its session.** `DemoApp.swift` sets the session's `postCommitGrace` (3 s by default, enough for `send_invites` to report back after it commits) and `turnDeadline`. It creates the console's model once per launch and passes it to the view.

## Honest limits

- **The model is scripted.** `ScriptedModel` makes no network calls, and its replies are fixed, apart from reading `tool_result` text from the history. The cancellation, deadline, checkpoint and transcript machinery is the real library code.
- **Scenarios are timing-based.** The auto-stops fire on the library's events (a tool started, a tool committed, the third text chunk), inside windows of 0.35–1.5 s. A heavily loaded machine could shift where a manual Stop lands, but not what each outcome reports.
- **Transcripts are not saved.** The app doesn't persist anything, so relaunching starts a fresh session. The library's checkpoint and restore path is covered by its tests, not shown here.
- **Verified on one configuration:** an iPhone 17 Simulator on iOS 27.2, with Xcode 27.2. It has not been run on a device.

## Verification

What was verified, and how:

- **Built locally** with Xcode 27.2 against TurnScope 2.1.9, resolved from GitHub (`Checking out 2.1.9 of package 'agent-turn-cancellation-kit'`).
- **Run on a Simulator.** That exact build was installed on a dedicated iPhone 17 / iOS 27.2 Simulator and launched once per scenario in the table above (8 launches), plus one uninterrupted run. Each launch was still running when it was screenshotted, and every image in `Demo/Screenshots` comes from those launches.
- **The scenarios are also tested.** The library's `ConsoleScenarioTests` drive this console's view model through each scenario.
- **CI** (the badge above; history on the Actions tab). On every push to `main`, the `macos-26` runner resolves the package from GitHub and builds the app for the generic iOS Simulator destination. CI builds the app but doesn't launch it. The first run, on the commit that added this app, passed (resolve and build both succeeded).

## License

MIT. See [LICENSE](LICENSE).
