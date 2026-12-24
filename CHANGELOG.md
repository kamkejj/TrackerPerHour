# Changelog

## Unreleased

- Tracks Alterac Valley reputation: a rolling per-hour rate and a session total for Stormpike Guard (Alliance) or Frostwolf Clan (Horde). The row is off by default; turn it on under Battleground reputation in settings.
- Tracks Warsong Gulch reputation (Silverwing Sentinels or Warsong Outriders) and Arathi Basin reputation (League of Arathor or The Defilers) and Darkspear Islands reputation (Theramore Expeditionary Force or Darkspear Raiders) the same way, each with its own row and setting, all off by default.
- Each battleground also shows progress through the current rank (such as "AV to Revered: 7,750/12,000"), the reputation still needed for the next rank and the time to reach it at the rolling rate. At Exalted it shows the rank instead.
- Tracks PvP rank points: a rolling per-hour rate and session total, plus progress through the current rank, the points still needed for the next one and the time to reach it at your current pace. Turn the rows off under PvP rank in settings.
- Hunters: tracks your active pet's XP, with a rolling per-hour rate and session total, plus the pet's level, its progress through that level (such as "Pet level 23: 1,200/5,600"), the XP still needed for its next level and the time to reach it at your current pace. Swapping pets starts counting from the new pet. Turn the rows off under Hunter pet in settings.

## 1.0-beta

- The tracker window is resizable: drag the grip in its bottom-right corner to make it larger. The size is saved per character.
- Locking the tracker window now locks its size as well as its position.
- Added a README.

## 0.5.0

First public release.

- Tracks gold, kills and experience per hour for a session you start, stop and reset.
- Gold and XP rates are rolling: they cover the last hour, so they follow your current pace.
- Shows gross gold gained, net gold, a kill count, and the time left to your next level.
- Pet kills can count as yours (setting).
- Two window styles: minimalist and classic.
- Minimap button: left-click shows the tracker, right-click opens settings. The tooltip shows the current rates.
- Slash commands: `/tph`, `/tph start`, `/tph stop`, `/tph reset`, `/tph open`, `/tph config`.
