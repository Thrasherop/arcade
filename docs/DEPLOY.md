# Putting it on the server

Nothing here has been done yet. **Who** matters: a token can't change workflow files or package settings.

1. create the GitHub repo `arcade` (default branch `main`).
2. push this repo, including `.github/workflows/build-and-push.yml`, from an account that may change workflows. If a tool pushes the rest, the owner adds that one file on github.com.
3. **GitHub:** the workflow builds and pushes `ghcr.io/thrasherop/arcade`. The first run is the slow one.
4. in the package's settings, make `arcade` public, or the server can't pull it.
5. **Server:** add `deploy/compose.yaml`. Check that port 8085 is free first (`ss -ltn`), and use the same port in the nginx file. Start it, then `curl http://127.0.0.1:8085/healthz` should say `ok`.
6. **Server:** add `deploy/nginx-arcade.conf` next to the existing block. DNS already works.
7. **Server:** extend the certificate. List **every** name it covers today (`sudo certbot certificates`) plus the new one: `sudo certbot --nginx --cert-name <name> --expand -d <each existing name> -d arcade.thrasherop.dev`
8. `sudo nginx -t`, then `sudo systemctl reload nginx`.
9. Check from a computer: `node tests/check.mjs https://arcade.thrasherop.dev`

**Undo:** remove the nginx block and stop the stack. To go back one version, set the image tag to an earlier `build-<number>`.

## With the mall

The mall's image carries this whole site under `/arcade/`. So with the mall online, the arcade needs no container of its own: only steps 1 to 4 above, and then `arcade.thrasherop.dev` redirects into the mall (see the mall's docs/DEPLOY.md). One address means one set of saved games.

To run the arcade by itself instead, follow all the steps, and set `"url": null` in `site.json` if there is no mall.

## The games

Each comes from its own repo's published release. Comet Catch and the AI-built platformers aren't published yet, so the first image would have only Orrery. For each of them:

1. make sure the repo is on GitHub with its workflow at `.github/workflows/release.yml`. In the platformers' repo it waits in `docs/release-workflow.yml`.
2. Push the tag `v1.0.0`. The workflow builds it and publishes the package.
3. Make the package public, then remove `"optional": true` from its line in `games.json`.

For the daily update check: repo Settings, Actions, General, "Allow GitHub Actions to create and approve pull requests".
