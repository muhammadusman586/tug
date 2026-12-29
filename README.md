<img src="./.github/logo.png" width="120" alt="" />

# Tug

[![Platform: macOS](https://img.shields.io/badge/platform-macOS-lightgrey)](#install)
[![Tests](https://github.com/muhammadusman586/tug/actions/workflows/test.yml/badge.svg)](https://github.com/muhammadusman586/tug/actions/workflows/test.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](./LICENSE)

A tiny stick figure who pulls on your cursor when Claude needs you.

<img src="./.github/demo.gif" alt="A stick figure runs in, throws a rope around the cursor and pulls, holding a sign that says: my-app: can I run npm test?" />

You give Claude Code a task, switch to something else, and forget about it. Ten minutes later it is still waiting for you to say yes.

Tug fixes that. While Claude works, your screen stays empty. When it needs you, he runs in, ropes your cursor and leans back. The rope is only drawn, so your mouse always works normally.

## Install

You need macOS 14 or later and [Claude Code](https://claude.com/claude-code).

1. Download [`Tug.zip`](https://github.com/muhammadusman586/tug/releases/latest/download/Tug.zip), unzip it and drag Tug to Applications.
2. Open Tug. macOS will say it can't verify it, because Tug isn't signed with a paid Apple account. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. You only do this once per version.
3. He runs in and introduces himself. Click him to connect to Claude Code.

Rather not trust a download? [Build it yourself](#development).

## What he does

| When | What happens |
|---|---|
| Claude needs permission | He ropes your cursor and holds up a sign: "my-app: can I run npm test?" |
| Claude has a question, a plan or an error | Same rope, different sign |
| Claude is done | He strolls in with a "done!" sign and leaves by himself |
| You click him | He takes you to the thread or tab Claude is waiting in |
| You go back there yourself | He waves and runs off |
| You never left | He stays away, unless a question waits longer than a minute |
| You ignore him for a minute | He sits down and waits |

Move your cursor far away and you drag him along. Move close and he stops pulling, so you can click him.

Missed him? The first item in his menu takes you to the last session he came about.

Busy? Choose **Quiet for an Hour** in his menu. With Reduce Motion on, he simply appears with his sign, with no running and no rope.

With several sessions waiting, he brings them one at a time, starting with the ones that are stuck.

## How it works

Connecting adds a few [hooks](https://code.claude.com/docs/en/hooks) to `~/.claude/settings.json`. It saves a backup next to it first and leaves your other hooks alone. The hooks pass events to Tug through a private folder on your Mac, and do nothing when he isn't running.

Your work never leaves your machine. Tug's only network request is a daily check on GitHub for a new version. Signs show only a short version of a command, because the full one can contain passwords.

## Good to know

- He finds the exact thread in T3 Code and the exact tab in Terminal and iTerm. macOS asks for permission the first time he looks for a tab. Anywhere else, he opens the app.
- He can't see tabs. If Claude's app is in front but you are in another tab, he waits a minute before he comes.
- To start him with your Mac, choose **Start at Login** in his menu.
- He tells you once when a new version is out, but you install it yourself.
- He only works with Claude Code.

## Remove

Untick **Connect to Claude Code** in his menu, quit, then delete the app and its leftovers:

```sh
rm -r ~/Library/Application\ Support/Tug
```

## Development

You need Xcode or its command line tools.

```sh
swift run -c release                        # build and run
scripts/build-app.sh 0.4.0                  # build dist/Tug.app
swift test                                  # run the tests
swift run Tug --preview .github/demo.gif    # redraw the GIF above
```

His poses are in [`Pose.swift`](Sources/Tug/Pose.swift), and his timing is in [`Tug.swift`](Sources/Tug/Tug.swift).

Found a bug or have an idea? [Open an issue](https://github.com/muhammadusman586/tug/issues/new).

## License

[MIT](./LICENSE) © [Muhammad Usman](https://github.com/muhammadusman586)
