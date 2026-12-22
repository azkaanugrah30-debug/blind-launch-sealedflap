# Flap Pool Launch integration — Blind Launch by SealedFlap

How the sealed-bid auction connects to Flap Pool Launch, what is verified
against Flap's official documentation, and what still has to happen before a
mainnet launch. Written to be honest: nothing in this repo claims a mainnet
Flap launch works today.

## The flow

```
Creator ──deploy──▶ FlapPoolLaunchAdapter ──createAuction()──▶ SealedFlapAuction
                    (beneficiary = adapter)                     │ commit (sealed hash + uniform deposit)
                                                                │ reveal (bid + salt checked vs hash)
                                                                │ finalize (uniform clearing price)
                    ◀──pullProceeds() = withdrawProceeds()──────┘
                    │  proceeds = clearingPrice × winners + 10% non-reveal penalties
                    ▼
        Portal.launchTaxTokenV2{value: poolQuote + creatorBuyQuote}(p, distribution, creatorBuy)
                    │
                    ▼
        Tax token created + DEX pool seeded (poolToken + poolQuote) + LP burned,
        remaining supply handed to `distribution`, optional creator first buy.
```

Winners' allocation is the non-pool share of supply: launch with
`distribution.target = EXPLICIT` and a strategy that hands tokens to the
winners (the official shared `AllocationStrategy`, or the future SealedFlap
Launcher itself acting as strategy like the official `MintLauncher` example),
or `target = VAULT` if a Pool Launch Vault should hold the reserve.

## Verified against official Flap sources

Checked 2026-12-16 against the sources listed at the bottom.

- **Pool Launch Portal address**: `0x000042108465206185A077Edc3F3fd2b49060000`
  on both BNB Chain and BNB Chain Testnet. It is a different contract from the
  bonding-curve Portal — never mix them. Verified live on testnet: the address
  has code, and `SALT_LOCK_FEE()` answers (0.005 BNB on testnet at check time;
  docs quote 0.01 BNB on BNB Chain — always read it on-chain, never hardcode).
- **Launcher model**: a Launcher is created only through
  `Portal.newLauncher(launcherFactory, data)`; the Portal checks the factory
  is enabled (mainnet), calls `launcherFactory.newLauncher{value}(creator,
  data)`, records `launcher → launcherFactory`, reads the Launcher's
  `description()` JSON (spec v1) and emits `FlapNewLauncherCreated`. The
  Launcher holds the whole raise mechanism; the Portal never reads it.
- **Launch call**: the Launcher calls
  `launchTaxTokenV2(CreateTaxTokenParams, Distribution, CreatorBuyParams)`
  exactly once (second launch reverts `LauncherAlreadyLaunched`). One
  transaction creates the tax token, seeds the V2 pool with `poolToken` +
  `poolQuote`, burns the LP, distributes `totalSupply - poolToken`, then runs
  the optional creator buy. Native quote requires
  `msg.value == poolQuote + creatorBuyQuote` exactly
  (`IncorrectNativeValue` otherwise); the `(kind, quoteToken)` pair must be
  enabled by Flap (`LaunchQuotePairNotEnabled`, check `launchQuoteConfig`).
- **Parameter structs** (`CreateTaxTokenParams`, `FeeConfig`/`FeeSlotType`,
  `Distribution`/`DistributionTarget`, `CreatorBuyParams`) are transcribed
  field-for-field into `contracts/FlapPoolLaunchAdapter.sol` from the docs
  parameter table and the official example repo (`src/flap/IPortal.sol`,
  `src/flap/Distribution.sol`). Fee slots: at most 4, active bps sum to
  exactly 10000, `MARKETING` and `VAULT` are mutually exclusive. Tax rates
  ≤ 1000 bps per side, `antiSniperMode` must be 0, total supply 100 to 10^15
  tokens. A leftover above 1 token in distribution reverts
  `ExcessiveRemainder`.
- **Salt**: the predicted token address must end in `7777`; the salt is mined
  off-chain. `lockSalt(salt, 0)` reserves it, records `msg.sender` as locker,
  and only the locker may launch with it — so the lock must come from the
  launching contract (the adapter's `lockSalt()` does this). The creator
  extension (`extensionID`/`extensionData`, showing the human creator instead
  of the Launcher contract) is only accepted from a recorded Launcher, so the
  adapter passes `bytes32(0)` / `0x`.
- **Liquidity floors**: creation floor = $750 × multiplier × totalSupply /
  poolToken in quote USD value; graduation floor is double ($1,500 × …).
  Below the creation floor the launch reverts `LaunchLiquidityTooLow`. The
  per-factory multiplier (≤ 10000 bps) is agreed during Flap's audit. Practical
  consequence: auction proceeds (`poolQuote`) must clear the floor for the
  chosen pool share — e.g. at 50% of supply in the pool, proceeds must be
  worth ≥ $1,500 to launch at all (multiplier 1).
- **Beta access (mainnet)**: Pool Launch is in beta. On BNB Chain, token
  creation is paused for everyone except Launchers of a Launcher Factory that
  Flap has audited and enabled on the Portal (`LauncherFactoryNotEnabled` /
  `CreationPaused` otherwise). Flap only enables factories built on
  `LauncherFactoryBase` (Portal-only `newLauncher`, `factorySpecVersion()`
  returns `"lf-v1"`, `launcherDataSchema()` matching the decoded `data`,
  Guardian-only beacon upgrades); Launchers build on `LauncherBase`
  (`description()` JSON, `_launchOnHub`). A Vault Factory, if used, is audited
  separately (`factorySpecVersion()` `"pl-v1"`). On BSC Testnet, Launcher
  creation from schema can be tested before a factory is enabled.

## What this repo has today

- `SealedFlapAuction` + `SealedFlapFactory` live on BNB Chain Testnet
  (factory `0x907D34E7B5747847a529fc55717b857099caB8dA`, sample auction
  `0x98f8574603F99BB4bFf0095250731F4b93915BF1`), with a wallet mode in
  `index.html` for create / commit / reveal / finalize / refund.
- `contracts/FlapPoolLaunchAdapter.sol`: compiles clean against the official
  Portal ABI. It can create an auction with itself as beneficiary, pull the
  proceeds after finalize, lock a mined salt, and forward exactly
  `poolQuote + creatorBuyQuote` into `Portal.launchTaxTokenV2`. Leftover
  proceeds can only be swept after a successful launch.

## Not done yet / not verified — do not overclaim

- The adapter is **not deployed** and **not a recorded Flap Launcher**: it was
  not created via `Portal.newLauncher`, does not inherit `LauncherBase`, and
  has no `description()` / `launcherDataSchema()`. A mainnet
  `launchTaxTokenV2` from it is expected to revert under the beta creation
  pause. It is a testnet bridge proving the proceeds path with the real ABI.
- No end-to-end testnet Pool Launch has been executed from this repo yet (that
  needs a mined 7777 salt, token metadata CID via the Flap IPFS Gateway,
  proceeds above the creation floor, and testnet BNB). No fork test against
  the live Portal either — the official examples ship fork tests; ours should
  too before audit.
- Salt mining (finding a salt whose predicted token address ends in 7777) is
  not implemented here; neither is metadata upload.
- Winner token claims after launch (distribution strategy paying each winner
  their slot share) are designed above but not implemented; today winners hold
  an auction result, not tokens.
- `launchQuoteConfig` / floor preview values for a concrete launch have not
  been read live; check them before choosing `poolQuote`/`poolToken`.

## Mainnet activation checklist

1. Rebuild the adapter as a proper Launcher pair: `SealedFlapLauncher`
   (on `LauncherBase`, sealed-bid raise inside, `description()` JSON v1,
   creator extension, winner claims via `initializeDistribution`) +
   `SealedFlapLauncherFactory` (on `LauncherFactoryBase`, beacon proxies,
   `launcherDataSchema()`), copying `src/flap/` from the official example repo
   unmodified, as Flap requires.
2. Fork tests against the live Portal on BNB Chain + testnet, end to end:
   `newLauncher` → commits → reveals → finalize → `launchTaxTokenV2` → claims.
3. Contact the Flap team, submit the factory (and Vault Factory if any) for
   audit, fix findings over the review rounds, agree the floor multiplier.
4. Flap enables the factory on the Pool Launch Portal (and registers a custom
   UI / Mini App artifact if we provide one; otherwise the default creation
   form is built from `launcherDataSchema()`).
5. Launch: creator creates a Launcher through the Portal, bidders seal bids,
   proceeds seed the pool in the launch transaction. The factory is immutable —
   any change means a new factory and a new audit.

## Sources (official Flap)

- Build on the Pool Launch Protocol — https://docs.flap.sh/en/flap/v2/developers/pool-launch/build-on-pool-launch
- Basic Mechanism (Pool Launch) — https://docs.flap.sh/en/flap/v2/developers/pool-launch/basic-and-mechanism
- Deployed Contract Addresses — https://docs.flap.sh/en/flap/v2/developers/deployed-contract-addresses
- Official examples (interfaces, bases, MintLauncher/CrowdLauncher) — https://github.com/flap-sh/FlapPoolLaunchVaultExample
- MintLauncher reference — https://github.com/flap-sh/FlapPoolLaunchVaultExample/blob/main/src/launcher/MintLauncher.sol
