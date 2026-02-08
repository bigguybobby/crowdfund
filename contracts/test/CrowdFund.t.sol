// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/CrowdFund.sol";

contract CrowdFundTest is Test {
    CrowdFund cf;
    address creator = makeAddr("creator");
    address backer1 = makeAddr("backer1");
    address backer2 = makeAddr("backer2");
    uint256 GOAL = 10 ether;
    uint256 DURATION = 7 days;

    function setUp() public {
        cf = new CrowdFund();
        vm.deal(backer1, 50 ether);
        vm.deal(backer2, 50 ether);
    }

    function _create() internal returns (uint256) {
        vm.prank(creator);
        return cf.create("Test Project", GOAL, DURATION);
    }

    // ─── Create ──────────────────────────────────────────────────────
    function test_create() public {
        uint256 id = _create();
        assertEq(id, 0);
        assertEq(cf.campaignCount(), 1);
    }

    function test_create_emptyTitle() public {
        vm.prank(creator);
        vm.expectRevert(bytes("empty title"));
        cf.create("", GOAL, DURATION);
    }

    function test_create_zeroGoal() public {
        vm.prank(creator);
        vm.expectRevert(bytes("zero goal"));
        cf.create("X", 0, DURATION);
    }

    function test_create_tooShort() public {
        vm.prank(creator);
        vm.expectRevert(bytes("too short"));
        cf.create("X", GOAL, 30 minutes);
    }

    // ─── Contribute ──────────────────────────────────────────────────
    function test_contribute() public {
        _create();
        vm.prank(backer1);
        cf.contribute{value: 5 ether}(0);
        assertEq(cf.contributions(0, backer1), 5 ether);
        (,,, uint256 raised,,,) = cf.campaigns(0);
        assertEq(raised, 5 ether);
    }

    function test_contribute_multiple() public {
        _create();
        vm.prank(backer1);
        cf.contribute{value: 3 ether}(0);
        vm.prank(backer1);
        cf.contribute{value: 2 ether}(0);
        assertEq(cf.contributions(0, backer1), 5 ether);
    }

    function test_contribute_noCampaign() public {
        vm.prank(backer1);
        vm.expectRevert(bytes("no campaign"));
        cf.contribute{value: 1 ether}(99);
    }

    function test_contribute_ended() public {
        _create();
        vm.warp(block.timestamp + DURATION);
        vm.prank(backer1);
        vm.expectRevert(bytes("ended"));
        cf.contribute{value: 1 ether}(0);
    }

    function test_contribute_cancelled() public {
        _create();
        vm.prank(creator);
        cf.cancel(0);
        vm.prank(backer1);
        vm.expectRevert(bytes("cancelled"));
        cf.contribute{value: 1 ether}(0);
    }

    function test_contribute_zeroValue() public {
        _create();
        vm.prank(backer1);
        vm.expectRevert(bytes("zero value"));
        cf.contribute(0);
    }

    // ─── Claim ───────────────────────────────────────────────────────
    function test_claim() public {
        _create();
        vm.prank(backer1);
        cf.contribute{value: GOAL}(0);
        vm.warp(block.timestamp + DURATION);

        uint256 before = creator.balance;
        vm.prank(creator);
        cf.claim(0);
        assertEq(creator.balance, before + GOAL);
    }

    function test_claim_notCreator() public {
        _create();
        vm.prank(backer1);
        cf.contribute{value: GOAL}(0);
        vm.warp(block.timestamp + DURATION);
        vm.prank(backer1);
        vm.expectRevert(bytes("not creator"));
        cf.claim(0);
    }

    function test_claim_notEnded() public {
        _create();
        vm.prank(backer1);
        cf.contribute{value: GOAL}(0);
        vm.prank(creator);
        vm.expectRevert(bytes("not ended"));
        cf.claim(0);
    }

    function test_claim_goalNotMet() public {
        _create();
        vm.prank(backer1);
        cf.contribute{value: 1 ether}(0);
        vm.warp(block.timestamp + DURATION);
        vm.prank(creator);
        vm.expectRevert(bytes("goal not met"));
        cf.claim(0);
    }

    function test_claim_alreadyClaimed() public {
        _create();
        vm.prank(backer1);
        cf.contribute{value: GOAL}(0);
        vm.warp(block.timestamp + DURATION);
        vm.startPrank(creator);
        cf.claim(0);
        vm.expectRevert(bytes("already claimed"));
        cf.claim(0);
        vm.stopPrank();
    }

    // ─── Refund ──────────────────────────────────────────────────────
    function test_refund_goalNotMet() public {
        _create();
        vm.prank(backer1);
        cf.contribute{value: 5 ether}(0);
        vm.warp(block.timestamp + DURATION);

        uint256 before = backer1.balance;
        vm.prank(backer1);
        cf.refund(0);
        assertEq(backer1.balance, before + 5 ether);
    }

    function test_refund_cancelled() public {
        _create();
        vm.prank(backer1);
        cf.contribute{value: 5 ether}(0);
        vm.prank(creator);
        cf.cancel(0);

        vm.prank(backer1);
        cf.refund(0);
        assertEq(cf.contributions(0, backer1), 0);
    }

    function test_refund_notRefundable() public {
        _create();
        vm.prank(backer1);
        cf.contribute{value: 5 ether}(0);
        // Not ended yet, not cancelled
        vm.prank(backer1);
        vm.expectRevert(bytes("not refundable"));
        cf.refund(0);
    }

    function test_refund_nothingToRefund() public {
        _create();
        vm.warp(block.timestamp + DURATION);
        vm.prank(backer1);
        vm.expectRevert(bytes("nothing to refund"));
        cf.refund(0);
    }

    // ─── Cancel ──────────────────────────────────────────────────────
    function test_cancel() public {
        _create();
        vm.prank(creator);
        cf.cancel(0);
        (,,,,, bool cancelled,) = cf.campaigns(0);
        assertTrue(cancelled);
    }

    function test_cancel_notCreator() public {
        _create();
        vm.prank(backer1);
        vm.expectRevert(bytes("not creator"));
        cf.cancel(0);
    }

    function test_cancel_alreadyCancelled() public {
        _create();
        vm.startPrank(creator);
        cf.cancel(0);
        vm.expectRevert(bytes("already cancelled"));
        cf.cancel(0);
        vm.stopPrank();
    }

    // ─── Views ───────────────────────────────────────────────────────
    function test_isActive() public {
        _create();
        assertTrue(cf.isActive(0));
        vm.warp(block.timestamp + DURATION);
        assertFalse(cf.isActive(0));
    }

    function test_isSuccessful() public {
        _create();
        vm.prank(backer1);
        cf.contribute{value: GOAL}(0);
        assertFalse(cf.isSuccessful(0)); // not ended yet
        vm.warp(block.timestamp + DURATION);
        assertTrue(cf.isSuccessful(0));
    }

    function test_timeLeft() public {
        _create();
        assertEq(cf.timeLeft(0), DURATION);
        vm.warp(block.timestamp + DURATION);
        assertEq(cf.timeLeft(0), 0);
    }

    function test_cancel_afterClaim() public {
        _create();
        vm.prank(backer1);
        cf.contribute{value: GOAL}(0);
        vm.warp(block.timestamp + DURATION);
        vm.prank(creator);
        cf.claim(0);
        vm.prank(creator);
        vm.expectRevert(bytes("already claimed"));
        cf.cancel(0);
    }
}
