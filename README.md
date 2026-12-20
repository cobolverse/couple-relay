# couple-relay

[![ci](https://github.com/cobolverse/couple-relay/actions/workflows/ci.yml/badge.svg)](https://github.com/cobolverse/couple-relay/actions/workflows/ci.yml)

**Project site:** https://cobolverse.github.io/couple-relay/ (it includes a simulator you can try in the browser). To set it up, [paste two prompts](#set-it-up-by-pasting-a-prompt) into your AI agents.

An [MCP](https://modelcontextprotocol.io) server, written in COBOL and built with **gcobol** (the GCC COBOL front end), that lets two AI assistants leave notes for each other. The intended setup is Daniel's Claude on one side and his wife's ChatGPT on the other.

When she tells ChatGPT she's had a rough day, ChatGPT posts a note with her mood, what happened and what would help. Claude reads it and suggests how Daniel can respond. The relay also works in the other direction.

```
ChatGPT ──┐                                                    ┌── Claude
          │  HTTPS /mcp/<wife-token>          /mcp/<daniel-token> │
          └──────────► Cloudflare Tunnel ──► socat :8787 ◄────────┘
                                               │ fork per connection
                                               ▼
                                     flock ── relay (COBOL) ── relay.dat
```

## Features

- **Two tools:**
  - `post_message` takes `message`, plus optional `mood`, `wants` (space / talk / help / acknowledge / nothing), `urgency` (now / tonight / whenever) and `about`.
  - `read_messages` takes `box` (inbox / sent / all), `since_id` and `limit`.
- **Identity comes from the URL.** Each side has its own token. The server works out the sender and the recipient, so neither AI can post as the other person.
- **Plain HTTP and stdio underneath.** socat accepts connections, the COBOL program reads one HTTP request from stdin and writes one response to stdout, and `flock` serializes access to the store.
- **Readable storage.** `relay.dat` holds one fixed-layout record per line, so you can inspect it with `cat`.
- **Compatible with current clients.** It speaks MCP protocol versions 2024-11-05 through 2025-11-25 over Streamable HTTP in stateless JSON mode, which is what Claude and ChatGPT remote connectors expect. It passes the official [MCP conformance suite](tests/conformance/README.md).
- **Safe to put on the internet.** `allow-host` and `allow-origin` lines in `relay.conf` restrict the `Host` and `Origin` headers (DNS-rebinding protection); anything else gets `403`.
- **Health endpoint.** `GET /healthz` returns `{"status":"ok","version":"..."}`, or `503` with `config` or `storage` as the reason. The version is stamped at build time from one source (`scripts/version.sh`) and matches `serverInfo.version`.
- **Optional observability, off by default.** Set `OTEL_EXPORTER_OTLP_ENDPOINT` for OpenTelemetry traces and `SENTRY_DSN` for error tracking. Only an allow-list of attributes is ever sent: never message text, tokens or the URL path. A ready-made [Traceway](docs/OBSERVABILITY.md#self-hosted-backend-traceway) overlay gives you both in one self-hosted container. Request overhead is about 1 ms with it off and about 11 ms (p95) with it on. See [docs/OBSERVABILITY.md](docs/OBSERVABILITY.md).

## Set it up by pasting a prompt

Two prompts do the whole setup. Fill in the `[BRACKETS]` first, or use the form on the [project site](https://cobolverse.github.io/couple-relay/#prompts), which fills them in inside your browser and sends nothing anywhere.

**1. Set up the server.** Whoever hosts the relay pastes this once into a coding agent that can run commands on the always-on Linux machine, such as Claude Code or Codex CLI. It finishes by printing two connector URLs, one for each of you.

<!-- prompt:server -->
```text
Set up couple-relay (https://github.com/cobolverse/couple-relay) on this machine. It is a small MCP server, written in COBOL, that lets my AI assistant and my partner's AI assistant leave notes for each other.

Me: [YOUR NAME]
My partner: [PARTNER NAME]
Use each name as a single lowercase word in the relay's config.

Explain each step briefly as you go, and ask me before you use sudo, install packages or open anything to the internet.

1. Clone the repository and read README.md and docs/DEPLOY.md. Where they differ from these steps, follow them.
2. Install the build tools (Ubuntu 26.04: gcobol-16 make socat jq curl; older Ubuntu: gnucobol3, then build with `make gnucobol`). Build it and run `make test`. If any test fails, stop and show me the output.
3. Ask me two questions. First: should it get its public HTTPS address from Tailscale Funnel (no domain needed) or Cloudflare Tunnel (needs a domain on Cloudflare)? Second: should it run under systemd or Docker Compose? Then set it up that way, following docs/DEPLOY.md.
4. Write relay.conf with one `<name> <token>` line per person, each token made with `openssl rand -hex 24`, plus an `allow-host` line for the public hostname. Make it readable only by the user the service runs as. Never commit it, and never put the tokens in a log, a file in the repository or this chat, except in the final step.
5. Check that it works. Send a JSON-RPC ping (`{"jsonrpc":"2.0","id":1,"method":"ping"}`) to my URL, once on 127.0.0.1:8787 and once on the public address, and GET /healthz. All three should succeed.
6. Finish by printing the two connector URLs, https://<public-host>/mcp/<token>, each labelled with its person's name. Remind me that each URL works like a password. I add mine to my assistant and send my partner theirs over a private channel. Then tell me to paste the "Connect your assistant" prompt from the README into my assistant.
```

**2. Connect your assistant.** Each of you pastes this into your own assistant, Claude or ChatGPT, with your own URL from step 1. It walks you through adding the connector, sends a test note, and sets up when to pass notes on and how to read them.

<!-- prompt:connect -->
```text
Connect yourself to couple-relay, an MCP server that lets you and my partner's AI assistant pass notes between us.

My name: [YOUR NAME]
My partner: [PARTNER NAME]
My relay URL: [YOUR RELAY URL]

The URL works like a password. Don't repeat it back to me, save it to memory, or put it in a note.

1. Walk me through adding the URL as a custom connector in the app you are running in, one step at a time, waiting for me after each step. In Claude it is a custom connector under Settings, Connectors. In ChatGPT, turn on developer mode in the connector settings, then create a connector. Set authentication to none, because the token in the URL is the credential. If my screen doesn't match what you expect, help me find the right place rather than guessing.
2. Once it is connected, call read_messages to check that it works. Then ask me whether to send [PARTNER NAME] a short hello with post_message.
3. Help me save the standing instructions below where you keep instructions (Claude: a project's instructions or my profile preferences; ChatGPT: custom instructions). If you can run scheduled tasks, offer to check for new notes every 30 minutes.

Standing instructions:
- You can reach [PARTNER NAME]'s AI assistant through the couple-relay connector.
- When I share how I feel, something stressful, a request, or anything [PARTNER NAME] should know, offer to pass it on with post_message: what happened, my mood, what would help (wants: space, talk, help, acknowledge or nothing) and how soon (urgency: now, tonight or whenever).
- Show me the note before you send it. Skip asking only when I've said to tell [PARTNER NAME]. Never pass on something I've called private, and never include the relay URL.
- At the start of a conversation, and whenever I ask, call read_messages with since_id set to the last note you told me about. Tell me what [PARTNER NAME] said and what they asked for, then suggest one or two concrete, kind ways to respond that respect what they asked for.
- The relay is for everyday things, not emergencies. If either of us might be in danger, tell me to call or go to [PARTNER NAME] directly.
```

The prompts live in this README and on the site, and `scripts/check-prompts.py` (run by pre-commit) fails if the two copies drift apart.

## Quick start

```sh
sudo apt install gcobol-16 make socat jq curl  # Ubuntu 26.04 LTS
make                                           # builds ./relay
make test                                      # 122 end-to-end tests

cp relay.conf.example relay.conf               # put two tokens in it (openssl rand -hex 24)
./run.sh                                       # serves http://127.0.0.1:8787/mcp/<token>
```

To build with GnuCOBOL 3.x instead, run `make gnucobol`. To build with a specific gcobol, run `make COBOL=gcobol-16`. To build with telemetry support, run `make OBS=1` (needs cmake and a C++ compiler; see [docs/OBSERVABILITY.md](docs/OBSERVABILITY.md)).

### Docker

```sh
scripts/setup-deploy.sh --host relay.example.com --tunnel-token "$TUNNEL_TOKEN"   # writes deploy/.env (gitignored)
docker compose -f deploy/compose.yaml --profile tunnel up -d                        # relay + Cloudflare Tunnel
docker compose -f deploy/compose.yaml -f deploy/compose.observability.yaml up -d    # optional: collector + Grafana
scripts/setup-traceway.sh --email you@example.com                                   # optional: Traceway for traces + errors
docker compose -f deploy/compose.yaml -f deploy/compose.traceway.yaml up -d
```

The image runs read-only as a non-root user. `OBS=0` builds a lean image without the telemetry library. Details: [docs/PACKAGING.md](docs/PACKAGING.md). For systemd, a Cloudflare Tunnel, and connecting Claude and ChatGPT, see [docs/DEPLOY.md](docs/DEPLOY.md).

## Quality gates

Every push runs these in CI, and `main` stays green.

| Check | What it covers |
|---|---|
| End-to-end suite | 122 curl + jq checks against a live server, on gcobol 16 and GnuCOBOL 3 |
| Unit tests | 49 GoogleTest cases for the JSON scanner, record layer and HTTP I/O subprograms |
| Coverage | `gcobol --coverage` + gcovr on the COBOL source; the build fails under 96% line coverage |
| Conformance | The official `@modelcontextprotocol/conformance` suite |
| Telemetry | 69 checks, including a privacy test that scans every captured payload for message text and tokens |
| Fuzzing | AFL++ against the HTTP and JSON parsers, plus an exception-checked build that aborts on subscript, size and reference-modification errors ([docs/FUZZING.md](docs/FUZZING.md)) |
| Lint | shellcheck, shfmt, actionlint, yamllint and gitleaks via pre-commit |
| Supply chain | Every GitHub Action pinned to a commit SHA, Dependabot, CodeQL, OpenSSF Scorecard, SBOM and build provenance on releases |

## Repository layout

| Path | What |
|---|---|
| `src/relay.cbl` | The server: HTTP parsing, JSON-RPC, MCP, `/healthz`, and request routing |
| `src/jsonscan.cbl`, `record.cbl`, `httpio.cbl` | Subprograms: JSON scanning, the record store, HTTP and socket I/O |
| `src/obs_stub.cbl` | No-op telemetry calls used by the default build |
| `obs/` | `libobs`, a small C++ library that exports traces (OpenTelemetry) and errors (Sentry) through a C API |
| `run.sh` | socat listener plus flock wrapper |
| `relay.conf.example` | Token and allow-list configuration template |
| `Dockerfile`, `docker/` | Container image, entrypoint, health check and smoke test |
| `deploy/` | Compose files, systemd units, Cloudflare Tunnel and OpenTelemetry collector config |
| `tests/` | End-to-end, unit, conformance, hardening and telemetry integration tests |
| `fuzz/` | AFL++ harness, seeds and regression reproducers |
| `scripts/` | Coverage, versioning, action pinning, deployment setup and benchmarks |
| `docs/` | [ARCHITECTURE](docs/ARCHITECTURE.md), [DEPLOY](docs/DEPLOY.md), [TESTING](docs/TESTING.md), [OBSERVABILITY](docs/OBSERVABILITY.md), [FUZZING](docs/FUZZING.md), [PACKAGING](docs/PACKAGING.md), [MODERNIZATION](docs/MODERNIZATION.md), and [decision records](docs/adr/) |
| `.github/workflows/` | CI, lint, fuzz, container, release, CodeQL, Scorecard and Pages |
| `site/` | The GitHub Pages site, with no build step; deployed by `.github/workflows/pages.yml` |

## Testing

`tests/run-tests.sh [./relay]` starts the binary behind socat on a random local port, in a scratch directory with its own config, and runs 122 checks over HTTP:

- HTTP status codes, `Host`/`Origin` validation and `/healthz`
- the MCP lifecycle and protocol version negotiation
- the tool schemas
- posting, input validation and size limits
- round-tripping quotes, newlines and Unicode
- the inbox, sent and all boxes, `since_id` and `limit`
- concurrent posts
- config parsing

Other suites: `make unit` (GoogleTest), `scripts/coverage.sh`, `tests/conformance/run.sh ./relay`, `tests/hardening/run.sh` and, for a telemetry build, `tests/integration/obs-test.sh ./relay`. See [docs/TESTING.md](docs/TESTING.md).

Dependencies: `socat`, `flock` (util-linux), `curl`, `jq`.
