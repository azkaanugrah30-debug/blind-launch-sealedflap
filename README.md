# Blind Launch by SealedFlap

**Confidential sealed-bid auctions for token launches on Flap.**
Built for the BNB Chain Privacy Hackathon — Flap track (Privacy-Powered Token Launches).

Live demo: https://azkaanugrah30-debug.github.io/blind-launch-sealedflap/

## The problem

In a normal token launch, every contribution is public in real time. Whales
signal size to scare smaller participants, bots copy the highest bid, and
last-second sniping changes the outcome. The launch price is set by whoever
watches the mempool best — not by genuine demand.

## How it works (commit–reveal)

1. **Commit** — each participant locks a *uniform deposit* and submits only a
   hash: `keccak256(abi.encode(bidder, bid, salt))`. The bid amount never
   touches the chain.
2. **Reveal** — after commits close, participants reveal bid + salt. The
   contract verifies each reveal against its sealed hash. Bids that are not
   revealed are disqualified and pay a 10% anti-griefing penalty.
3. **Clearing** — winners are the top bids up to the number of allocation
   slots. **Everyone pays the same uniform clearing price** (the lowest
   winning bid, or the reserve price). Winners are refunded
   `deposit − clearingPrice`; revealed losers are refunded in full.
4. **Launch** — proceeds go to the launch beneficiary, designed to seed a
   [Flap Pool Launch](https://docs.flap.sh/en/flap/v2/developers/pool-launch/build-on-pool-launch)
   (Portal `0x000042108465206185A077Edc3F3fd2b49060000` on BNB Chain and
   BNB Chain Testnet). Mainnet Pool Launch factories require Flap audit /
   activation, so the end-to-end demo targets BNB Chain Testnet first.

## Privacy model — exactly what is sealed

| Data | During auction | After reveal |
|---|---|---|
| Bid amount | **Sealed** (hash only) | Public, verifiable against hash |
| Wallet address | Public | Public |
| Deposit | Public, uniform for everyone (leaks nothing) | Public |
| Clearing price | Does not exist yet | Public, recomputable by anyone |

We do not claim anonymity. We claim **bid confidentiality while it matters**:
nobody can copy, front-run, or react to your bid before the auction closes.

## Contracts

- `contracts/SealedFlapAuction.sol` — auction (commit / reveal / finalize /
  pull-payment refunds, reentrancy-guarded) + `SealedFlapFactory`.
- Bounded to 64 bidders so on-chain sorting in `finalize()` stays cheap.
- `test/auction.test.js` — solc compile check + clearing-price logic tests.

```bash
npm install
node test/auction.test.js
```

## Demo

Open `index.html` (or the live demo above). Demo mode runs fully in the
browser with simulated bidders — create a launch, seal your bid, close the
commit phase, reveal, and see the uniform clearing price and refunds.

## How this maps to the Flap track judging criteria

1. **Flap Pool Launch integration** — the auction contract is the launch
   mechanism (a Flap *Launcher* raises initial liquidity its own way, then
   launches into the DEX pool). Proceeds are designed to call the Pool Launch
   Portal `0x000042108465206185A077Edc3F3fd2b49060000` (BNB Chain and BNB
   Chain Testnet, per official Flap docs) via `launchTaxTokenV2`. Mainnet
   factories must be audited/enabled by Flap, so integration is demonstrated
   on BNB Chain Testnet first. Status: auction contract deployed live on
   BNB Chain Testnet (factory + sample auction, addresses below) and the
   browser demo runs the full flow; Portal call wiring is the next
   milestone below — not claimed as done yet.
2. **Privacy design** — commit–reveal: bid amounts are sealed as
   `keccak256(bidder, bid, salt)` hashes during the auction; uniform deposits
   leak nothing; reveals are verified against hashes; the uniform clearing
   price is recomputable by anyone. See the privacy table above.
3. **Originality and utility** — confidential auctions are named in the
   official Flap brief; Blind Launch applies them to the exact moment
   launches get gamed (copy-bidding, whale signalling, sniping) with a
   uniform price that treats small participants fairly.
4. **Working prototype** — end-to-end core flow in the live demo: create
   launch → seal bids → close commits → reveal → uniform clearing price,
   winners, refunds. Contract compiles and clearing logic is unit-tested.

### Builder resources used

- Build on Flap Pool Launch: https://docs.flap.sh/en/flap/v2/developers/pool-launch/build-on-pool-launch
- Example launchers and vaults: FlapPoolLaunchVaultExample (linked from the docs above)
- Deployed contract addresses: Pool Launch Portal `0x000042108465206185A077Edc3F3fd2b49060000` (official docs); SealedFlapFactory on BNB Chain Testnet [`0x907D34E7B5747847a529fc55717b857099caB8dA`](https://testnet.bscscan.com/address/0x907D34E7B5747847a529fc55717b857099caB8dA); sample SealedFlapAuction [`0x98f8574603F99BB4bFf0095250731F4b93915BF1`](https://testnet.bscscan.com/address/0x98f8574603F99BB4bFf0095250731F4b93915BF1)

## Deploy to BNB Chain Testnet (chain 97)

```bash
npm install
KEY_FILE=/path/to/deployer-key node scripts/deploy-testnet.mjs
```

This deploys `SealedFlapFactory`, creates one sample auction, and verifies
both contracts have code on-chain. The deployer needs tBNB gas first —
claim 0.3 tBNB/day from the official faucet
(https://www.bnbchain.org/en/testnet-faucet; requires captcha and
0.002 BNB held on BSC mainnet in the claiming wallet).

**Status (16 Dec 2026): LIVE on BNB Chain Testnet (chain 97).**
SealedFlapFactory [`0x907D34E7B5747847a529fc55717b857099caB8dA`](https://testnet.bscscan.com/address/0x907D34E7B5747847a529fc55717b857099caB8dA)
(6,772 bytes of code verified on-chain) and one sample auction
[`0x98f8574603F99BB4bFf0095250731F4b93915BF1`](https://testnet.bscscan.com/address/0x98f8574603F99BB4bFf0095250731F4b93915BF1)
(5,626 bytes; 3 slots, 0.01 tBNB reserve, 0.1 tBNB uniform deposit,
1-day commit + 1-day reveal), created through the factory's
`createAuction` in the same deployment run.

## Roadmap to submission (15 Jan 2027)

- [x] Auction contract + factory, compile + logic tests
- [x] Browser demo (create → commit → reveal → result)
- [x] Deploy factory + sample auction to BNB Chain Testnet (live 16 Dec 2026, addresses above)
- [ ] Wire wallet mode in the frontend against the live factory
- [ ] Flap Pool Launch integration on testnet (proceeds → pool liquidity)
- [ ] Pitch video + X post + HackQuest submission
