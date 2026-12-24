# Tracker Per Hour

A lightweight World of Warcraft addon that shows how much gold, how many kills, how much experience, battleground reputation, PvP rank points and hunter pet experience you earn per hour. Start a session when you begin farming or questing, and stop or reset it whenever you like.

> **For WoW Forever only.** This addon is built for the WoW Forever client and is not supported on Retail, Classic Era or other versions of the game.

## Features

- **Per-hour rates** for gold, kills and experience over a session you start, stop and reset.
- **Rolling gold and XP rates** that cover the last hour, so they follow your current pace.
- **Battleground reputation**: a rolling per-hour rate and session total for each battleground faction, whichever side you are on, plus your progress through the current rank (such as 7,750/12,000), the reputation still needed for your next rank and how long it will take at your current pace. Each row is off by default; turn it on in settings:
  - Alterac Valley: Stormpike Guard or Frostwolf Clan
  - Warsong Gulch: Silverwing Sentinels or Warsong Outriders
  - Arathi Basin: League of Arathor or The Defilers
  - Darkspear Islands: Theramore Expeditionary Force or Darkspear Raiders
- **PvP rank points**: a rolling per-hour rate and session total, plus your progress through the current rank, the points still needed for your next rank and how long it will take at your current pace.
- **Hunter pet XP**: for hunters, a rolling per-hour rate and session total for your active pet's experience, plus its level, its progress through that level, the XP still needed for its next level and how long it will take at your current pace.
- **Session totals**: gross gold gained, net gold, kill count, and estimated time to your next level.
- **Pet kills** can count as your own (optional setting).
- **Two window styles**: minimalist and classic.
- **Minimap button**: left-click shows the tracker, right-click opens settings, and the tooltip shows your current rates.

## Slash commands

| Command       | Action                     |
| ------------- | -------------------------- |
| `/tph`        | Show or hide the tracker   |
| `/tph start`  | Start the session          |
| `/tph stop`   | Stop the session           |
| `/tph reset`  | Reset the session          |
| `/tph open`   | Open the tracker window    |
| `/tph config` | Show or hide settings      |

`/trackerperhour` works as an alias for `/tph`.
