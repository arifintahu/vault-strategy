// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import { BaseTest } from "../Base.t.sol";
import { LeverageStrategy } from "../../src/LeverageStrategy.sol";

/// Regression tests for the security review findings. Each test was a passing exploit PoC before the fix.
contract SecurityFixesTest is BaseTest {
    address internal attacker = makeAddr("attacker");

    function _state(LeverageStrategy s)
        internal
        view
        returns (uint256 idle, uint256 supplied, uint256 debt, uint256 position, uint256 target)
    {
        (idle, supplied, debt, position, target,,,) = s.getVaultState();
    }

    // --- C-1: burn is self-only ---

    function test_C1_CannotBurnOthersTokens() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        uint256 poolBalance = vbtc.balanceOf(address(aave));
        vm.prank(attacker);
        vm.expectRevert(bytes("BAL_LOW"));
        vbtc.burn(poolBalance); // burns only the caller's (empty) balance
        assertEq(vbtc.balanceOf(address(aave)), poolBalance);

        vm.prank(user1);
        s.withdrawFromAave(5 * ONE);
    }

    function test_C1_BurnReducesOwnBalance() public {
        vm.prank(user1);
        vbtc.burn(ONE);
        assertEq(vbtc.balanceOf(user1), 9 * ONE);
    }

    // --- C-2: mint is owner-only, the stablecoin desk is strategy-only ---

    function test_C2_OnlyOwnerMints() public {
        vm.prank(attacker);
        vm.expectRevert(bytes("ONLY_OWNER"));
        vbtc.mint(attacker, 1_000_000 * ONE);
        vbtc.mint(user3, ONE); // deployer (this test) can
        assertEq(vbtc.balanceOf(user3), ONE);
    }

    function test_C2_BorrowerCannotPrintStablecoinToEraseDebt() public {
        vm.startPrank(user1);
        vbtc.approve(address(aave), ONE);
        aave.supply(ONE);
        aave.borrow(10_000 * ONE);
        vm.expectRevert(bytes("ONLY_STRATEGY"));
        aave.mintStablecoin(10_000 * ONE);
        vm.stopPrank();
    }

    // --- H-1: repayDebt sells only what clears the debt and burns it ---

    function test_H1_RepayDoesNotOversell() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        s.rebalance(); // debt $30k
        _deposit(s, user1, 5 * ONE);
        vm.prank(user1);
        s.repayDebt(5 * ONE); // only 0.5 BTC needed, and the purchased 0.5 covers it
        (uint256 idle, uint256 supplied, uint256 debt,,) = _state(s);
        assertEq(debt, 0);
        assertEq(idle, 5 * ONE);
        assertEq(supplied, 5 * ONE);
        assertEq(vbtc.balanceOf(address(s)), idle);
        vm.prank(user1);
        s.withdraw(idle);
    }

    /// Any repay leaves every vBTC the vault holds withdrawable and never repays more than the debt.
    function testFuzz_H1_RepayKeepsTokensAccounted(uint256 extraIdle, uint256 btcAmount) public {
        extraIdle = bound(extraIdle, 0, 5 * ONE);
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        s.rebalance();
        if (extraIdle > 0) _deposit(s, user1, extraIdle);
        (uint256 idle0, uint256 supplied0, uint256 debt0,,) = _state(s);
        btcAmount = bound(btcAmount, 1, idle0 + supplied0);

        vm.prank(user1);
        s.repayDebt(btcAmount);

        (uint256 idle, uint256 supplied, uint256 debt,,) = _state(s);
        assertLe(debt, debt0);
        assertEq(vbtc.balanceOf(address(s)), idle);
        assertEq(aave.supplied(address(s)), supplied);
        assertEq(aave.borrowed(address(s)), debt);
        // Audit M-5: once the debt is clear, no purchased position remains.
        if (debt == 0) {
            (,,, uint256 position, uint256 target) = _state(s);
            assertEq(position, supplied);
            assertEq(target, 10_000);
        }
        // BTC sold never exceeds what the debt needed (+1 for rounding up).
        uint256 sold = (idle0 + supplied0) - (idle + supplied);
        assertLe(sold, debt0 * ONE / (60_000 * ONE) + 1);
    }

    // --- H-2: no stranger can lever a vault ---

    function test_H2_StrangerCannotSupply() public {
        LeverageStrategy s = _createVault(user1, LeverageStrategy.Risk.High);
        _deposit(s, user1, 5 * ONE);
        vm.prank(attacker);
        vm.expectRevert(bytes("ONLY_OWNER"));
        s.supplyToAave(5 * ONE);
    }

    function test_H2_LeverageIncreaseIsRateLimited() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.High, 5 * ONE);
        vm.startPrank(attacker);
        s.rebalance();
        vm.expectRevert(bytes("REBALANCE_COOLDOWN"));
        s.rebalance();
        vm.stopPrank();
        (,,,, uint256 target) = _state(s);
        assertEq(target, 11_000);

        vm.warp(block.timestamp + 1 hours);
        s.rebalance();
        (,,,, target) = _state(s);
        assertEq(target, 12_000);
    }

    function test_H2_DeleverageIsNotRateLimited() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.High, 5 * ONE);
        _rebalance(s);
        _rebalance(s);
        _setBearish();
        s.rebalance();
        s.rebalance();
        (,, uint256 debt,, uint256 target) = _state(s);
        assertEq(target, 10_000);
        assertEq(debt, 0);
    }

    // --- H-3: stale or jumped prices are rejected ---

    function test_H3_StalePriceBlocksRebalanceAndRepay() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.High, 5 * ONE);
        s.rebalance();
        vm.warp(block.timestamp + 1 days + 1);
        vm.expectRevert(bytes("STALE_PRICE"));
        s.rebalance();
        vm.prank(user1);
        vm.expectRevert(bytes("STALE_PRICE"));
        s.repayDebt(ONE);
    }

    function test_H3_OwnerCannotJumpPrice() public {
        vm.expectRevert(bytes("PRICE_DEVIATION"));
        oracle.setEMAs(_usd(1000), _usd(2000), _usd(3000), _usd(4000));
    }

    // --- M-1: partial deleveraging from collateral works ---

    function test_M1_PartialRepayFromSupplied() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        s.rebalance(); // debt $30k, 0.5 BTC bought at $60k
        oracle.setEMAs(_usd(50_000), _usd(49_000), _usd(48_000), _usd(45_000)); // purchased BTC now covers $25k
        vm.prank(user1);
        s.repayDebt(55e6); // 0.5 purchased ($25k) + 0.05 collateral ($2.5k), debt stays open
        (, uint256 supplied, uint256 debt,,) = _state(s);
        assertEq(debt, 2500 * ONE);
        assertEq(supplied, 495e6);
        assertEq(vbtc.balanceOf(address(s)), 0); // sold BTC burned, nothing stranded
    }

    // --- M-2: 1.0x means no debt ---

    function test_M2_DeleverageToOneXClearsDebt() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.High, 5 * ONE);
        s.rebalance(); // +0.5 BTC at $60k, debt $30k
        _setBearish(); // $50k
        s.rebalance();
        (, uint256 supplied, uint256 debt, uint256 position, uint256 target) = _state(s);
        assertEq(target, 10_000);
        assertEq(debt, 0);
        assertEq(position, supplied);
        assertEq(supplied, 49e7); // $5k loss = 0.1 BTC of collateral sold
        vm.prank(user1);
        s.withdrawFromAave(supplied); // exit is open
    }

    // --- M-4: lever-up keeps a health buffer ---

    function test_M4_HealthFloorBlocksLeverUpAfterDrop() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.High, 5 * ONE);
        for (uint256 i; i < 4; ++i) {
            _setBullish();
            _rebalance(s); // to 1.4x: debt $120k on $300k
        }
        // Walk the price down 20% (the most one update allows) with a bullish shape.
        oracle.setEMAs(_usd(48_000), _usd(47_000), _usd(46_000), _usd(45_000));
        vm.warp(block.timestamp + 1 hours);
        // Next step to 1.5x at $48k: debt $120k + $24k = $144k, HF = 0.8 * $240k / $144k = 1.33 < 1.5
        vm.expectRevert(bytes("HEALTH_FLOOR"));
        s.rebalance();
    }

    // --- M-5: repay used real collateral while the purchased (simulated) BTC stayed on the books ---

    /// Found by the UI run on 2026-12-14: step up, repay with Max, unsupply, withdraw left a 0.768 BTC position and
    /// a 1.10x target in an empty vault, because repay sold real collateral instead of the BTC the debt bought.
    function test_M5_RepayThenFullExitLeavesNothingBehind() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.High, 5 * ONE);
        s.rebalance(); // 1.1x: 0.5 BTC bought, $30k debt
        (,, uint256 debt,,) = _state(s);
        vm.startPrank(user1);
        s.repayDebt(debt * ONE / (60_000 * ONE)); // exactly what clears the debt
        (uint256 idle, uint256 supplied, uint256 owed, uint256 position, uint256 target) = _state(s);
        assertEq(owed, 0);
        assertEq(supplied, 5 * ONE); // collateral untouched
        assertEq(position, supplied);
        assertEq(target, 10_000);

        s.withdrawFromAave(supplied);
        s.withdraw(idle + supplied);
        vm.stopPrank();

        (idle, supplied, owed, position, target) = _state(s);
        assertEq(idle + supplied + owed + position, 0);
        assertEq(target, 10_000);
        assertEq(vbtc.balanceOf(user1), 10 * ONE); // everything deposited came back
    }

    /// When the price rose, the purchased BTC is worth more than the debt: the surplus becomes stablecoin credit
    /// instead of a phantom position, and that credit pays future debt first.
    function test_M5_ProfitBecomesCreditAndRepaysFirst() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.High, 5 * ONE);
        s.rebalance(); // 0.5 BTC bought at $60k for $30k
        oracle.setEMAs(_usd(72_000), _usd(70_000), _usd(65_000), _usd(60_000)); // +20%

        vm.prank(user1);
        s.repayDebt(ONE);
        (, uint256 supplied, uint256 debt, uint256 position, uint256 target) = _state(s);
        assertEq(debt, 0);
        assertEq(position, supplied);
        assertEq(target, 10_000);
        uint256 credit = aave.stablecoinBalance(address(s));
        assertApproxEqAbs(credit, 6000 * ONE, ONE); // 0.5 BTC at $72k = $36k, minus $30k debt

        vm.warp(block.timestamp + 1 hours);
        oracle.setEMAs(_usd(72_000), _usd(70_000), _usd(65_000), _usd(60_000));
        s.rebalance(); // borrows again: 0.5 BTC at $72k = $36k
        vm.prank(user1);
        s.repayDebt(1); // sells 1 sat, but the $6k credit is applied first
        (,, debt,,) = _state(s);
        assertApproxEqAbs(debt, 30_000 * ONE, 2 * ONE);
        assertEq(aave.stablecoinBalance(address(s)), 0);
    }

    // --- Low: risk tier guard, skim ---

    function test_Low_CannotLowerTierAboveItsCap() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.High, 5 * ONE);
        _rebalance(s);
        _rebalance(s); // 1.2x
        vm.prank(user1);
        vm.expectRevert(bytes("LEVERAGE_ABOVE_TIER"));
        s.setRisk(LeverageStrategy.Risk.Low);
        vm.prank(user1);
        s.setRisk(LeverageStrategy.Risk.Medium); // 1.3x cap is fine
    }

    function test_Low_SkimRecoversDirectTransfers() public {
        LeverageStrategy s = _createVault(user1, LeverageStrategy.Risk.Low);
        vm.prank(user2);
        vbtc.transfer(address(s), ONE);
        vm.prank(attacker);
        vm.expectRevert(bytes("ONLY_OWNER"));
        s.skim();
        vm.startPrank(user1);
        s.skim();
        s.withdraw(ONE);
        vm.expectRevert(bytes("NOTHING_TO_SKIM"));
        s.skim();
        vm.stopPrank();
    }
}
