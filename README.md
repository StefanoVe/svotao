# Svotao

Monorepo Nx (bun) con due prodotti:

- **Vecho Share** (`apps/svotao-p2p-share-client`, `apps/svotao-share-api`): trasferimento di file P2P tra browser via WebRTC. Il server gestisce solo stanze e signaling. Client Angular 20 con SSR, API Express 5 + Socket.IO.
- **Svotao iOS** (`apps/svotao-ios`): calorie tracker nativo per iOS 27 (Swift 6, SwiftUI, SwiftData), local-first e senza backend. Specifiche in `specs/`.

I comandi di sviluppo, l'architettura e le regole di lavoro sono in [`CLAUDE.md`](CLAUDE.md).

## Sviluppo rapido

```sh
bun install
bun run p2p:server   # API su http://localhost:3000
bun run p2p:client   # client su http://localhost:4200
```

## Svotao iOS: installare l'app senza App Store


L'IPA è **non firmato**: lo firma l'app che lo installa (SideStore o LiveContainer). Ogni release pubblica anche una sorgente in formato AltStore.

**URL della sorgente:** `https://stefanove.github.io/svotao/apps.json`

**IPA diretto:** https://github.com/StefanoVe/svotao/releases/latest/download/Svotao.ipa (se `latest` non punta a una release Svotao, usa la pagina Releases e scegli il tag `svotao-v*`).

#### SideStore

1. Su iPhone apri SideStore, tab **Sources**.
2. Tocca **+** in alto e incolla l'URL della sorgente, poi **Add**.
3. Apri la sorgente **Svotao**, tocca **Free** accanto all'app e conferma.
4. Per aggiornare, apri di nuovo la sorgente: compare la nuova versione, tocca **Update**.

Con un Apple ID gratuito l'app scade dopo 7 giorni e SideStore la rinnova da solo quando è connesso alla VPN di SideStore. Il widget è un'app extension e conta nel limite di App ID gratuiti.

#### LiveContainer

LiveContainer esegue l'IPA dentro di sé e lo firma con il certificato di LiveContainer stesso.

Metodo A, da SideStore (consigliato):
1. Aggiungi la sorgente in SideStore come sopra.
2. Nella pagina di Svotao scegli **Open in LiveContainer** (o condividi l'IPA verso LiveContainer).

Metodo B, IPA diretto:
1. Scarica `Svotao.ipa` dalla pagina Releases (Safari, poi **Salva su File**).
2. In LiveContainer apri la tab **Apps**, tocca **+** e scegli il file `.ipa`.
3. Tocca l'app per avviarla. Per aggiornare, importa il nuovo IPA e scegli di sostituire l'app esistente. I dati restano nel container.

Se la tua versione di LiveContainer supporta le sorgenti AltStore, puoi anche incollare lì l'URL della sorgente.

#### Limiti noti

- Richiede iOS 27 o successivo.
- Dentro LiveContainer widget e App Intents possono non funzionare, perché dipendono da un'app extension installata dal sistema.
- La sorgente mostra sempre solo l'ultima versione.

## Pubblicare una nuova build

Vedi la sezione "Svotao iOS: publishing the build" in [`CLAUDE.md`](CLAUDE.md): `scripts/ios-release.sh` compila l'IPA sul Mac e crea la release; il workflow `svotao-ios-source.yml` aggiorna la sorgente.
