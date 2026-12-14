// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import { BaseTest } from "./Base.t.sol";
import { LeverageStrategy } from "../src/LeverageStrategy.sol";

contract LeverageStrategyTest is BaseTest {
    struct State {
        uint256 vaultBalance;
        uint256 supplied;
        uint256 borrowed;
        uint256 position;
        uint256 targetBps;
        uint256 currentBps;
        uint256 avgPrice;
    }

    function _state(LeverageStrategy s) internal view returns (State memory st) {
        (st.vaultBalance, st.supplied, st.borrowed, st.position, st.targetBps, st.currentBps, st.avgPrice,) =
            s.getVaultState();
    }

    // --- Vault balance ---

    function test_Deposit_StaysInVaultBalance() public {
        LeverageStrategy s = _createVault(user1, LeverageStrategy.Risk.Medium);
        _deposit(s, user1, 5 * ONE);
        State memory st = _state(s);
        assertEq(st.vaultBalance, 5 * ONE);
        assertEq(st.supplied, 0);
        assertEq(vbtc.balanceOf(address(s)), 5 * ONE);
    }

    function test_RevertWhen_DepositZero() public {
        LeverageStrategy s = _createVault(user1, LeverageStrategy.Risk.Medium);
        vm.prank(user1);
        vm.expectRevert(bytes("ZERO"));
        s.deposit(0);
    }

    function test_SupplyToAave_MovesBalance() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        State memory st = _state(s);
        assertEq(st.vaultBalance, 0);
        assertEq(st.supplied, 5 * ONE);
        assertEq(st.position, 5 * ONE);
        assertEq(aave.supplied(address(s)), 5 * ONE);
    }

    function test_RevertWhen_WithdrawSuppliedBalance() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        vm.prank(user1);
        vm.expectRevert(bytes("INSUFFICIENT_VAULT_BALANCE"));
        s.withdraw(5 * ONE);
    }

    function test_Withdraw_OnlyVaultBalance() public {
        LeverageStrategy s = _createVault(user1, LeverageStrategy.Risk.Medium);
        _deposit(s, user1, 5 * ONE);
        vm.startPrank(user1);
        s.supplyToAave(3 * ONE);
        s.withdraw(2 * ONE);
        vm.stopPrank();
        State memory st = _state(s);
        assertEq(st.vaultBalance, 0);
        assertEq(st.supplied, 3 * ONE);
        assertEq(vbtc.balanceOf(user1), 7 * ONE);
    }

    function test_RevertWhen_NonOwnerWithdraws() public {
        LeverageStrategy s = _createVault(user1, LeverageStrategy.Risk.Medium);
        _deposit(s, user1, 5 * ONE);
        vm.prank(user2);
        vm.expectRevert(bytes("ONLY_OWNER"));
        s.withdraw(ONE);
    }

    function test_WithdrawFromAave_ReturnsToVaultBalance() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        vm.prank(user1);
        s.withdrawFromAave(2 * ONE);
        State memory st = _state(s);
        assertEq(st.vaultBalance, 2 * ONE);
        assertEq(st.supplied, 3 * ONE);
        assertEq(st.position, 3 * ONE);
    }

    function test_RevertWhen_WithdrawFromAaveWithDebt() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        s.rebalance();
        vm.prank(user1);
        vm.expectRevert(bytes("MUST_REPAY_DEBT_FIRST"));
        s.withdrawFromAave(ONE);
    }

    // --- Rebalancing ---

    function test_RevertWhen_RebalanceWithoutCollateral() public {
        LeverageStrategy s = _createVault(user1, LeverageStrategy.Risk.Medium);
        vm.expectRevert(bytes("NO_COLLATERAL"));
        s.rebalance();
    }

    function test_Rebalance_BullishIncreasesLeverage() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        s.rebalance();
        State memory st = _state(s);
        assertEq(st.targetBps, 11_000);
        assertGt(st.borrowed, 0);
        assertGt(st.position, st.supplied);
        assertEq(st.currentBps, 11_000);
    }

    function test_Rebalance_TracksAveragePrice() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        s.rebalance();
        assertApproxEqAbs(s.averageBtcPrice(), 60_000 * ONE, 1000 * ONE);
    }

    function test_Rebalance_BearishDecreasesLeverage() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        s.rebalance();
        uint256 before = _state(s).targetBps;
        _setBearish();
        s.rebalance();
        State memory st = _state(s);
        assertLt(st.targetBps, before);
        assertLt(st.borrowed, 50_000 * ONE);
    }

    function test_Rebalance_NeutralHolds() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        s.rebalance();
        oracle.setEMAs(_usd(58_000), _usd(59_000), _usd(57_000), _usd(56_000));
        State memory before = _state(s);
        s.rebalance();
        State memory afterState = _state(s);
        assertEq(afterState.targetBps, before.targetBps);
        assertEq(afterState.borrowed, before.borrowed);
    }

    function test_Rebalance_IsPermissionless() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        vm.prank(makeAddr("keeper"));
        s.rebalance();
        assertEq(_state(s).targetBps, 11_000);
    }

    function test_Rebalance_RespectsTierMax() public {
        LeverageStrategy.Risk[3] memory tiers =
            [LeverageStrategy.Risk.Low, LeverageStrategy.Risk.Medium, LeverageStrategy.Risk.High];
        uint256[3] memory maxBps = [uint256(11_000), 13_000, 15_000];
        for (uint256 i; i < tiers.length; ++i) {
            vbtc.mint(user3, 5 * ONE);
            LeverageStrategy s = _fundedVault(user3, tiers[i], 5 * ONE);
            for (uint256 j; j < 10; ++j) {
                _setBullish(); // keep the price fresh across the hourly steps
                _rebalance(s);
            }
            assertEq(_state(s).targetBps, maxBps[i]);
        }
    }

    function test_Rebalance_NeverBelowOne() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        _setBearish();
        for (uint256 i; i < 5; ++i) {
            s.rebalance();
        }
        assertEq(_state(s).targetBps, 10_000);
    }

    /// Any sequence of signals keeps target leverage in [1.0x, tier max] and debt within the Aave limit.
    function testFuzz_RebalanceBounds(uint8 tier, bool[8] memory bullish) public {
        LeverageStrategy.Risk risk = LeverageStrategy.Risk(bound(tier, 0, 2));
        LeverageStrategy s = _fundedVault(user1, risk, 5 * ONE);
        (uint16 maxBps,) = s.riskCfg(risk);
        for (uint256 i; i < bullish.length; ++i) {
            if (bullish[i]) _setBullish();
            else _setBearish();
            _rebalance(s);
            State memory st = _state(s);
            assertGe(st.targetBps, 10_000);
            assertLe(st.targetBps, maxBps);
            assertEq(st.borrowed, aave.borrowed(address(s)));
            assertEq(st.supplied, aave.supplied(address(s)));
            // Audit M-2: a vault at 1.0x carries no debt.
            if (st.targetBps == 10_000) assertEq(st.borrowed, 0);
            // Audit M-5: a vault without debt holds no purchased position.
            if (st.borrowed == 0) assertEq(st.position, st.supplied);
            // Audit H-1: every vBTC the vault holds is accounted as idle balance.
            assertEq(vbtc.balanceOf(address(s)), st.vaultBalance);
        }
    }

    // --- Repay debt ---

    function _leveragedVault() internal returns (LeverageStrategy s) {
        s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        s.rebalance();
    }

    /// @dev Leveraged vault ($30k debt, 0.5 BTC bought at $60k) after the price falls to $50k without a rebalance,
    ///      so the purchased BTC only covers $25k and repay must reach further.
    function _underwaterVault() internal returns (LeverageStrategy s) {
        s = _leveragedVault();
        oracle.setEMAs(_usd(50_000), _usd(49_000), _usd(48_000), _usd(45_000));
    }

    function test_RepayDebt_SellsPurchasedFirst() public {
        LeverageStrategy s = _leveragedVault();
        _deposit(s, user1, 2 * ONE);
        vm.prank(user1);
        s.repayDebt(ONE); // the 0.5 BTC the debt bought covers all $30k at $60k
        State memory st = _state(s);
        assertEq(st.borrowed, 0);
        assertEq(st.vaultBalance, 2 * ONE); // idle untouched
        assertEq(st.supplied, 5 * ONE); // collateral untouched
        assertEq(st.position, 5 * ONE);
        assertEq(st.targetBps, 10_000);
    }

    function test_RepayDebt_FromVaultBalanceAfterPurchased() public {
        LeverageStrategy s = _underwaterVault();
        _deposit(s, user1, 2 * ONE);
        vm.prank(user1);
        s.repayDebt(ONE); // 0.5 purchased ($25k) + 0.1 idle ($5k)
        State memory st = _state(s);
        assertEq(st.borrowed, 0);
        assertEq(st.vaultBalance, 19e7);
        assertEq(st.supplied, 5 * ONE);
        assertEq(vbtc.balanceOf(address(s)), 19e7); // the 0.1 sold was burned
    }

    function test_RepayDebt_FromSuppliedWhenVaultEmpty() public {
        LeverageStrategy s = _underwaterVault();
        vm.prank(user1);
        s.repayDebt(ONE); // 0.5 purchased ($25k) + 0.1 collateral ($5k)
        State memory st = _state(s);
        assertEq(st.borrowed, 0);
        assertEq(st.supplied, 49e7);
        assertEq(st.position, 49e7);
        assertEq(st.vaultBalance, 0);
    }

    function test_RevertWhen_RepayWithoutDebt() public {
        LeverageStrategy s = _leveragedVault();
        uint256 btcNeeded = _state(s).borrowed * ONE / (60_000 * ONE) + ONE;
        vm.startPrank(user1);
        s.repayDebt(btcNeeded);
        assertEq(_state(s).borrowed, 0);
        vm.expectRevert(bytes("NO_DEBT"));
        s.repayDebt(ONE);
        vm.stopPrank();
    }

    function test_RevertWhen_RepayExceedsBtc() public {
        LeverageStrategy s = _leveragedVault();
        State memory st = _state(s);
        vm.prank(user1);
        vm.expectRevert(bytes("INSUFFICIENT_BTC"));
        s.repayDebt(st.vaultBalance + st.supplied + ONE);
    }

    function test_RevertWhen_NonOwnerRepays() public {
        LeverageStrategy s = _leveragedVault();
        vm.prank(user2);
        vm.expectRevert(bytes("ONLY_OWNER"));
        s.repayDebt(ONE);
    }

    // --- Lifecycle (ported from scripts/test-integration.ts) ---

    function test_Lifecycle_DepositLeverageDeleverageExit() public {
        LeverageStrategy s = _fundedVault(user1, LeverageStrategy.Risk.High, 5 * ONE);
        _rebalance(s);
        _rebalance(s);
        assertEq(_state(s).targetBps, 12_000);

        _setBearish(); // 60k -> 50k
        s.rebalance();
        s.rebalance();
        State memory st = _state(s);
        assertEq(st.targetBps, 10_000);
        assertEq(st.borrowed, 0); // residual debt cleared by selling collateral at 1.0x

        vm.startPrank(user1);
        s.withdrawFromAave(st.supplied);
        s.withdraw(_state(s).vaultBalance);
        vm.stopPrank();

        st = _state(s);
        assertEq(st.vaultBalance, 0);
        assertEq(st.supplied, 0);
        assertEq(vbtc.balanceOf(address(s)), 0);
        // Bought 1 BTC at $60k with debt, sold at $50k: the $10k loss came out of the 5 BTC collateral.
        assertEq(vbtc.balanceOf(user1), 5 * ONE + 4.8e8);
    }
}
