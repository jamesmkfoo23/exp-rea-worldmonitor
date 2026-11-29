# REA: worldmonitor.app

Reverse engineering the public front end of <https://www.worldmonitor.app/> with
[REA](https://github.com/morluto/rea), using the same loop as
[`docs/rea-walkthrough`](https://github.com/jamesmkfoo23/claude-agentos/blob/ccr-cfb4ab51-n5ea3j/docs/rea-walkthrough/README.md) in claude-agentos.

## Status: blocked on network access

The cloud environment's network policy refuses `www.worldmonitor.app`
(the proxy returns HTTP 403 on CONNECT). **No analysis has been run and no results
are included.** The folder holds a ready-to-run plan.

To unblock, either:

- add `www.worldmonitor.app` and `worldmonitor.app` under **Allowed domains** in the
  environment's network settings (cloud environment menu → Edit, keep *Allow package
  managers* ticked); see <https://code.claude.com/docs/en/cloud-environments#network-access>; or
- run `run.sh` on a machine that can reach the site.

After phase 3, the site's API hosts will show up in `03-bundle.json` and
`02-inspect.json`. They need to be allowed too, then passed in `ORIGINS`.

## Scope and ground rules

worldmonitor.app is a third-party site. This analysis stays **passive and
normal-use**:

- It loads the public page and reads the JavaScript, network metadata and storage
  key names that any visitor's browser receives.
- It does not log in, bypass access controls, replay or bulk-call APIs, or keep
  storage values (REA redacts them).
- Findings describe *how features work*. The goal is understanding, not cloning the product.
- Check the site's terms of service before going further than this.

## Plan

| # | Phase | Command (in `run.sh`) | Questions |
|---|---|---|---|
| 1 | Discover | `list-browser-targets` | target id of the loaded page |
| 2 | Observe | `inspect-web-page` (10 s, JSON + WebSocket shapes) | Which scripts and frameworks? Which data feeds, on which origins? REST, WebSocket or SSE? What is stored client-side? |
| 3 | Static | `analyze-web-bundle --fetch-source-maps`, `discover-webmcp-tools` | Chunks and routes, endpoint literals, vendor fingerprints (map library, charts), public source maps |
| 4 | Act | `capture-browser-scenario scenarios/browse.json` | Request order on load, refresh and polling behaviour, console errors, final DOM and screenshot |
| 5 | Pinpoint | `inspect-web-event-listeners` (`SELECTOR=…`) | Where the map and panel interactions are handled |
| 6 | Deepen | `export-web-scripts` + `analyze-javascript-application`; optionally `audit-release-exposure` on downloaded public files | Module, storage, timer and request graph; what the deployment exposes |
| 7 | Rebuild | (agent) | A small reconstruction of one chosen feature, e.g. how a data layer is fetched and refreshed |
| 8 | Verify | (agent) | Compare the reconstruction against the captured requests and DOM |

## Run

```sh
npm install --prefix /tmp/rea --ignore-scripts rea-agents@6.10.1
REA=/tmp/rea/node_modules/.bin/rea ./run.sh
# second pass with the API origins discovered in phase 2/3:
ORIGINS="https://api.example" REA=/tmp/rea/node_modules/.bin/rea ./run.sh
```

Evidence lands in `evidence/`. Findings go in `FINDINGS.md`, which is written
after a real run.
