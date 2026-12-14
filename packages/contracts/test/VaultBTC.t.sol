// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import { BaseTest } from "./Base.t.sol";

contract VaultBTCTest is BaseTest {
    uint256 internal constant FAUCET_AMOUNT = 10 * ONE;

    event FaucetRequested(address indexed user, uint256 amount);

    function test_Metadata() public view {
        assertEq(vbtc.name(), "vaultBTC");
        assertEq(vbtc.symbol(), "vBTC");
        assertEq(vbtc.decimals(), 8);
    }

    function test_TransferAndAllowance() public {
        vm.prank(user1);
        vbtc.transfer(user2, ONE);
        assertEq(vbtc.balanceOf(user1), 9 * ONE);
        assertEq(vbtc.balanceOf(user2), 6 * ONE);

        vm.prank(user1);
        vbtc.approve(user3, 2 * ONE);
        vm.prank(user3);
        vbtc.transferFrom(user1, user3, 2 * ONE);
        assertEq(vbtc.balanceOf(user3), 2 * ONE);
        assertEq(vbtc.allowance(user1, user3), 0);
    }

    function test_RevertWhen_TransferExceedsBalance() public {
        vm.prank(user3);
        vm.expectRevert(bytes("BAL_LOW"));
        vbtc.transfer(user1, 1);
    }

    function test_RevertWhen_TransferFromExceedsAllowance() public {
        vm.prank(user3);
        vm.expectRevert(bytes("ALLOW_LOW"));
        vbtc.transferFrom(user1, user3, 1);
    }

    function test_RequestFaucet() public {
        uint256 before = vbtc.balanceOf(user3);
        vm.prank(user3);
        vbtc.requestFaucet();
        assertEq(vbtc.balanceOf(user3) - before, FAUCET_AMOUNT);
    }

    function test_RequestFaucet_EmitsEvent() public {
        vm.expectEmit(true, false, false, true, address(vbtc));
        emit FaucetRequested(user1, FAUCET_AMOUNT);
        vm.prank(user1);
        vbtc.requestFaucet();
    }

    function test_RevertWhen_FaucetWithinCooldown() public {
        vm.startPrank(user1);
        vbtc.requestFaucet();
        vm.expectRevert(bytes("FAUCET_COOLDOWN"));
        vbtc.requestFaucet();
        vm.stopPrank();
    }

    function test_RequestFaucet_AfterCooldown() public {
        vm.prank(user1);
        vbtc.requestFaucet();
        vm.warp(block.timestamp + 24 hours);
        vm.prank(user1);
        vbtc.requestFaucet();
    }

    function test_RequestFaucet_IndependentPerUser() public {
        vm.prank(user3);
        vbtc.requestFaucet();
        address user4 = makeAddr("user4");
        vm.prank(user4);
        vbtc.requestFaucet();
        assertEq(vbtc.balanceOf(user3), FAUCET_AMOUNT);
        assertEq(vbtc.balanceOf(user4), FAUCET_AMOUNT);
    }

    function test_CanRequestFaucet() public {
        (bool can, uint256 timeLeft) = vbtc.canRequestFaucet(user1);
        assertTrue(can);
        assertEq(timeLeft, 0);

        vm.prank(user1);
        vbtc.requestFaucet();
        (can, timeLeft) = vbtc.canRequestFaucet(user1);
        assertFalse(can);
        assertGt(timeLeft, 0);

        vm.warp(block.timestamp + 24 hours);
        (can, timeLeft) = vbtc.canRequestFaucet(user1);
        assertTrue(can);
        assertEq(timeLeft, 0);
    }

    function test_RequestFaucet_IncreasesTotalSupply() public {
        uint256 before = vbtc.totalSupply();
        vm.prank(user1);
        vbtc.requestFaucet();
        vm.prank(user2);
        vbtc.requestFaucet();
        assertEq(vbtc.totalSupply() - before, 2 * FAUCET_AMOUNT);
    }

    function testFuzz_FaucetCooldown(uint256 elapsed) public {
        elapsed = bound(elapsed, 0, 48 hours);
        vm.prank(user1);
        vbtc.requestFaucet();
        vm.warp(block.timestamp + elapsed);
        if (elapsed < 24 hours) vm.expectRevert(bytes("FAUCET_COOLDOWN"));
        vm.prank(user1);
        vbtc.requestFaucet();
    }
}
