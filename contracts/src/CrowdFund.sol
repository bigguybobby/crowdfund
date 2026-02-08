// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title CrowdFund — ETH crowdfunding with goal, deadline, refunds
contract CrowdFund {
    struct Campaign {
        address creator;
        uint256 goal;
        uint256 deadline;
        uint256 raised;
        bool claimed;
        bool cancelled;
        string title;
    }

    uint256 public campaignCount;
    mapping(uint256 => Campaign) public campaigns;
    mapping(uint256 => mapping(address => uint256)) public contributions;

    event Created(uint256 indexed id, address indexed creator, uint256 goal, uint256 deadline);
    event Contributed(uint256 indexed id, address indexed backer, uint256 amount);
    event Claimed(uint256 indexed id, address indexed creator, uint256 amount);
    event Refunded(uint256 indexed id, address indexed backer, uint256 amount);
    event Cancelled(uint256 indexed id);

    function create(string calldata _title, uint256 _goal, uint256 _duration) external returns (uint256 id) {
        require(bytes(_title).length > 0, "empty title");
        require(_goal > 0, "zero goal");
        require(_duration >= 1 hours, "too short");

        id = campaignCount++;
        campaigns[id] = Campaign({
            creator: msg.sender,
            goal: _goal,
            deadline: block.timestamp + _duration,
            raised: 0,
            claimed: false,
            cancelled: false,
            title: _title
        });

        emit Created(id, msg.sender, _goal, block.timestamp + _duration);
    }

    function contribute(uint256 _id) external payable {
        Campaign storage c = campaigns[_id];
        require(c.creator != address(0), "no campaign");
        require(!c.cancelled, "cancelled");
        require(block.timestamp < c.deadline, "ended");
        require(msg.value > 0, "zero value");

        contributions[_id][msg.sender] += msg.value;
        c.raised += msg.value;

        emit Contributed(_id, msg.sender, msg.value);
    }

    function claim(uint256 _id) external {
        Campaign storage c = campaigns[_id];
        require(msg.sender == c.creator, "not creator");
        require(!c.claimed, "already claimed");
        require(!c.cancelled, "cancelled");
        require(block.timestamp >= c.deadline, "not ended");
        require(c.raised >= c.goal, "goal not met");

        c.claimed = true;
        (bool ok,) = c.creator.call{value: c.raised}("");
        require(ok, "transfer failed");

        emit Claimed(_id, c.creator, c.raised);
    }

    function refund(uint256 _id) external {
        Campaign storage c = campaigns[_id];
        require(
            c.cancelled || (block.timestamp >= c.deadline && c.raised < c.goal),
            "not refundable"
        );

        uint256 amount = contributions[_id][msg.sender];
        require(amount > 0, "nothing to refund");

        contributions[_id][msg.sender] = 0;
        (bool ok,) = msg.sender.call{value: amount}("");
        require(ok, "transfer failed");

        emit Refunded(_id, msg.sender, amount);
    }

    function cancel(uint256 _id) external {
        Campaign storage c = campaigns[_id];
        require(msg.sender == c.creator, "not creator");
        require(!c.claimed, "already claimed");
        require(!c.cancelled, "already cancelled");

        c.cancelled = true;
        emit Cancelled(_id);
    }

    // ─── Views ───────────────────────────────────────────────────────

    function isActive(uint256 _id) external view returns (bool) {
        Campaign storage c = campaigns[_id];
        return !c.cancelled && !c.claimed && block.timestamp < c.deadline;
    }

    function isSuccessful(uint256 _id) external view returns (bool) {
        Campaign storage c = campaigns[_id];
        return c.raised >= c.goal && block.timestamp >= c.deadline && !c.cancelled;
    }

    function timeLeft(uint256 _id) external view returns (uint256) {
        Campaign storage c = campaigns[_id];
        if (block.timestamp >= c.deadline) return 0;
        return c.deadline - block.timestamp;
    }
}
