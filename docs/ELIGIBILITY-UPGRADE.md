# Eligibility upgrade — Flap Track requirements (23 Dec 2026)

Official requirements sent by Azka from Flap's post: build a Vault or Pool
Launch on Flap; deploy on BNB Chain testnet (no audit required); **use the
Flap UI template and publish in the Flap dev group to obtain a preview link —
standalone websites are not eligible**; submit testnet demo + Flap UI preview
link + source code + short write-up. Bonus: privacy integrations (ZK
whitelist presales, private Vault claims, shielded presales).

## Gap vs the 16 Dec submission (honest)

| Requirement | Before | Now in this repo |
|---|---|---|
| Pool Launch build | Auction + adapter ABI; adapter NOT a recorded Launcher, no `description()`/`launcherDataSchema()` | `contracts/SealedLauncher.sol`: `SealedLauncherFactory` (`lf-v1`, Portal-only `newLauncher`, schema matching decoded config) + `SealedLauncher` (auction inside, v1 `description()` JSON, `launchTaxTokenV2` once, EXPLICIT distribution to itself, winner `claimTokens()`) |
| Testnet deploy | Old factory/auction live on chain 97 | **Deployed 23 Dec 2026**: factory `0xe21197f5eAEFb4528d37CBa8a092687A65421Def` (chain 97), sample Launcher `0x7b8F5fF4F630D4C320346F63574E70B280d31cF5` created through Portal tx `0x4f53a941641d56ece2553bcdaac7252225a83be91e53a935875db15c93907c4c`. E2E auction Launcher `0x3712589bc049080e0f72aec1b9bcc2e714e2a675`: commit + reveal verified on testnet (see deployment record below) |
| Flap UI template | Standalone GitHub Pages site only — **not eligible** per new text | `flap-ui/sealed-launcher/` 3-file Launcher UI package (`launcher-config-preview/v1`): `Component.tsx` (LauncherConfig + Launcher), `manifest.json`, `i18n.json` (en/zh/ko). Reads + zero-arg actions (finalize/withdrawRefund/claimTokens) declared |
| Preview link | None | Factory address is in manifest; official template checker (`launcher:check-source`) **passes** and packager produced the 3-file ZIP (sha256 `00d3cc8f0bd002f52c248175d061624fb5679b86a80905c35b063a390f27826a`). Remaining: send ZIP to Flap dev group → Flap Workbench publishes preview links. **Preview link not obtained yet** |
| Privacy bonus | Commit-reveal sealed bids | Same mechanism, now inside the Launcher. Honest scope: bid amounts sealed, addresses/deposit public. NOT ZK, NOT shielded, NOT anonymous — do not claim those |
| Trigger / VaultEX | None | `finalize()` is permissionless after revealEnd, so a keeper/Flap Trigger callback *can* close the auction; Trigger registration is NOT integrated/claimed. VaultEX not used |

## Known deviations / risks

- Factory/Launcher do not inherit Flap's `LauncherFactoryBase`/`LauncherBase`
  and are not beacon-upgradeable (`upgradeVaultImplementation` reverts).
  Flap audit for mainnet enabling may require rebuilding on the official
  bases from `src/flap/` of FlapPoolLaunchVaultExample. Testnet preview is
  the hackathon target; no audit required per requirements.
- Launcher UI generic wallet bridge only supports zero-argument actions, so
  `commit(bytes32)` / `reveal(bid,salt)` cannot be sent from the Launcher
  detail component. Participation needs either the standalone demo (judges
  only, not the eligible surface) or a Mini App v2 with declared
  walletContracts. This is the biggest remaining product gap.
- Template checker/packager WAS run 23 Dec after Azka's explicit go-ahead
  ("Ya lanjutkan semuanya sampe jadi"): checker initially rejected
  `new Intl.DateTimeFormat()` (fixed to direct call), then passed
  (`ok: true`, chainId 97, factory as above); packager produced
  `sealed-launcher-launcher.zip` with exactly Component.tsx + i18n.json +
  manifest.json.
- Creation floor: `poolQuote` must clear Flap's on-chain floor at launch;
  small testnet auctions may revert `LaunchLiquidityTooLow`. Not yet tested
  end-to-end against the live Portal.

## Official sources verified 23 Dec 2026

- Docs: https://docs.flap.sh/en/flap/v2/developers/pool-launch/build-on-pool-launch
- Pool Launch example: https://github.com/flap-sh/FlapPoolLaunchVaultExample
- Vault example: https://github.com/flap-sh/FlapVaultExample (linked from Pool example README)
- UI template: https://github.com/flap-sh/flap-vault-component-template
  (Pool Launch UI guide: examples/launcher-runtime/README.md in that repo —
  ZIP handoff to Flap, Workbench publishes creation + detail preview links)
- Portal: 0x000042108465206185A077Edc3F3fd2b49060000 (BNB Chain + testnet)

## Deployment record (23 Dec 2026, BNB Chain Testnet 97)
- Factory: 0xe21197f5eAEFb4528d37CBa8a092687A65421Def (spec lf-v1, code verified on-chain)
- Sample Launcher (via Portal newLauncher): 0x7b8F5fF4F630D4C320346F63574E70B280d31cF5
  tx 0x4f53a941641d56ece2553bcdaac7252225a83be91e53a935875db15c93907c4c
- E2E Launcher: 0x3712589bc049080e0f72aec1b9bcc2e714e2a675
  create 0x2d702a5990bdb6c9c6bcf0066413484d2c41fb1eaf5ab1e507b7f00e39df4417
  commit 0xc198ec09add76443f16e8f8eaaed414fa8ce09fb356301611c56bf7c82dc3332
  reveal 0xe48c3550bd9bda58b31c32b00f1c930f7d21de05a9eab1122a3b24238f1640d0
  finalize 0xfe98adef8f8a30b5587c79de67b42e04421708c172f7fcc6bd74a1d6d35b5019 (finalized=true, winners=1, clearing=0.001 tBNB)
- Commitment formula: keccak256(abi.encode(bidder, bid, salt)) — NOT packed.
- ZIP sha256: 00d3cc8f0bd002f52c248175d061624fb5679b86a80905c35b063a390f27826a
