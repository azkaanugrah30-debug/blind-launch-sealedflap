// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title Blind Launch by SealedFlap
/// @notice Confidential (sealed-bid) uniform-price auction for a token launch
///         allocation, designed to sit in front of a Flap Pool Launch.
/// @dev Privacy model: during the commit phase only a hash of each bid is
///      public. Wallet addresses and the uniform deposit are visible on-chain;
///      the bid amount itself stays sealed until the reveal phase. This stops
///      copy-bidding, whale signalling and last-second sniping during a launch.
contract SealedFlapAuction {
    enum Phase { Commit, Reveal, Finalized }

    address public immutable beneficiary;
    uint256 public immutable slots;        // number of allocation slots sold
    uint256 public immutable reservePrice; // minimum clearing price per slot
    uint256 public immutable deposit;      // uniform deposit every bidder locks
    uint256 public immutable commitEnd;
    uint256 public immutable revealEnd;
    uint256 public constant MAX_BIDDERS = 64;
    uint256 public constant NON_REVEAL_PENALTY_BPS = 1000; // 10%

    struct Bid {
        bytes32 commitment;
        uint256 revealedBid;
        bool revealed;
        bool withdrawn;
        bool winner;
    }

    mapping(address => Bid) public bids;
    address[] public bidders;
    uint256 public clearingPrice;
    uint256 public winnerCount;
    bool public finalized;
    bool public proceedsWithdrawn;
    bool private locked;

    event Committed(address indexed bidder, bytes32 commitment);
    event Revealed(address indexed bidder, uint256 bid);
    event Finalized(uint256 clearingPrice, uint256 winners);
    event Refunded(address indexed bidder, uint256 amount, bool winner);
    event ProceedsWithdrawn(address indexed beneficiary, uint256 amount);

    modifier nonReentrant() {
        require(!locked, "reentrancy");
        locked = true;
        _;
        locked = false;
    }

    constructor(
        address _beneficiary,
        uint256 _slots,
        uint256 _reservePrice,
        uint256 _deposit,
        uint256 commitDuration,
        uint256 revealDuration
    ) {
        require(_beneficiary != address(0), "beneficiary");
        require(_slots > 0 && _slots <= MAX_BIDDERS, "slots");
        require(_deposit >= _reservePrice && _reservePrice > 0, "price");
        require(commitDuration > 0 && revealDuration > 0, "duration");
        beneficiary = _beneficiary;
        slots = _slots;
        reservePrice = _reservePrice;
        deposit = _deposit;
        commitEnd = block.timestamp + commitDuration;
        revealEnd = commitEnd + revealDuration;
    }

    function phase() public view returns (Phase) {
        if (finalized) return Phase.Finalized;
        if (block.timestamp < commitEnd) return Phase.Commit;
        return Phase.Reveal;
    }

    /// @notice Seal a bid. commitment = keccak256(abi.encode(msg.sender, bid, salt))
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
        b.revealed = true;
        b.revealedBid = bid;
        emit Revealed(msg.sender, bid);
    }

    /// @notice Compute uniform clearing price: the lowest winning bid
    ///         (or the reserve price when fewer bids than slots).
    function finalize() external {
        require(block.timestamp >= revealEnd, "reveal open");
        require(!finalized, "already finalized");
        finalized = true;

        // Collect valid revealed bids (bounded by MAX_BIDDERS).
        address[] memory valid = new address[](bidders.length);
        uint256 n = 0;
        for (uint256 i = 0; i < bidders.length; i++) {
            if (bids[bidders[i]].revealed) valid[n++] = bidders[i];
        }
        // Insertion sort descending by bid (n <= 64).
        for (uint256 i = 1; i < n; i++) {
            address key = valid[i];
            uint256 j = i;
            while (j > 0 && bids[valid[j - 1]].revealedBid < bids[key].revealedBid) {
                valid[j] = valid[j - 1];
                j--;
            }
            valid[j] = key;
        }
        uint256 w = n < slots ? n : slots;
        winnerCount = w;
        clearingPrice = w == 0 ? 0 : (n > slots ? bids[valid[w - 1]].revealedBid : reservePrice);
        if (clearingPrice < reservePrice && w > 0) clearingPrice = reservePrice;
        for (uint256 i = 0; i < w; i++) bids[valid[i]].winner = true;
        emit Finalized(clearingPrice, w);
    }

    /// @notice Pull-payment refund. Winners get deposit - clearingPrice,
    ///         revealed losers get the full deposit, non-revealers pay a
    ///         10% penalty (anti-griefing) to the beneficiary.
    function withdrawRefund() external nonReentrant {
        require(finalized, "not finalized");
        Bid storage b = bids[msg.sender];
        require(b.commitment != bytes32(0), "no bid");
        require(!b.withdrawn, "already withdrawn");
        b.withdrawn = true;
        uint256 amount;
        if (b.winner) amount = deposit - clearingPrice;
        else if (b.revealed) amount = deposit;
        else amount = deposit - (deposit * NON_REVEAL_PENALTY_BPS) / 10000;
        emit Refunded(msg.sender, amount, b.winner);
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "transfer failed");
    }

    function withdrawProceeds() external nonReentrant {
        require(finalized, "not finalized");
        require(msg.sender == beneficiary, "only beneficiary");
        uint256 penalties = 0;
        for (uint256 i = 0; i < bidders.length; i++) {
            Bid storage b = bids[bidders[i]];
            if (!b.revealed) penalties += (deposit * NON_REVEAL_PENALTY_BPS) / 10000;
        }
        uint256 amount = clearingPrice * winnerCount + penalties;
        require(!proceedsWithdrawn, "proceeds taken");
        require(amount > 0 && address(this).balance >= amount, "nothing to withdraw");
        proceedsWithdrawn = true;
        emit ProceedsWithdrawn(beneficiary, amount);
        (bool ok, ) = beneficiary.call{value: amount}("");
        require(ok, "transfer failed");
    }

    function bidderCount() external view returns (uint256) {
        return bidders.length;
    }
}

contract SealedFlapFactory {
    event AuctionCreated(address indexed auction, address indexed beneficiary, uint256 slots);

    function createAuction(
        uint256 slots,
        uint256 reservePrice,
        uint256 deposit,
        uint256 commitDuration,
        uint256 revealDuration
    ) external returns (address auction) {
        SealedFlapAuction a = new SealedFlapAuction(
            msg.sender, slots, reservePrice, deposit, commitDuration, revealDuration
        );
        auction = address(a);
        emit AuctionCreated(auction, msg.sender, slots);
    }
}
