// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title SealedLauncher + SealedLauncherFactory — Blind Launch by SealedFlap
/// @notice Flap Pool Launch "Launcher" pair: a sealed-bid, uniform-price
///         commit-reveal auction that raises the initial liquidity, then
///         launches the token through the official Pool Launch Portal.
/// @dev Interface shapes follow Flap's official Pool Launch docs
///      (docs.flap.sh/en/flap/v2/developers/pool-launch/build-on-pool-launch)
///      and example repo (github.com/flap-sh/FlapPoolLaunchVaultExample):
///      - Factory: Portal-only newLauncher(creator, data), factorySpecVersion
///        "lf-v1", launcherDataSchema() matching the decoded data layout.
///      - Launcher: description() returns the v1 JSON spec; the Launcher
///        calls Portal.launchTaxTokenV2 exactly once with exactly
///        poolQuote + creatorBuyQuote wei (native quote).
///      - Distribution: EXPLICIT strategy = this Launcher; winners claim
///        their slot share via claimTokens() after launch.
///      Privacy scope (honest): bid AMOUNTS are sealed (hash only) during
///      commit; wallet addresses and the uniform deposit are public.
///      This is bid confidentiality, NOT anonymity, and not ZK/shielded.
///      finalize() is permissionless after revealEnd, so a keeper / Flap
///      Trigger callback can close the auction without trusting the creator
///      (Trigger wiring itself is not claimed as integrated).
///      Known deviation vs Flap's recommended bases: this pair does not
///      inherit LauncherBase/LauncherFactoryBase and is not beacon-
///      upgradeable, so upgradeVaultImplementation reverts (immutable).
///      Mainnet enabling still requires Flap audit/activation; the demo
///      target is BNB Chain Testnet (chain 97), where factories can be
///      tested before enabling.

enum DistributionTarget { NONE, EXPLICIT, VAULT }

struct Distribution {
    DistributionTarget target;
    address strategy;
    uint128 amount;
    bytes configData;
}

interface IFlapPoolLaunchPortal {
    enum FeeSlotType { NONE, DEFLATION, LP_BPS, MARKETING, VAULT, DIVIDEND }
    struct FeeConfig { FeeSlotType feeType; uint16 bps; bytes configData; }
    struct CreateTaxTokenParams {
        string name; string symbol; string meta;
        uint256 totalSupply; bytes32 salt; address quoteToken; uint8 dexId;
        uint256 poolQuote; uint256 poolToken;
        uint16 buyTaxRate; uint16 sellTaxRate;
        uint32 taxDuration; uint32 antiFarmerDuration;
        FeeConfig[] feeConfigs;
        uint8 antiSniperMode; uint32 exemptWindow; address[] exemptAddrs;
        uint256 creatorBuyQuote; bytes32 extensionID; bytes extensionData;
        address commissionReceiver;
    }
    struct CreatorBuyParams { uint256 minOutputAmount; bytes permitData; }
    function launchTaxTokenV2(CreateTaxTokenParams calldata p, Distribution calldata distribution, CreatorBuyParams calldata creatorBuy)
        external payable returns (address token, address pool);
    function newLauncher(address launcherFactory, bytes calldata data) external payable returns (address launcher);
    function lockSalt(bytes32 salt, uint256 duration) external payable;
    function SALT_LOCK_FEE() external view returns (uint256);
}

interface IERC20Minimal {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

struct FieldDescriptor { string name; string fieldType; string description; uint8 decimals; }
struct LauncherDataSchema { string description; FieldDescriptor[] fields; bool isArray; }

/// @notice Creation config; field order MUST match launcherDataSchema().
struct SealedConfig {
    string name;          // token name
    string symbol;        // token symbol
    string meta;          // token metadata CID (Flap IPFS Gateway)
    uint256 slots;        // allocation slots sold
    uint256 reservePrice; // wei, minimum clearing price per slot
    uint256 deposit;      // wei, uniform deposit every bidder locks
    uint256 commitEnd;    // unix seconds
    uint256 revealEnd;    // unix seconds
}

contract SealedLauncher {
    address public constant PORTAL = 0x000042108465206185A077Edc3F3fd2b49060000;
    uint256 public constant MAX_BIDDERS = 64;
    uint256 public constant NON_REVEAL_PENALTY_BPS = 1000; // 10%

    address public immutable creator;
    string public tokenName;
    string public tokenSymbol;
    string public meta;
    uint256 public immutable slots;
    uint256 public immutable reservePrice;
    uint256 public immutable deposit;
    uint256 public immutable commitEnd;
    uint256 public immutable revealEnd;

    struct Bid { bytes32 commitment; uint256 revealedBid; bool revealed; bool withdrawn; bool winner; bool claimed; }
    mapping(address => Bid) public bids;
    address[] public bidders;
    uint256 public clearingPrice;
    uint256 public winnerCount;
    bool public finalized;
    bool public launched;
    address public launchedToken;
    address public pool;
    uint256 public reserveAmount; // tokens received via initializeDistribution
    bool public distributionInitialized;
    bool private locked;

    event Committed(address indexed bidder, bytes32 commitment);
    event Revealed(address indexed bidder, uint256 bid);
    event Finalized(uint256 clearingPrice, uint256 winners);
    event Refunded(address indexed bidder, uint256 amount, bool winner);
    event Launched(address indexed token, address pool, uint256 poolQuote);
    event TokensClaimed(address indexed winner, uint256 amount);

    modifier nonReentrant() { require(!locked, "reentrancy"); locked = true; _; locked = false; }

    constructor(address _creator, SealedConfig memory c) {
        require(_creator != address(0), "creator");
        require(c.slots > 0 && c.slots <= MAX_BIDDERS, "slots");
        require(c.deposit >= c.reservePrice && c.reservePrice > 0, "price");
        require(c.commitEnd > block.timestamp && c.revealEnd > c.commitEnd, "times");
        creator = _creator;
        tokenName = c.name; tokenSymbol = c.symbol; meta = c.meta;
        slots = c.slots; reservePrice = c.reservePrice; deposit = c.deposit;
        commitEnd = c.commitEnd; revealEnd = c.revealEnd;
    }

    receive() external payable {}

    // ---- Flap Launcher description (v1 JSON spec) ----
    function description() external view returns (string memory) {
        return string(abi.encodePacked(
            '{"v":1,"name":"', _escape(tokenName), '","symbol":"', _escape(tokenSymbol),
            '","quoteToken":"0x0000000000000000000000000000000000000000","targetRaise":"',
            _u2s(reservePrice * slots), '","poolTokenRatio":"500000000000000000"',
            ',"titleZh":"Blind Launch sealed-bid auction","titleEn":"Blind Launch sealed-bid auction"',
            ',"summaryZh":"Sealed bids, one uniform clearing price, then a Flap Pool Launch."',
            ',"summaryEn":"Bidders seal bids as hashes with a uniform deposit. After reveal, winners pay one uniform clearing price and proceeds seed the Flap Pool Launch pool."}'
        ));
    }

    function _escape(string memory s) internal pure returns (string memory) {
        bytes memory b = bytes(s);
        bytes memory out = new bytes(b.length * 2);
        uint256 j = 0;
        for (uint256 i = 0; i < b.length; i++) {
            if (b[i] == '"' || b[i] == "\\") out[j++] = "\\";
            out[j++] = b[i];
        }
        assembly { mstore(out, j) }
        return string(out);
    }

    function _u2s(uint256 v) internal pure returns (string memory) {
        if (v == 0) return "0";
        uint256 n = v; uint256 len = 0;
        while (n > 0) { len++; n /= 10; }
        bytes memory b = new bytes(len);
        while (v > 0) { b[--len] = bytes1(uint8(48 + (v % 10))); v /= 10; }
        return string(b);
    }

    // ---- Auction ----
    /// @notice Seal a bid: commitment = keccak256(abi.encode(msg.sender, bid, salt))
    function commit(bytes32 commitment) external payable {
        require(block.timestamp < commitEnd, "commit closed");
        require(msg.value == deposit, "uniform deposit required");
        require(commitment != bytes32(0), "empty commitment");
        require(bids[msg.sender].commitment == bytes32(0), "already committed");
        require(bidders.length < MAX_BIDDERS, "auction full");
        bids[msg.sender].commitment = commitment;
        bidders.push(msg.sender);
        emit Committed(msg.sender, commitment);
    }

    function reveal(uint256 bid, bytes32 salt) external {
        require(block.timestamp >= commitEnd && block.timestamp < revealEnd, "reveal closed");
        Bid storage b = bids[msg.sender];
        require(b.commitment != bytes32(0), "no commitment");
        require(!b.revealed, "already revealed");
        require(bid >= reservePrice && bid <= deposit, "bid out of range");
        require(keccak256(abi.encode(msg.sender, bid, salt)) == b.commitment, "hash mismatch");
        b.revealed = true; b.revealedBid = bid;
        emit Revealed(msg.sender, bid);
    }

    /// @notice Permissionless after revealEnd (keeper/Trigger-friendly).
    function finalize() external {
        require(block.timestamp >= revealEnd, "reveal open");
        require(!finalized, "already finalized");
        finalized = true;
        address[] memory valid = new address[](bidders.length);
        uint256 n = 0;
        for (uint256 i = 0; i < bidders.length; i++) if (bids[bidders[i]].revealed) valid[n++] = bidders[i];
        for (uint256 i = 1; i < n; i++) {
            address key = valid[i]; uint256 j = i;
            while (j > 0 && bids[valid[j - 1]].revealedBid < bids[key].revealedBid) { valid[j] = valid[j - 1]; j--; }
            valid[j] = key;
        }
        uint256 w = n < slots ? n : slots;
        winnerCount = w;
        clearingPrice = w == 0 ? 0 : (n > slots ? bids[valid[w - 1]].revealedBid : reservePrice);
        if (w > 0 && clearingPrice < reservePrice) clearingPrice = reservePrice;
        for (uint256 i = 0; i < w; i++) bids[valid[i]].winner = true;
        emit Finalized(clearingPrice, w);
    }

    function withdrawRefund() external nonReentrant {
        require(finalized, "not finalized");
        Bid storage b = bids[msg.sender];
        require(b.commitment != bytes32(0), "no bid");
        require(!b.withdrawn, "already withdrawn");
        b.withdrawn = true;
        uint256 amount = b.winner ? deposit - clearingPrice
            : b.revealed ? deposit
            : deposit - (deposit * NON_REVEAL_PENALTY_BPS) / 10000;
        emit Refunded(msg.sender, amount, b.winner);
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "transfer failed");
    }

    function proceeds() public view returns (uint256) {
        uint256 penalties = 0;
        for (uint256 i = 0; i < bidders.length; i++)
            if (!bids[bidders[i]].revealed) penalties += (deposit * NON_REVEAL_PENALTY_BPS) / 10000;
        return clearingPrice * winnerCount + penalties;
    }

    // ---- Flap Pool Launch ----
    /// @notice Creator launches once after finalize; proceeds seed the pool.
    /// @dev poolQuote must be <= proceeds() and clear Flap's creation floor
    ///      on-chain; salt must predict a token address ending in 7777
    ///      (mine off-chain; optionally lockSalt() first from this contract).
    function launch(bytes32 salt, uint256 totalSupply, uint256 poolToken, uint256 poolQuote) external nonReentrant {
        require(msg.sender == creator, "only creator");
        require(finalized && winnerCount > 0, "no winners");
        require(!launched, "already launched");
        require(poolQuote > 0 && poolQuote <= proceeds(), "poolQuote");
        require(poolToken > 0 && poolToken < totalSupply, "poolToken");
        launched = true;
        IFlapPoolLaunchPortal.FeeConfig[] memory fees = new IFlapPoolLaunchPortal.FeeConfig[](1);
        fees[0] = IFlapPoolLaunchPortal.FeeConfig(IFlapPoolLaunchPortal.FeeSlotType.DEFLATION, 10000, "");
        IFlapPoolLaunchPortal.CreateTaxTokenParams memory p = IFlapPoolLaunchPortal.CreateTaxTokenParams({
            name: tokenName, symbol: tokenSymbol, meta: meta,
            totalSupply: totalSupply, salt: salt, quoteToken: address(0), dexId: 0,
            poolQuote: poolQuote, poolToken: poolToken,
            buyTaxRate: 0, sellTaxRate: 0, taxDuration: 0, antiFarmerDuration: 0,
            feeConfigs: fees, antiSniperMode: 0, exemptWindow: 0,
            exemptAddrs: new address[](0), creatorBuyQuote: 0,
            extensionID: bytes32(0), extensionData: "", commissionReceiver: address(0)
        });
        Distribution memory d = Distribution(DistributionTarget.EXPLICIT, address(this),
            uint128(totalSupply - poolToken), "");
        (address token, address pool_) = IFlapPoolLaunchPortal(PORTAL).launchTaxTokenV2{value: poolQuote}(
            p, d, IFlapPoolLaunchPortal.CreatorBuyParams(0, ""));
        launchedToken = token; pool = pool_;
        emit Launched(token, pool_, poolQuote);
    }

    function lockSalt(bytes32 salt) external payable {
        require(msg.sender == creator, "only creator");
        IFlapPoolLaunchPortal(PORTAL).lockSalt{value: msg.value}(salt, 0);
    }

    /// @notice IStrategy: Portal hands the non-pool supply to this Launcher.
    function initializeDistribution(address token, uint256 amount, bytes calldata, bytes32) external {
        require(msg.sender == PORTAL, "only portal");
        require(!distributionInitialized, "once");
        distributionInitialized = true;
        reserveAmount = amount;
        require(IERC20Minimal(token).transferFrom(msg.sender, address(this), amount), "pull failed");
        emit FlapDistributionInitialized(token, amount);
    }
    event FlapDistributionInitialized(address token, uint256 amount);

    /// @notice Winners claim an equal slot share of the reserved supply.
    function claimTokens() external nonReentrant {
        require(launched && distributionInitialized, "not launched");
        Bid storage b = bids[msg.sender];
        require(b.winner && !b.claimed, "not winner / claimed");
        b.claimed = true;
        uint256 amount = reserveAmount / winnerCount;
        emit TokensClaimed(msg.sender, amount);
        require(IERC20Minimal(launchedToken).transfer(msg.sender, amount), "transfer failed");
    }

    // ---- UI reads (no-arg getters for Launcher UI snapshot) ----
    function bidderCount() external view returns (uint256) { return bidders.length; }
    function phase() external view returns (uint256) {
        if (finalized) return 2;
        return block.timestamp < commitEnd ? 0 : 1;
    }
}

contract SealedLauncherFactory {
    address public constant PORTAL = 0x000042108465206185A077Edc3F3fd2b49060000;
    event LauncherCreated(address indexed launcher, address indexed creator);

    function factorySpecVersion() external pure returns (string memory) { return "lf-v1"; }

    /// @notice Portal-only creation, per Flap Pool Launch spec.
    function newLauncher(address creator, bytes calldata data) external payable returns (address launcher) {
        require(msg.sender == PORTAL, "only portal");
        SealedConfig memory c = abi.decode(data, (SealedConfig));
        SealedLauncher l = new SealedLauncher(creator, c);
        launcher = address(l);
        emit LauncherCreated(launcher, creator);
    }

    /// @notice Immutable factory: no beacon upgrades (deviation, see header).
    function upgradeVaultImplementation(address) external pure {
        revert("immutable factory");
    }

    function launcherDataSchema() external pure returns (LauncherDataSchema memory schema) {
        schema.description = "Blind Launch sealed-bid auction: token details, allocation slots, reserve price, uniform deposit, commit/reveal deadlines.";
        schema.fields = new FieldDescriptor[](8);
        schema.fields[0] = FieldDescriptor("name", "string", "Token name", 0);
        schema.fields[1] = FieldDescriptor("symbol", "string", "Token symbol", 0);
        schema.fields[2] = FieldDescriptor("meta", "metadata", "Token details", 0);
        schema.fields[3] = FieldDescriptor("slots", "uint256", "Allocation slots", 0);
        schema.fields[4] = FieldDescriptor("reservePrice", "amount:BNB", "Reserve price per slot (BNB)", 18);
        schema.fields[5] = FieldDescriptor("deposit", "amount:BNB", "Uniform deposit (BNB)", 18);
        schema.fields[6] = FieldDescriptor("commitEnd", "time", "Commit phase ends", 0);
        schema.fields[7] = FieldDescriptor("revealEnd", "time", "Reveal phase ends", 0);
        schema.isArray = false;
    }
}
