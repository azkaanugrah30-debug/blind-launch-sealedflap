// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title FlapPoolLaunchAdapter — Blind Launch by SealedFlap
/// @notice Holds the proceeds of one SealedFlapAuction and forwards them into a
///         Flap Pool Launch through the official Pool Launch Portal
///         (0x000042108465206185A077Edc3F3fd2b49060000, same address on BNB
///         Chain and BNB Chain Testnet, per Flap's deployed-addresses docs).
///
/// @dev HONEST SCOPE — read before deploying:
///      The Portal types and entry points below are transcribed from Flap's
///      official Pool Launch developer docs ("Build on the Pool Launch
///      Protocol", docs.flap.sh) and the official example repo
///      (github.com/flap-sh/FlapPoolLaunchVaultExample, src/flap/IPortal.sol +
///      Distribution.sol). Nothing here is invented ABI.
///
///      However, this adapter is NOT yet a recorded Flap "Launcher". The
///      official flow is: Portal.newLauncher(launcherFactory, data) creates a
///      Launcher from a factory built on LauncherFactoryBase; that Launcher
///      raises funds and calls launchTaxTokenV2 itself, exactly once. On BNB
///      Chain mainnet (Pool Launch is in beta) token creation is paused for
///      everyone except Launchers of a factory Flap has audited and enabled,
///      so a mainnet launch sent from this standalone adapter is expected to
///      revert (CreationPaused) until SealedFlap ships as an audited,
///      Flap-enabled LauncherFactory + Launcher pair. This adapter is the
///      testnet / pre-audit bridge: it proves the proceeds path
///      auction -> adapter -> Portal.launchTaxTokenV2 with the real ABI.
///      See docs/FLAP-INTEGRATION.md for the full activation checklist.
///
///      Proceeds flow:
///        1. creator deploys this adapter, then createAuction() makes the
///           adapter the auction beneficiary (factory sets beneficiary =
///           msg.sender), OR the creator forwards proceeds here manually.
///        2. Bidders commit / reveal on the auction; anyone finalizes.
///        3. pullProceeds() calls auction.withdrawProceeds() (only the
///           beneficiary — this adapter — may), landing clearing-price
///           proceeds + non-reveal penalties here.
///        4. lockSalt() optionally reserves the mined token salt (token
///           address must end in 7777) from this contract, as Flap requires
///           locker == launcher at launch time.
///        5. launch() calls Portal.launchTaxTokenV2 with exactly
///           poolQuote + creatorBuyQuote wei: one transaction creates the tax
///           token, seeds the DEX pool with poolToken + poolQuote, burns the
///           LP, hands the remaining supply to `distribution`, and runs the
///           optional creator first buy.

/// @dev Distribution types, transcribed from the official example repo's
///      src/flap/Distribution.sol as documented in "Build on the Pool Launch
///      Protocol" (target: 0 = NONE, 1 = EXPLICIT strategy, 2 = VAULT).
enum DistributionTarget {
    NONE,
    EXPLICIT,
    VAULT
}

struct Distribution {
    DistributionTarget target;
    address strategy; // EXPLICIT only
    uint128 amount; // totalSupply - poolToken
    bytes configData; // passed to the strategy
}

/// @dev Minimal official Pool Launch Portal surface used by this adapter.
///      Struct field order/types follow IPortalTypes in the official example
///      repo and the parameter table in the docs; do not reorder — the ABI
///      selector depends on it.
interface IFlapPoolLaunchPortal {
    enum FeeSlotType {
        NONE,
        DEFLATION,
        LP_BPS,
        MARKETING,
        VAULT,
        DIVIDEND
    }

    struct FeeConfig {
        FeeSlotType feeType;
        uint16 bps;
        bytes configData;
    }

    struct CreateTaxTokenParams {
        string name;
        string symbol;
        string meta; // metadata CID (Flap IPFS Gateway)
        uint256 totalSupply; // 100 to 10^15 tokens (18 decimals)
        bytes32 salt; // predicted token address must end in 7777
        address quoteToken; // address(0) = native BNB
        uint8 dexId; // 0
        uint256 poolQuote; // quote put into the pool (> 0)
        uint256 poolToken; // tokens put into the pool (> 0, <= totalSupply)
        uint16 buyTaxRate; // bps, at most 1000
        uint16 sellTaxRate; // bps, at most 1000
        uint32 taxDuration; // seconds
        uint32 antiFarmerDuration; // seconds
        FeeConfig[] feeConfigs; // active bps must sum to exactly 10000
        uint8 antiSniperMode; // must be 0
        uint32 exemptWindow; // pass 0
        address[] exemptAddrs; // pass []
        uint256 creatorBuyQuote; // quote for the creator's first buy, 0 = none
        bytes32 extensionID; // bytes32(0) here: the creator extension is only
        // accepted from a recorded Launcher, which this adapter is not (yet)
        bytes extensionData; // 0x
        address commissionReceiver; // address(0) = no commission
    }

    struct CreatorBuyParams {
        uint256 minOutputAmount;
        bytes permitData;
    }

    /// @notice Official entry point a Launcher calls once its raise is done.
    /// @dev Native quote: msg.value must equal poolQuote + creatorBuyQuote
    ///      exactly, otherwise the Portal reverts IncorrectNativeValue.
    function launchTaxTokenV2(
        CreateTaxTokenParams calldata p,
        Distribution calldata distribution,
        CreatorBuyParams calldata creatorBuy
    ) external payable returns (address token, address pool);

    /// @notice Official Launcher creation path (used by the future audited
    ///         SealedFlap LauncherFactory; declared here so the integration
    ///         surface is complete and checkable against the docs).
    function newLauncher(address launcherFactory, bytes calldata data)
        external
        payable
        returns (address launcher);

    /// @notice Reserve a mined salt. kind 0 = DIRECT_V2_POOL_TAX.
    ///         msg.value must equal SALT_LOCK_FEE() (read it on-chain; the
    ///         docs quote 0.01 BNB on BNB Chain, testnet differs).
    function lockSalt(bytes32 salt, uint8 kind) external payable;

    function SALT_LOCK_FEE() external view returns (uint256);
}

/// @dev Our own contracts (contracts/SealedFlapAuction.sol) — known ABI.
interface ISealedFlapFactory {
    function createAuction(
        uint256 slots,
        uint256 reservePrice,
        uint256 deposit,
        uint256 commitDuration,
        uint256 revealDuration
    ) external returns (address auction);
}

interface ISealedFlapAuction {
    function withdrawProceeds() external;
    function finalized() external view returns (bool);
    function beneficiary() external view returns (address);
}

contract FlapPoolLaunchAdapter {
    /// @notice Flap Pool Launch Portal — same address on BNB Chain (56) and
    ///         BNB Chain Testnet (97) per Flap's deployed-addresses docs.
    ///         NOT the bonding-curve Portal; do not mix them.
    address public constant PORTAL = 0x000042108465206185A077Edc3F3fd2b49060000;

    address public immutable creator;
    address public auction; // the SealedFlapAuction whose proceeds fund the launch
    bool public launched;
    address public token;
    address public pool;
    bool private locked;

    event AuctionLinked(address indexed auction);
    event ProceedsReceived(address indexed from, uint256 amount);
    event ProceedsPulled(address indexed auction, uint256 amount);
    event SaltLocked(bytes32 salt, uint256 fee);
    event Launched(address indexed token, address indexed pool, uint256 poolQuote, uint256 poolToken);
    event LeftoverSwept(address indexed to, uint256 amount);

    modifier onlyCreator() {
        require(msg.sender == creator, "only creator");
        _;
    }

    modifier nonReentrant() {
        require(!locked, "reentrancy");
        locked = true;
        _;
        locked = false;
    }

    constructor() {
        creator = msg.sender;
    }

    /// @notice Auction proceeds (and any manual top-up) land here.
    receive() external payable {
        emit ProceedsReceived(msg.sender, msg.value);
    }

    /// @notice Create the sealed-bid auction with this adapter as beneficiary,
    ///         so withdrawProceeds() pays the launch, not a personal wallet.
    /// @dev One adapter funds one launch (a Flap Launcher launches once), so
    ///      the auction can only be linked once.
    function createAuction(
        address factory,
        uint256 slots,
        uint256 reservePrice,
        uint256 deposit,
        uint256 commitDuration,
        uint256 revealDuration
    ) external onlyCreator returns (address auction_) {
        require(auction == address(0), "auction already linked");
        require(factory != address(0), "factory");
        auction_ = ISealedFlapFactory(factory).createAuction(
            slots, reservePrice, deposit, commitDuration, revealDuration
        );
        auction = auction_;
        emit AuctionLinked(auction_);
    }

    /// @notice Link an existing auction whose beneficiary is this adapter
    ///         (e.g. created in a separate step). Verified on-chain.
    function linkAuction(address auction_) external onlyCreator {
        require(auction == address(0), "auction already linked");
        require(auction_ != address(0), "auction");
        require(ISealedFlapAuction(auction_).beneficiary() == address(this), "adapter not beneficiary");
        auction = auction_;
        emit AuctionLinked(auction_);
    }

    /// @notice Pull clearing-price proceeds + non-reveal penalties from the
    ///         finalized auction into this adapter. Callable by anyone: the
    ///         auction only ever pays its beneficiary (this contract).
    function pullProceeds() external nonReentrant returns (uint256 amount) {
        require(auction != address(0), "no auction");
        uint256 before = address(this).balance;
        ISealedFlapAuction(auction).withdrawProceeds();
        amount = address(this).balance - before;
        emit ProceedsPulled(auction, amount);
    }

    /// @notice Reserve the mined launch salt from this contract. Flap records
    ///         msg.sender as the locker and only the locker may launch with a
    ///         locked salt, so the lock must come from the launching contract.
    /// @dev The salt must be mined off-chain so the predicted token address
    ///      ends in 7777; the Portal rejects any other salt. Fee is read from
    ///      the Portal, never hardcoded.
    function lockSalt(bytes32 salt) external payable onlyCreator {
        uint256 fee = IFlapPoolLaunchPortal(PORTAL).SALT_LOCK_FEE();
        require(msg.value == fee, "exact salt lock fee");
        IFlapPoolLaunchPortal(PORTAL).lockSalt{value: fee}(salt, 0);
        emit SaltLocked(salt, fee);
    }

    /// @notice Forward the auction proceeds into a Flap Pool Launch.
    /// @dev Native-BNB quote only, because auction proceeds are BNB. Sends
    ///      exactly poolQuote + creatorBuyQuote, as the Portal requires.
    ///      One-shot: a second launch reverts here (and LauncherAlreadyLaunched
    ///      on the Portal for recorded Launchers).
    ///      Mainnet caveat: until a SealedFlap LauncherFactory is audited and
    ///      enabled by Flap, the Portal's creation pause is expected to reject
    ///      this call on BNB Chain mainnet. Testnet first. See
    ///      docs/FLAP-INTEGRATION.md.
    function launch(
        IFlapPoolLaunchPortal.CreateTaxTokenParams calldata p,
        Distribution calldata distribution,
        IFlapPoolLaunchPortal.CreatorBuyParams calldata creatorBuy
    ) external onlyCreator nonReentrant returns (address token_, address pool_) {
        require(!launched, "already launched");
        require(p.quoteToken == address(0), "native quote only");
        require(p.poolQuote > 0, "poolQuote");
        uint256 value = p.poolQuote + p.creatorBuyQuote;
        require(address(this).balance >= value, "insufficient proceeds");
        launched = true;
        (token_, pool_) = IFlapPoolLaunchPortal(PORTAL).launchTaxTokenV2{value: value}(
            p, distribution, creatorBuy
        );
        token = token_;
        pool = pool_;
        emit Launched(token_, pool_, p.poolQuote, p.poolToken);
    }

    /// @notice After a successful launch, sweep any leftover proceeds (e.g.
    ///         non-reveal penalties above poolQuote) back to the creator.
    /// @dev Deliberately unavailable before launch: while the launch is
    ///      pending, the proceeds can only go into the pool. If a launch
    ///      parameter set reverts (creation floor, salt, fee config), retry
    ///      launch() with corrected parameters instead.
    function sweepLeftover(address to) external onlyCreator nonReentrant {
        require(launched, "not launched");
        require(to != address(0), "to");
        uint256 amount = address(this).balance;
        require(amount > 0, "nothing to sweep");
        emit LeftoverSwept(to, amount);
        (bool ok, ) = to.call{value: amount}("");
        require(ok, "transfer failed");
    }
}
