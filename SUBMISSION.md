# Blind Launch by SealedFlap

**Tagline:** Sealed bids. One fair price. No copy-bidding, no sniping — confidential auctions in front of Flap Pool Launch.

**Hackathon:** BNB Chain Privacy Hackathon — Flap track (Privacy-Powered Token Launches), $5,000 pool
**Submission deadline:** 15 January 2027, 23:59 UTC
**Required submission components:** repository + website + X post + pitch video (see Links; X post and video are placeholders until published)

---

## Short description

Blind Launch by SealedFlap is a sealed-bid, uniform-price commit–reveal auction that sits in front of a Flap Pool Launch. Participants lock a uniform deposit and submit only a hash of their bid, so nobody can copy, front-run, or react to anyone else's bid while the auction is open. After reveals are verified against their hashes, all winners pay the same clearing price. The prototype is live on BNB Chain Testnet (chain 97) with a browser demo that runs the full flow end to end.

## Long description

### The problem

In a normal token launch, every contribution is public in real time. That transparency is gameable:

- **Whale signalling** — a large visible contribution scares smaller participants away, or herds them in.
- **Copy-bidding** — bots and watchers simply mirror the highest visible bid.
- **Last-second sniping** — the outcome is decided by whoever watches the mempool best in the final moments, not by genuine demand.

The launch price ends up set by surveillance and speed, not by what participants actually value the allocation at.

### The solution

Blind Launch puts a confidential auction in front of the launch itself. It runs in three phases:

1. **Commit** — each participant locks a *uniform deposit* (the same amount for everyone, so the deposit leaks nothing about bid size) and submits only a hash: `keccak256(abi.encode(bidder, bid, salt))`. The bid amount never touches the chain during the auction.
2. **Reveal** — after commits close, participants reveal their bid and salt. The contract verifies each reveal against its sealed hash. Bids that are never revealed are disqualified and pay a 10% anti-griefing penalty, so sealing a bid you never intend to honour is not free.
3. **Clearing** — winners are the top revealed bids, up to the number of allocation slots. **Everyone pays the same uniform clearing price** — the lowest winning bid, or the reserve price when there are fewer bids than slots. Winners are refunded `deposit − clearingPrice`; revealed losers are refunded in full. Refunds and proceeds use pull payments, and the contract is reentrancy-guarded.

Proceeds go to the launch beneficiary and are designed to seed a Flap Pool Launch via the Portal contract (see criterion 1 below for the exact integration status).

### Privacy model — exactly what is sealed, and what is not

We are explicit about the boundary, because overstating privacy would be worse than the problem we solve:

| Data | During auction | After reveal |
|---|---|---|
| Bid amount | **Sealed** (hash only) | Public, verifiable against the hash |
| Wallet address | Public | Public |
| Deposit | Public, uniform for everyone (leaks nothing about bid size) | Public |
| Clearing price | Does not exist yet | Public, recomputable by anyone |

**This is not anonymity.** Wallet addresses and the uniform deposit are visible on-chain. What is sealed is the bid amount, for exactly as long as knowing it would let others game the auction. Once the auction closes, everything becomes public and independently verifiable — which is what makes the uniform price trustworthy.

### Honest limits

- Bid amounts are sealed; addresses and deposits are not. Blind Launch provides bid confidentiality, not anonymity.
- The demo runs on **BNB Chain Testnet**. A mainnet Pool Launch factory must be audited and activated by Flap before a production launch can seed a real pool, so mainnet integration is a post-hackathon step that depends on Flap, not something we claim as done.
- The auction is bounded to 64 bidders so on-chain sorting in `finalize()` stays cheap and predictable; scaling beyond that is on the roadmap.

---

## Answers to the judging criteria

### 1. Flap Pool Launch integration

Blind Launch is built as a Flap *Launcher*-style mechanism: it raises the initial allocation its own way (the sealed auction), then the proceeds are designed to seed the token's DEX pool through Flap Pool Launch. The integration point is the official Pool Launch Portal at `0x000042108465206185A077Edc3F3fd2b49060000` (same address on BNB Chain and BNB Chain Testnet, per Flap's developer docs), called via `launchTaxTokenV2` with the auction proceeds as initial liquidity.

Current status, stated plainly: the auction factory and a sample auction are **deployed and verified live on BNB Chain Testnet (chain 97)** — factory `0x907D34E7B5747847a529fc55717b857099caB8dA`, sample auction `0x98f8574603F99BB4bFf0095250731F4b93915BF1` (3 slots, 0.01 tBNB reserve, 0.1 tBNB uniform deposit, 1-day commit + 1-day reveal, created through the factory's `createAuction`). Wiring the proceeds-to-Portal call on testnet is the next milestone. Mainnet Pool Launch factories require Flap audit/activation, so we demonstrate on testnet first and do not claim a mainnet launch.

### 2. Privacy design

Commit–reveal with a uniform deposit:

- During the commit phase, the chain sees only `keccak256(bidder, bid, salt)` and a deposit that is identical for every participant — so neither the hash nor the deposit reveals bid size, and there is nothing to copy, front-run, or snipe.
- Binding the bidder address into the hash prevents commitment copying between accounts.
- Reveals are verified against the sealed hash; a bid cannot be changed after seeing others reveal.
- A 10% penalty on non-reveals deters griefing (sealing bids to distort the auction, then walking away).
- After finalization, the clearing price and every revealed bid are public, so anyone can recompute the result and verify fairness.

The design deliberately seals only what needs sealing — the bid amount, while the auction is live — and keeps everything else transparent and auditable. We do not claim anonymity: addresses and deposits are public.

### 3. Originality and utility

Confidential auctions are named in the official Flap track brief; Blind Launch applies them to the precise moment launches get gamed. The combination is the point:

- **Sealed bids** remove the information advantage of mempool watchers and bots.
- **Uniform clearing price** means a small participant who bids honestly pays the same price as a whale — nobody is punished for bidding their true valuation, and nobody wins by bidding one wei more than a visible rival.
- **Uniform deposit** closes the side channel where deposit size would leak bid size.

The utility is direct: fairer price discovery for launch allocations, less whale signalling, and a launch outcome driven by demand instead of surveillance. Any Flap launch that sells a fixed number of allocation slots can put Blind Launch in front of its Pool Launch.

### 4. Working prototype, end to end

The full flow works today, in two forms:

- **Browser demo** (live website below): create a launch → seal bids with simulated bidders → close the commit phase → reveal → see the uniform clearing price, winners, and refunds. No wallet or gas needed, so judges can run the whole auction in under a minute.
- **On-chain contracts on BNB Chain Testnet**: `SealedFlapFactory` and a sample `SealedFlapAuction` are deployed with code verified on-chain (6,772 and 5,626 bytes respectively), and the sample auction was created through the factory in the deployment run. The contract compiles with solc and the clearing-price logic is unit-tested (`node test/auction.test.js`).

---

## Tech stack

- **Smart contracts:** Solidity `^0.8.24` — `SealedFlapAuction` (commit / reveal / finalize, pull-payment refunds, reentrancy guard, max 64 bidders) and `SealedFlapFactory`
- **Chain:** BNB Chain Testnet (chain 97) for the live deployment; Flap Pool Launch Portal `0x000042108465206185A077Edc3F3fd2b49060000`
- **Tooling:** Node.js, ethers v6, solc 0.8.28 (compile + logic tests, deploy script)
- **Frontend:** static HTML/CSS/JavaScript demo (no build step), hosted on GitHub Pages
- **Privacy primitive:** keccak256 commit–reveal with per-bidder salt and uniform deposits

## Links

- **Website / live demo:** https://azkaanugrah30-debug.github.io/blind-launch-sealedflap/
- **Repository:** https://github.com/azkaanugrah30-debug/blind-launch-sealedflap
- **SealedFlapFactory (BNB Chain Testnet, chain 97):** `0x907D34E7B5747847a529fc55717b857099caB8dA` — https://testnet.bscscan.com/address/0x907D34E7B5747847a529fc55717b857099caB8dA
- **Sample auction (BNB Chain Testnet):** `0x98f8574603F99BB4bFf0095250731F4b93915BF1` — https://testnet.bscscan.com/address/0x98f8574603F99BB4bFf0095250731F4b93915BF1
- **Flap Pool Launch Portal:** `0x000042108465206185A077Edc3F3fd2b49060000`
- **Flap Pool Launch developer docs:** https://docs.flap.sh/en/flap/v2/developers/pool-launch/build-on-pool-launch
- **X post:** [X_POST_LINK — to be added after posting]
- **Pitch video:** `blind-launch-pitch-v3.mp4` in this repo (65s motion graphic, confident English pitch narration with background music, one-line captions per sentence without caption boxes) — upload and paste the public link here before submitting: [VIDEO_LINK]

## Demo steps for judges

**Fastest path — browser demo (no wallet, ~1 minute):**

1. Open https://azkaanugrah30-debug.github.io/blind-launch-sealedflap/
2. Create a launch (slots, reserve price, uniform deposit) or use the preset.
3. Seal your bid: enter an amount and commit — note that only a hash is shown publicly, alongside the simulated bidders' hashes. No bid amounts are visible.
4. Close the commit phase and reveal. Reveals are checked against their sealed hashes.
5. See the result: winners, the single uniform clearing price everyone pays, and each participant's refund (winners: deposit − clearing price; revealed losers: full deposit).

**On-chain verification (BNB Chain Testnet, chain 97):**

1. Open the factory on BscScan testnet: https://testnet.bscscan.com/address/0x907D34E7B5747847a529fc55717b857099caB8dA — confirm deployed code and the `AuctionCreated` event.
2. Open the sample auction: https://testnet.bscscan.com/address/0x98f8574603F99BB4bFf0095250731F4b93915BF1 — check `slots`, `reservePrice`, `deposit`, `commitEnd`, and `revealEnd` in the read functions.
3. (Optional, needs tBNB from the official faucet) Call `createAuction` on the factory to spin up your own auction, then `commit` a `keccak256(abi.encode(yourAddress, bid, salt))` hash with the uniform deposit, `reveal` after `commitEnd`, and `finalize` + `withdrawRefund` after `revealEnd`.

**Local check:**

```bash
git clone https://github.com/azkaanugrah30-debug/blind-launch-sealedflap
cd blind-launch-sealedflap
npm install
node test/auction.test.js
```

## Roadmap

**Done**

- [x] Auction contract + factory (commit–reveal, uniform clearing price, anti-griefing penalty, pull-payment refunds)
- [x] Compile check + clearing-price logic tests
- [x] Browser demo running the full flow end to end
- [x] Factory + sample auction deployed and verified on BNB Chain Testnet (chain 97)

**Before / around submission (deadline 15 Jan 2027, 23:59 UTC)**

- [ ] Wallet mode in the frontend against the live testnet factory (real commits/reveals from the demo page)
- [ ] Wire auction proceeds into the Flap Pool Launch Portal call (`launchTaxTokenV2`) on testnet
- [ ] Pitch video, X post, HackQuest submission

**Post-hackathon**

- [ ] Engage Flap for mainnet factory audit/activation, then a production mainnet launch
- [ ] Scale beyond 64 bidders (e.g. batched or off-chain-assisted clearing with on-chain verification)
- [ ] Stronger privacy options for participants who want them (e.g. shielded deposits), without weakening the verifiability of the clearing price
- [ ] Creator tooling: launch templates, allocation-slot presets, and analytics for completed auctions
