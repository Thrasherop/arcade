# Plan

One container serves one website. Each game lives in its own repo with its own tools. The arcade only collects finished files; it never builds a game.

```
game repo  --publishes-->  its own image  --+
game repo  --publishes-->  its own image  --+-->  arcade image  -->  server
arcade repo (room, menu, compare page)  ----+
```

## Adding a game

1. Each game has its own repo, made from a template. Similar games by different AI models share one.
2. The repo publishes numbered releases holding the finished files.
3. The arcade gets **one line** in `games.json`, naming the exact version.

The menu card, the 3D cabinet and the settings all come from that. Nothing else is edited.

## "Sub-repos": prebuilt images, not git submodules

| | Prebuilt images (picked) | Git submodules |
|---|---|---|
| Different tools per game | Each game builds itself | The arcade must be able to build every kind of game |
| One game breaks | Its last good version stays up | The whole arcade build fails |
| Updating a game | A pull request that changes one version number | The same, and a full rebuild of the game |
| Orrery | Already does this | Would need changes |

The build reads the images directly and remembers which version of each it used.

## Updates

- A new release changes nothing by itself. A daily check opens **a small pull request** here, and merging it builds the new arcade. Going back means listing the older version.
- The server then has to pull the new image. the notes say a server polls for new images; the owner is said to do it by hand. I couldn't tell which from outside.

## Comparing AI models

- Each implementation carries its own facts in `arcade.json`. The group's repo can fill them in from the private `metadata.json`, copying **only** named facts. Messages, transcripts, file names and paths never get in.
- Every implementation becomes a card and a cabinet by itself.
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
