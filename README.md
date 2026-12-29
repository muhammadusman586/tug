<img src="./.github/logo.png" width="120" alt="" />

# Tug

[![Platform: macOS](https://img.shields.io/badge/platform-macOS-lightgrey)](#install)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](./LICENSE)

A tiny stick figure who pulls on your cursor when Claude needs you.

<img src="./.github/demo.gif" alt="A stick figure runs in, throws a rope around the cursor and pulls, holding a sign that says: my-app: can I run npm test?" />

You give Claude Code a task, switch to something else, and forget about it. Ten minutes later it is still waiting for you to say yes.

Tug fixes that. While Claude works, your screen stays empty. When it needs you, he runs in, ropes your cursor and leans back. The rope is only drawn, so your mouse always works normally.

## Install

You need macOS 14 or later, [Claude Code](https://claude.com/claude-code) and Xcode or its command line tools.

```sh
git clone https://github.com/muhammadusman586/tug
cd tug
swift run -c release
```

Then click the walking figure in your menu bar and choose **Connect to Claude Code**.

## What he does

| When | What happens |
|---|---|
| Claude needs permission | He ropes your cursor and holds up a sign: "my-app: can I run npm test?" |
| Claude has a question, a plan or an error | Same rope, different sign |
| Claude is done | He strolls in with a "done!" sign and leaves by himself |
| You click him | He opens the app Claude is running in |
| You go back there yourself | He waves and runs off |
| You never left | He stays away |

Move your cursor far away and you drag him along. Move close and he stops pulling, so you can click him.

With several sessions waiting, he brings them one at a time, starting with the ones that are stuck.

## How it works

Connecting adds a few [hooks](https://code.claude.com/docs/en/hooks) to `~/.claude/settings.json`. It saves a backup next to it first and leaves your other hooks alone. The hooks pass events to Tug through a private folder on your Mac, and do nothing when he isn't running.

Nothing leaves your machine. Signs show only a short version of a command, because the full one can contain passwords.

## Good to know

- He opens the right app, not the exact tab or thread.
- He doesn't start at login yet.
- He only works with Claude Code.

## Remove

Untick **Connect to Claude Code** in his menu, quit, then delete the leftovers:

```sh
rm -r ~/Library/Application\ Support/Tug
```

## Development

```sh
swift test                                  # run the tests
swift run Tug --preview .github/demo.gif    # redraw the GIF above
```

His poses are in [`Pose.swift`](Sources/Tug/Pose.swift), and his timing is in [`Tug.swift`](Sources/Tug/Tug.swift).

Found a bug or have an idea? [Open an issue](https://github.com/muhammadusman586/tug/issues/new).

## License

[MIT](./LICENSE) © [Muhammad Usman](https://github.com/muhammadusman586)
