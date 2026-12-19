# Zorg Remote

Zorg Remote is the Android companion of [Zorg](https://github.com/pyrsmk/Zorg): it follows and drives the Claude Code
agents of your Zorg workspaces from your phone, while Zorg keeps running on your Mac. It talks to Zorg directly over
your private [Tailscale](https://tailscale.com) network.

## Features

- Every agent of your open workspaces at a glance, in the alphabetical order of their workspace, each named after it
  and told apart by what it last said. An asleep workspace wakes when you act on it.
- Start an agent in any workspace of Zorg, whether it is shown on the Mac or not: the workspace opens on the phone
  with it. Close agents, and close workspaces from the phone without touching Zorg.
- The task lists of each open workspace: add, edit, check and delete tasks; create, rename and delete lists.
- The conversation of each agent, as Claude Code writes it: your messages, its answers in Markdown and the tools it
  runs, its commands in a row gathered on one line that counts them as they run, and a loader while it works. Its
  model and effort show under its name, once its status line gave them to Zorg.
- Answer an agent from the phone: allow or deny a permission, pick the answers to its questions, one page each, or
  reply in your own words. Write to it, even while it works, stop, compact or clear it, set its effort or turn its
  ultracode on and off. What you send shows at once, greyed until the agent takes it.
- Nothing waits for Zorg: every action shows at once and waits in a queue kept on the phone until Zorg takes it, even
  through a lost connection or the app being closed. The top right corner of every screen shows the connection to
  Zorg and how many actions wait, which it lists when tapped; an agent with actions waiting shows a loader.
- Files the agent names in its answers or sends you open on the phone, never those it only reads or edits: images in
  a zoomable viewer, APKs straight into Android's installer (Android asks once to allow installs from Zorg Remote),
  other files saved to Downloads and opened in a matching app.
- Send files to an agent: attach photos or any file to a message, or share them to Zorg Remote from another app and
  pick the agent. They land on the Mac and the message gives the agent their paths.
- The usage of your Claude plan, over the current five hours and the current week, with when each resets. Zorg
  learns it from the status line of its agents (see Zorg's README to set it up), so it is the last one an agent at
  work gave.
- The command that starts an agent is yours to set in the settings (`claude` by default), to use your own profile.
- Notifications when an agent of your open workspaces needs you, finishes or stops on an error (shown in red with
  its message until you read it), cleared once you have seen it on the phone or on the Mac. They also come while the
  app is closed or the phone is away from the Mac's network, through Firebase, and tapping one opens the agent.
- Pairing with Zorg by a QR code; the connection comes back on its own after a network loss.

## Installation and use

Zorg Remote is not released yet: see [DEVELOPMENT.md](DEVELOPMENT.md) to build it.

1. Run Tailscale on your Mac and on your phone, on the same network.
2. In Zorg, run the command "Pair Phone": it shows a QR code.
3. In Zorg Remote, tap "Scan the QR code" and scan it. The phone connects to Zorg.
4. In Agents, tap + to start an agent in one of Zorg's workspaces: the workspace opens on the phone.

Once paired, the app opens straight on the agents and stays in sync with Zorg. In Settings, "Unpair" makes the phone
forget Zorg and its notifications stop; it then offers to scan a QR code again, as after "Unpair Phone" in Zorg.
