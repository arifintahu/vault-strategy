// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import { BaseTest } from "./Base.t.sol";
import { LeverageStrategy } from "../src/LeverageStrategy.sol";

contract StrategyFactoryTest is BaseTest {
    event VaultCreated(address indexed owner, address indexed vault, LeverageStrategy.Risk risk, uint256 vaultIndex);

    function test_Deployment() public view {
        assertEq(address(factory.vaultBTC()), address(vbtc));
        assertEq(address(factory.aave()), address(aave));
        assertEq(address(factory.oracle()), address(oracle));
        assertEq(factory.totalVaults(), 0);
    }

    function test_CreateVault_SetsOwnerAndRisk() public {
        LeverageStrategy.Risk[3] memory tiers =
            [LeverageStrategy.Risk.Low, LeverageStrategy.Risk.Medium, LeverageStrategy.Risk.High];
        for (uint256 i; i < tiers.length; ++i) {
            LeverageStrategy strategy = _createVault(user1, tiers[i]);
            assertEq(strategy.owner(), user1);
            (,,,,,,, LeverageStrategy.Risk risk) = strategy.getVaultState();
            assertEq(uint8(risk), uint8(tiers[i]));
        }
        assertEq(factory.totalVaults(), 3);
        assertEq(factory.getVaultsByOwner(user1).length, 3);
    }

    function test_CreateVault_EmitsEvent() public {
        vm.expectEmit(true, false, false, true, address(factory));
        emit VaultCreated(user1, address(0), LeverageStrategy.Risk.Medium, 0);
        vm.prank(user1);
        factory.createVault(LeverageStrategy.Risk.Medium);
    }

    function test_CreateVault_IndependentPerUser() public {
        address v1 = address(_createVault(user1, LeverageStrategy.Risk.Low));
        address v2 = address(_createVault(user2, LeverageStrategy.Risk.Medium));
        address v3 = address(_createVault(user3, LeverageStrategy.Risk.High));
        assertTrue(v1 != v2 && v2 != v3 && v1 != v3);
        assertEq(factory.getVaultsByOwner(user1).length, 1);
        assertEq(factory.getVaultsByOwner(user2).length, 1);
        assertEq(factory.getVaultsByOwner(user3).length, 1);
    }

    function test_GetVaultsByOwner() public {
        _createVault(user1, LeverageStrategy.Risk.Low);
        _createVault(user1, LeverageStrategy.Risk.Medium);
        _createVault(user2, LeverageStrategy.Risk.High);
        assertEq(factory.getVaultsByOwner(user1).length, 2);
        assertEq(factory.getVaultsByOwner(user2).length, 1);
        assertEq(factory.getVaultsByOwner(user3).length, 0);
    }

    function test_TotalVaults_Increments() public {
        for (uint256 i = 1; i <= 3; ++i) {
            _createVault(user1, LeverageStrategy.Risk.Low);
            assertEq(factory.totalVaults(), i);
        }
    }

    function test_AllVaults_InOrder() public {
        address v0 = address(_createVault(user1, LeverageStrategy.Risk.Low));
        address v1 = address(_createVault(user2, LeverageStrategy.Risk.Medium));
        assertEq(factory.allVaults(0), v0);
        assertEq(factory.allVaults(1), v1);
    }

    function test_RevertWhen_NonOwnerDeposits() public {
        LeverageStrategy strategy = _createVault(user1, LeverageStrategy.Risk.Medium);
        vm.startPrank(user2);
        vbtc.approve(address(strategy), ONE);
        vm.expectRevert(bytes("ONLY_OWNER"));
        strategy.deposit(ONE);
        vm.stopPrank();
    }

    function test_VaultDependencies() public {
        LeverageStrategy strategy = _createVault(user1, LeverageStrategy.Risk.Medium);
        assertEq(address(strategy.vaultBTC()), address(vbtc));
        assertEq(address(strategy.aave()), address(aave));
        assertEq(address(strategy.oracle()), address(oracle));
    }

    function test_RiskConfig() public {
        LeverageStrategy strategy = _createVault(user1, LeverageStrategy.Risk.Low);
        (uint16 lowMax, uint16 lowStep) = strategy.riskCfg(LeverageStrategy.Risk.Low);
        (uint16 midMax, uint16 midStep) = strategy.riskCfg(LeverageStrategy.Risk.Medium);
        (uint16 highMax, uint16 highStep) = strategy.riskCfg(LeverageStrategy.Risk.High);
        assertEq(lowMax, 11_000);
        assertEq(lowStep, 500);
        assertEq(midMax, 13_000);
        assertEq(midStep, 1000);
        assertEq(highMax, 15_000);
        assertEq(highStep, 1000);
    }

    function test_CreateVault_GasBound() public {
        vm.prank(user1);
        uint256 gasBefore = gasleft();
        factory.createVault(LeverageStrategy.Risk.Medium);
        assertLt(gasBefore - gasleft(), 5_000_000);
    }
}
