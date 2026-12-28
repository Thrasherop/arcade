# Putting it on the server

1. **GitHub:** create the repo `arcade` (default branch `main`). Publish the games first: see "The order" below.
2. Push this repo, including `.github/workflows/build-and-push.yml`. A token needs the `workflow` right for that file.
3. **GitHub:** the workflow builds and pushes `ghcr.io/thrasherop/arcade`. The first run is the slow one.
4. In the package's settings, make `arcade` public, or the server can't pull it.
5. **Server:** put `deploy/compose.yaml` in a folder of its own. Check that port 8085 is free first (`ss -ltn`), and use the same port in the nginx file. Start it, then `curl http://127.0.0.1:8085/healthz` should say `ok`.
6. **Server:** add `deploy/nginx-arcade.conf` beside your other sites.
7. **Server:** extend the certificate. List **every** name it covers today (`sudo certbot certificates`) plus the new one: `sudo certbot --nginx --cert-name <name> --expand -d <each existing name> -d arcade.thrasherop.dev`
8. `sudo nginx -t`, then `sudo systemctl reload nginx`.
9. Check from a computer: `node tests/check.mjs https://arcade.thrasherop.dev`

**Undo:** remove the nginx block and stop the stack. To go back one version, set the image tag to an earlier `build-<number>`.

## With the mall

The mall's image carries this whole site under `/arcade/`. So with the mall online, the arcade needs no container of its own: only steps 1 to 4 above, and then `arcade.thrasherop.dev` redirects into the mall (see the mall's docs/DEPLOY.md). One address means one set of saved games.

To run the arcade by itself instead, follow all the steps, and set `"url": null` in `site.json` if there is no mall.

## The order

Each repo takes the finished work of the ones before it, so publish them in this order and wait for each workflow to finish:

1. **The AI-built platformers, 1.1.0** (`ai_platformers_comparison--arcade`): merge, then push the tag `v1.1.0`. The arcade needs exactly this release: 1.0.0 has no transcripts and only the short list of facts.
2. **Comet Catch, 1.0.0** (`comet-catch`): push the repo with `.github/workflows/release.yml`, then the tag `v1.0.0`.
3. **The arcade** (this repo): its image takes in the games above.
4. **The mall:** its image takes in the arcade's.

After each step, set the new package to public in its settings; the next step can't read it otherwise. A game that can't be read is skipped with a note, because `games.json` marks it `"optional": true`. Once both are public, remove that, so that a registry problem can't quietly drop a game. Something changed later? Run the steps after it again.

`roomkit`, `worlds` and `game-templates` are needed by none of these builds: the room kit is copied into each repo that uses it. `worlds` has an image of its own (see its docs/DEPLOY.md).

For the daily update check: repo Settings, Actions, General, "Allow GitHub Actions to create and approve pull requests".
