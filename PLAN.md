# Plan

One container serves one website. Each game lives in its own repo with its own tools. The arcade only collects finished files; it never builds a game.

```
game repo  --publishes-->  its own image  --+
game repo  --publishes-->  its own image  --+-->  arcade image  -->  server
arcade repo (room, menu, compare page)  ----+
```

## Adding a game

1. The game has a small `arcade.json` (title, one line about it, cover picture, whether it works on phones).
2. The game's repo publishes an image holding its finished web files.
3. The arcade gets **one line** in `games.json`.

The menu card, the 3D cabinet and the settings all come from that. Nothing else is edited.

## "Sub-repos": prebuilt images, not git submodules

| | Prebuilt images (picked) | Git submodules |
|---|---|---|
| Different tools per game | Each game builds itself | The arcade must be able to build every kind of game |
| One game breaks | Its last good version stays up | The whole arcade build fails |
| Updating a game | Publish it; the arcade picks it up | A second commit in the arcade every time |
| Orrery | Already does this | Would need changes |

The build reads the images directly and remembers which version of each it used.

## Updates

- A push to a game publishes that game. The arcade rebuilds **once a day, or when someone presses "Run workflow"**, and only makes a new image if something changed.
- An instant rebuild after every game push is possible, but needs a personal access token in each game's repo. I left it out.
- The server then has to pull the new image. the notes say a server polls for new images; the owner is said to do it by hand. I couldn't tell which from outside.

## Comparing AI models

- `tools/import-metadata.mjs` reads the private `metadata.json` and copies **only** named facts: model, reasoning setting, dates, times, message counts, size. Messages, transcripts, file names and paths never get in.
- Every entry becomes a card and a cabinet by itself. A public note for it is one line in `compare/extra.json`.
- Any two can be opened side by side, playable next to each other.
- 14 of the 22 entries can be played in the browser, including 9 of the Python ones.

## Playing inside the cabinet

Yes, it works. The game loads in a frame lined up with the cabinet's screen, then grows to fill the window. F8 or the bar at the top puts you back in the room. Simple games can also run live on the cabinet in 3D while you walk past. Details: [docs/TECHNOLOGY.md](docs/TECHNOLOGY.md).

## The way out

The room's exit door and the plain menu lead to the mall (`site.json`). Set the address to `null` and the arcade stands alone again.

## In the mall

The arcade is a room of the mall: you walk through its door without a page load. The same room also works by itself. `arcade.thrasherop.dev` should lead to `mall.thrasherop.dev/?in=arcade`, so that saved games are the same whichever way someone comes in; browsers keep saves per address.

## For the owner to decide

1. **Go live?** Create the `arcade` repo and image, and point `arcade.thrasherop.dev` at it. Steps: [docs/DEPLOY.md](docs/DEPLOY.md).
2. **Publish the AI games?** They need a home. I suggest one repo, `ai-platformers`, for all of them. Python games are published as readable source.
3. **Show the full prompts** on the compare page? Only a one-line summary is there now.
4. **Show transcripts?** They aren't included. They hold local paths, error dumps and unrelated chat, so each would need checking first.
5. **Orrery's old address:** keep `orrery.thrasherop.dev` as well? I'd keep it. Saves made there don't follow to the arcade, because browsers keep saves per address.
6. **Daily rebuild, or instant** (needs the tokens)?
7. **Dear Odile on the web** lacks its ink outlines, because the effect needs a desktop-only renderer. Leave it with the note it has now, or have it adapted?
