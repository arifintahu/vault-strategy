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
                s.rebalance();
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
            if (bullish[i]) oracle.setEMAs(_usd(60_000), _usd(59_000), _usd(58_000), _usd(55_000));
            else _setBearish();
            s.rebalance();
            State memory st = _state(s);
            assertGe(st.targetBps, 10_000);
            assertLe(st.targetBps, maxBps);
            assertEq(st.borrowed, aave.borrowed(address(s)));
            assertEq(st.supplied, aave.supplied(address(s)));
        }
    }

    // --- Repay debt ---

    function _leveragedVault() internal returns (LeverageStrategy s) {
        s = _fundedVault(user1, LeverageStrategy.Risk.Medium, 5 * ONE);
        s.rebalance();
    }

    function test_RepayDebt_FromVaultBalance() public {
        LeverageStrategy s = _leveragedVault();
        _deposit(s, user1, 2 * ONE);
        uint256 debtBefore = _state(s).borrowed;
        vm.prank(user1);
        s.repayDebt(ONE);
        State memory st = _state(s);
        assertLt(st.borrowed, debtBefore);
        assertEq(st.vaultBalance, ONE);
    }

    function test_RepayDebt_FromSuppliedWhenVaultEmpty() public {
        LeverageStrategy s = _leveragedVault();
        State memory before = _state(s);
        vm.prank(user1);
        s.repayDebt(ONE);
        State memory st = _state(s);
        assertLt(st.borrowed, before.borrowed);
        assertLt(st.supplied, before.supplied);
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
        s.rebalance();
        s.rebalance();
        assertEq(_state(s).targetBps, 12_000);

        _setBearish();
        s.rebalance();
        s.rebalance();
        assertEq(_state(s).targetBps, 10_000);

        // Clear any residual debt, then exit completely.
        uint256 debt = _state(s).borrowed;
        uint256 sold = debt > 0 ? debt * ONE / (50_000 * ONE) + 1 : 0;
        vm.startPrank(user1);
        if (sold > 0) s.repayDebt(sold);
        uint256 supplied = _state(s).supplied;
        s.withdrawFromAave(supplied);
        s.withdraw(_state(s).vaultBalance);
        vm.stopPrank();

        State memory st = _state(s);
        assertEq(st.vaultBalance, 0);
        assertEq(st.supplied, 0);
        assertEq(st.borrowed, 0);
        // The demo sale is simulated: BTC "sold" by repayDebt leaves the accounting but its tokens stay in the vault.
        assertEq(vbtc.balanceOf(address(s)), sold);
    }
}
