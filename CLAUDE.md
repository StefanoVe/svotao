# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Nx monorepo (package manager: **bun**) for "Vecho Share", a browser-to-browser P2P file transfer app. Files go directly between peers over a WebRTC data channel. The server only handles rooms and signaling.

Projects:
- `apps/svotao-p2p-share-client`: Angular 20 client with SSR (`outputMode: server`) and Tailwind 4. This is the main product.
- `apps/svotao-share-api`: Express 5 + Socket.IO signaling server, built with esbuild and run with Bun in production.
- `interfaces` (`@svotao/interfaces`): shared types and the `EnumSocketIOAppEvents` socket event names that both client and API use. Change event names and payload shapes here.

Much of the infrastructure comes from the author's own `vecholib` package (`vecholib/backend`, `vecholib/angular/*`, `vecholib/interfaces`). This includes the Express/Socket.IO bootstraps, `SocketioFloorManager` (room and socket bookkeeping), `LogManager`, `SocketConnectionHandlerService`, toasts and `LiquidGlassContainer`. Look in `node_modules/vecholib` for anything not defined in this repo.

## Commands

```sh
bun run p2p:server        # API on http://localhost:3000 (nx serve svotao-share-api)
bun run p2p:client        # client on http://localhost:4200, no HMR
bun run release           # build + deploy both to CapRover (see below)

# build both apps (env vars avoid Nx daemon/cloud issues)
NX_DAEMON=false NX_ISOLATE_PLUGINS=false NX_NO_CLOUD=true npx nx run-many -t build -p svotao-p2p-share-client svotao-share-api

# tests (Jest). Run directly with the project config:
npx jest --config apps/svotao-p2p-share-client/jest.config.ts --runInBand
npx jest --config apps/svotao-share-api/jest.config.ts --runInBand
# single test file / test name:
npx jest --config apps/svotao-share-api/jest.config.ts apps/svotao-share-api/src/socket.io/events/signaling.spec.ts -t "<name>"

npx nx lint svotao-p2p-share-client
```

The root `npm test` script is a placeholder. Use the Jest commands above. The Jest configs map `@svotao/interfaces` and the `vecholib/angular/*` entry points by hand in `moduleNameMapper`. If a test can't resolve a new import, add a mapping there.

Prettier: single quotes.

## Architecture

### Transfer flow
1. The client connects to Socket.IO and sends JSON `user` (`{ room }`) and `agent` (`{ id }`) in the handshake (`auth`/`query`). `socket.io/index.ts` normalizes these into headers, validates them, and joins the socket to a self-room named after its agent id and to a peer room. A random room is created when none is given. The server then emits `SocketReady` and broadcasts `RoomUpdated`.
2. The route `s/rooms/:room` loads `App`. The room URL is `${clientUrl}/s/rooms/<room>`.
3. Only file **metadata** is published (`PublishFile`). It is stored in the floor manager's per-socket data and broadcast to the room.
4. A peer sends `RequestFile` (or the owner offers the file). The server relays the request and the accept, then forwards SDP offer/answer and ICE candidates. Peers are always addressed by **agent id**, which is also the self-room name, and never by socket id. Each handler in `apps/svotao-share-api/src/socket.io/events/` checks `canSignal` (target is in the same room and is not the sender) and validates payloads (`signaling.ts`).
5. `WebRTCService` (client) holds one session at a time, inbound or outbound. It sends the file in chunks of at most 64 KiB (also capped by SCTP `maxMessageSize`), with buffered-amount backpressure (2 MiB high / 512 KiB low watermarks). The receiver assembles ~4 MiB Blob parts, checks the size, triggers the download and sends an **ack**. The sender only reaches 100% after the ack. Other mechanisms: a generation counter and `AbortController` discard stale async work, and a 120 s inactivity watchdog stops stalled transfers. `close()` releases everything.

`SocketService` extends vecholib's `SocketConnectionHandlerService`. It wires socket events to `WebRTCService`, and on reconnect it re-publishes the file metadata and keeps the room. Data-channel and send-loop work runs outside the Angular zone, and only progress and error updates re-enter it.

### ICE / TURN
The client fetches `GET /rtc-config` from the API (5 s timeout). On error it falls back to STUN and does not cache the fallback. The API always returns Google STUN, and adds TURN when these env vars are set: `TURN_URLS` (comma-separated), `TURN_USERNAME`, `TURN_CREDENTIAL`. `RTC_FORCE_RELAY=true` sets `iceTransportPolicy: 'relay'`. Without TURN, transfers between different networks fail. Coturn deployment is covered in `docs/svotao-turn-deploy.md` and `caprover-coturn-template.yml`.

### Environments
`apps/svotao-p2p-share-client/src/environments/`: dev uses `localhost:3000` (API) and `localhost:4200` (client). The production file is swapped in through `fileReplacements`.

### Deployment
Both apps are deployed to CapRover with each project's `deploy` target. The target copies the Dockerfile and `captain-definition` into `dist/`, tars the folder and runs `caprover deploy` (apps `p2p-client` and `p2p-api`). The client runs `node server/server.mjs` (Angular SSR Express). The API runs `bun main.js`. Deploy client and API together: the sender expects an ack, so an older receiver makes new senders time out.

## Docs
- `docs/transfer-robustness-review.md` (Italian): the transfer-protocol hardening review and known limits. Receiving keeps the whole Blob in memory, so very large files are a problem. There is one session at a time and no resume. Signaling has no per-transfer id.
- `share-bugs.md`: open bug notes (Italian).
