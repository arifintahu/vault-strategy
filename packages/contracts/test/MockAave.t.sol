// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import { BaseTest } from "./Base.t.sol";

contract MockAaveTest is BaseTest {
    uint256 internal constant PRICE = 60_000 * ONE;

    event Supply(address indexed user, uint256 amount);
    event Withdraw(address indexed user, uint256 amount);
    event Borrow(address indexed user, uint256 amount);
    event Repay(address indexed user, uint256 amount);

    function _supply(address user, uint256 amount) internal {
        vm.startPrank(user);
        vbtc.approve(address(aave), amount);
        aave.supply(amount);
        vm.stopPrank();
    }

    // --- Deployment ---

    function test_Deployment() public view {
        assertEq(address(aave.vaultBTC()), address(vbtc));
        assertEq(aave.supplyAPR(), 300);
        assertEq(aave.borrowAPR(), 500);
        assertEq(aave.COLLATERAL_FACTOR(), 7500);
        assertEq(aave.LIQUIDATION_THRESHOLD(), 8000);
    }

    // --- Supply ---

    function test_Supply() public {
        _supply(user1, 2 * ONE);
        assertEq(aave.supplied(user1), 2 * ONE);
        assertEq(vbtc.balanceOf(address(aave)), 2 * ONE);
    }

    function test_Supply_EmitsEvent() public {
        vm.startPrank(user1);
        vbtc.approve(address(aave), ONE);
        vm.expectEmit(address(aave));
        emit Supply(user1, ONE);
        aave.supply(ONE);
        vm.stopPrank();
    }

    function test_RevertWhen_SupplyZero() public {
        vm.prank(user1);
        vm.expectRevert(bytes("ZERO"));
        aave.supply(0);
    }

    function test_RevertWhen_SupplyExceedsBalance() public {
        vm.startPrank(user1);
        vbtc.approve(address(aave), 20 * ONE);
        vm.expectRevert(bytes("BAL_LOW"));
        aave.supply(20 * ONE);
        vm.stopPrank();
    }

    function test_Supply_Multiple() public {
        _supply(user1, 2 * ONE);
        _supply(user1, 3 * ONE);
        assertEq(aave.supplied(user1), 5 * ONE);
    }

    // --- Withdraw ---

    function test_Withdraw() public {
        _supply(user1, 5 * ONE);
        vm.prank(user1);
        aave.withdraw(2 * ONE);
        assertEq(aave.supplied(user1), 3 * ONE);
        assertEq(vbtc.balanceOf(user1), 7 * ONE);
    }

    function test_Withdraw_EmitsEvent() public {
        _supply(user1, 5 * ONE);
        vm.expectEmit(address(aave));
        emit Withdraw(user1, ONE);
        vm.prank(user1);
        aave.withdraw(ONE);
    }

    function test_RevertWhen_WithdrawZero() public {
        _supply(user1, 5 * ONE);
        vm.prank(user1);
        vm.expectRevert(bytes("AMT_INV"));
        aave.withdraw(0);
    }

    function test_RevertWhen_WithdrawExceedsSupplied() public {
        _supply(user1, 5 * ONE);
        vm.prank(user1);
        vm.expectRevert(bytes("AMT_INV"));
        aave.withdraw(6 * ONE);
    }

    function test_RevertWhen_WithdrawMakesUnhealthy() public {
        _supply(user1, 5 * ONE);
        vm.startPrank(user1);
        aave.borrow(200_000 * ONE); // $300k collateral
        vm.expectRevert(bytes("UNHEALTHY"));
        aave.withdraw(ONE); // $240k * 80% = $192k < $200k
        vm.stopPrank();
    }

    function test_Withdraw_FullWithoutDebt() public {
        _supply(user1, 5 * ONE);
        vm.prank(user1);
        aave.withdraw(5 * ONE);
        assertEq(aave.supplied(user1), 0);
    }

    // --- Borrow ---

    function test_Borrow() public {
        _supply(user1, 5 * ONE);
        vm.prank(user1);
        aave.borrow(20_000 * ONE);
        assertEq(aave.borrowed(user1), 20_000 * ONE);
        assertEq(aave.stablecoinBalance(user1), 20_000 * ONE);
    }

    function test_Borrow_EmitsEvent() public {
        _supply(user1, 5 * ONE);
        vm.expectEmit(address(aave));
        emit Borrow(user1, 10_000 * ONE);
        vm.prank(user1);
        aave.borrow(10_000 * ONE);
    }

    function test_RevertWhen_BorrowZero() public {
        _supply(user1, 5 * ONE);
        vm.prank(user1);
        vm.expectRevert(bytes("ZERO"));
        aave.borrow(0);
    }

    function test_RevertWhen_BorrowWithoutCollateral() public {
        vm.prank(user2);
        vm.expectRevert(bytes("NO_COLLATERAL"));
        aave.borrow(1000 * ONE);
    }

    function test_RevertWhen_BorrowAboveLtv() public {
        _supply(user1, 5 * ONE); // $300k collateral, 75% LTV = $225k
        vm.prank(user1);
        vm.expectRevert(bytes("BORROW_LIMIT"));
        aave.borrow(225_000 * ONE + 1);
    }

    function test_Borrow_UpToLtv() public {
        _supply(user1, 5 * ONE);
        vm.prank(user1);
        aave.borrow(225_000 * ONE);
        assertEq(aave.borrowed(user1), 225_000 * ONE);
    }

    function test_Borrow_MultipleWithinLimit() public {
        _supply(user1, 5 * ONE);
        vm.startPrank(user1);
        aave.borrow(50_000 * ONE);
        aave.borrow(50_000 * ONE);
        vm.stopPrank();
        assertEq(aave.borrowed(user1), 100_000 * ONE);
    }

    /// Borrowing succeeds exactly when total debt stays within 75% of collateral value.
    function testFuzz_BorrowLimit(uint256 collateral, uint256 amount) public {
        collateral = bound(collateral, 1, 10 * ONE);
        amount = bound(amount, 1, 1_000_000 * ONE);
        _supply(user1, collateral);
        uint256 maxBorrow = (collateral * PRICE / 1e8) * 7500 / 10_000;
        vm.prank(user1);
        if (amount > maxBorrow) vm.expectRevert(bytes("BORROW_LIMIT"));
        aave.borrow(amount);
    }

    // --- Repay ---

    function _supplyAndBorrow() internal {
        _supply(user1, 5 * ONE);
        vm.prank(user1);
        aave.borrow(50_000 * ONE);
    }

    function test_Repay() public {
        _supplyAndBorrow();
        vm.prank(user1);
        aave.repay(20_000 * ONE);
        assertEq(aave.borrowed(user1), 30_000 * ONE);
        assertEq(aave.stablecoinBalance(user1), 30_000 * ONE);
    }

    function test_Repay_EmitsEvent() public {
        _supplyAndBorrow();
        vm.expectEmit(address(aave));
        emit Repay(user1, 10_000 * ONE);
        vm.prank(user1);
        aave.repay(10_000 * ONE);
    }

    function test_RevertWhen_RepayZero() public {
        _supplyAndBorrow();
        vm.prank(user1);
        vm.expectRevert(bytes("AMT_INV"));
        aave.repay(0);
    }

    function test_RevertWhen_RepayExceedsDebt() public {
        _supplyAndBorrow();
        vm.prank(user1);
        vm.expectRevert(bytes("AMT_INV"));
        aave.repay(60_000 * ONE);
    }

    function test_RevertWhen_RepayAfterFullRepay() public {
        _supplyAndBorrow();
        vm.startPrank(user1);
        aave.repay(50_000 * ONE);
        vm.expectRevert(bytes("AMT_INV"));
        aave.repay(1000 * ONE);
        vm.stopPrank();
    }

    function test_RevertWhen_RepayWithoutStablecoin() public {
        _supplyAndBorrow();
        // Debt remains but the stablecoin was spent elsewhere: simulate by repaying from a fresh account state.
        vm.store(address(aave), keccak256(abi.encode(user1, uint256(0))), bytes32(0)); // stablecoinBalance[user1] = 0
        vm.prank(user1);
        vm.expectRevert(bytes("BAL_LOW"));
        aave.repay(1000 * ONE);
    }

    function test_Repay_Full() public {
        _supplyAndBorrow();
        vm.prank(user1);
        aave.repay(50_000 * ONE);
        assertEq(aave.borrowed(user1), 0);
        assertEq(aave.stablecoinBalance(user1), 0);
    }

    // --- Account data ---

    function test_AccountData_NoDebt() public {
        _supply(user1, 5 * ONE);
        (uint256 supplied, uint256 borrowed,, uint256 hf) = aave.getUserAccountData(user1);
        assertEq(supplied, 5 * ONE);
        assertEq(borrowed, 0);
        assertEq(hf, type(uint256).max);
    }

    function test_AccountData_WithDebt() public {
        _supplyAndBorrow();
        (uint256 supplied, uint256 borrowed,, uint256 hf) = aave.getUserAccountData(user1);
        assertEq(supplied, 5 * ONE);
        assertEq(borrowed, 50_000 * ONE);
        assertEq(hf, 4.8e18); // $300k * 80% / $50k
    }

    // --- Demo stablecoin mint ---

    function test_RevertWhen_NonStrategyMintsOrSpendsStablecoin() public {
        vm.startPrank(user2);
        vm.expectRevert(bytes("ONLY_STRATEGY"));
        aave.mintStablecoin(5000 * ONE);
        vm.expectRevert(bytes("ONLY_STRATEGY"));
        aave.spendStablecoin(1);
        vm.stopPrank();
    }

    function test_RevertWhen_NonFactoryRegistersStrategy() public {
        vm.prank(user2);
        vm.expectRevert(bytes("ONLY_FACTORY"));
        aave.registerStrategy(user2);
    }

    function test_RevertWhen_FactorySetTwiceOrByStranger() public {
        vm.prank(user2);
        vm.expectRevert(bytes("ONLY_OWNER"));
        aave.setFactory(user2);
        vm.expectRevert(bytes("FACTORY_SET"));
        aave.setFactory(user2);
    }

    /// Regression (audit N-1): the borrow limit uses the oracle price, so a caller cannot inflate it.
    function test_BorrowLimitUsesOraclePrice() public {
        _supply(user1, ONE); // $60k collateral, $45k limit
        vm.startPrank(user1);
        vm.expectRevert(bytes("BORROW_LIMIT"));
        aave.borrow(45_000 * ONE + 1);
        aave.borrow(45_000 * ONE);
        vm.stopPrank();
    }

    /// Regression (audit M-1): health is valued at the oracle price, so withdrawals that stay healthy succeed.
    function test_WithdrawWithDebt_HealthAtOraclePrice() public {
        _supply(user1, 5 * ONE);
        vm.startPrank(user1);
        aave.borrow(30_000 * ONE); // needs 0.625 BTC at 80% of $60k
        aave.withdraw(4 * ONE); // 1 BTC left: HF = 48k / 30k = 1.6
        vm.expectRevert(bytes("UNHEALTHY"));
        aave.withdraw(ONE / 2); // 0.5 BTC: HF = 24k / 30k = 0.8
        vm.stopPrank();
    }

    // --- Isolation ---

    function test_MultipleUsersIndependent() public {
        _supplyAndBorrow();
        _supply(user2, 3 * ONE);
        vm.prank(user2);
        aave.borrow(30_000 * ONE);
        assertEq(aave.supplied(user1), 5 * ONE);
        assertEq(aave.borrowed(user1), 50_000 * ONE);
        assertEq(aave.supplied(user2), 3 * ONE);
        assertEq(aave.borrowed(user2), 30_000 * ONE);
    }
}
