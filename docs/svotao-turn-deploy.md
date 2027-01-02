# Svotao TURN Deploy

Use `caprover-coturn-template.yml` from CapRover's One-Click Apps `TEMPLATE`
screen.

## Values

- Public VPS IP: the public IPv4 address of the CapRover VPS.
- TURN Realm: a domain that points to the VPS, for example `p2p-api.vps.notifyapp.it`.
- TURN Username: `svotao`.
- TURN Password: a long random password.

## VPS Firewall

Open these ports on the VPS/provider firewall:

```text
3478 TCP
3478 UDP
49160-49259 TCP
49160-49259 UDP
```

WebRTC relay candidates may use UDP even when the client connects to TURN over
TCP, so both the TURN listener and relay range must be open for UDP.

The relay range is 100 ports (49160-49259) because each peer takes one
allocation per TURN URL and per network interface, so the previous 11-port
range ran out after a few sessions. After changing the range, open the
firewall and redeploy the TURN app, since the port mapping and `--max-port`
come from the template.

## svotao-share-api Environment

After Coturn is deployed, set these env vars on the existing `svotao-share-api`
CapRover app:

```env
TURN_URLS=turn:p2p-turn.vps.notifyapp.it:3478?transport=udp,turn:p2p-turn.vps.notifyapp.it:3478?transport=tcp
TURN_USERNAME=svotao
TURN_CREDENTIAL=<same password used in the TURN template>
```

List UDP first and TCP as the fallback. Measured on 2027-01-02 between two
peers on one Mac through this TURN server: TCP gave 0.4-2.1 MB/s and UDP
6.4-7.4 MB/s, versus about 21 MB/s direct.

Leave `RTC_FORCE_RELAY` unset or `false` in production. `true` sends every
transfer through the VPS, even between devices on the same LAN. Use it only to
test TURN.

Restart or redeploy `svotao-share-api` after changing the env vars.
