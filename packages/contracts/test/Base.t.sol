// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import { Test } from "forge-std/Test.sol";
import { VaultBTC } from "../src/VaultBTC.sol";
import { MockAave, IPriceSource } from "../src/MockAave.sol";
import { OracleEMA } from "../src/OracleEMA.sol";
import { LeverageStrategy, IOracleEMA } from "../src/LeverageStrategy.sol";
import { StrategyFactory } from "../src/StrategyFactory.sol";

/// @dev Shared fixture: bullish oracle (price 60k > ema20 59k > ema50 58k > ema200 55k), all values 8 decimals.
abstract contract BaseTest is Test {
    uint256 internal constant ONE = 1e8; // 1 vBTC, $1 (8 decimals)

    VaultBTC internal vbtc;
    MockAave internal aave;
    OracleEMA internal oracle;
    StrategyFactory internal factory;

    address internal owner = address(this);
    address internal user1 = makeAddr("user1");
    address internal user2 = makeAddr("user2");
    address internal user3 = makeAddr("user3");

    function setUp() public virtual {
        // Faucet cooldown math assumes a realistic timestamp (lastFaucetRequest starts at 0).
        vm.warp(1_700_000_000);

        vbtc = new VaultBTC();
        oracle = new OracleEMA(_usd(60_000), _usd(59_000), _usd(58_000), _usd(55_000));
        aave = new MockAave(vbtc, IPriceSource(address(oracle)));
        factory = new StrategyFactory(vbtc, aave, IOracleEMA(address(oracle)));
        aave.setFactory(address(factory));

        vbtc.mint(user1, 10 * ONE);
        vbtc.mint(user2, 5 * ONE);
    }

    function _usd(uint256 dollars) internal pure returns (int256) {
        return int256(dollars * ONE);
    }

    function _setBearish() internal {
        oracle.setEMAs(_usd(50_000), _usd(55_000), _usd(58_000), _usd(60_000));
    }

    function _setBullish() internal {
        oracle.setEMAs(_usd(60_000), _usd(59_000), _usd(58_000), _usd(55_000));
    }

    /// @dev Leverage increases are rate-limited; step past the cooldown between them.
    function _rebalance(LeverageStrategy s) internal {
        vm.warp(block.timestamp + 1 hours);
        s.rebalance();
    }

    function _createVault(address user, LeverageStrategy.Risk risk) internal returns (LeverageStrategy) {
        vm.prank(user);
        return LeverageStrategy(factory.createVault(risk));
    }

    /// @dev Creates a vault for `user`, deposits `amount` and supplies all of it to Aave.
    function _fundedVault(address user, LeverageStrategy.Risk risk, uint256 amount)
        internal
        returns (LeverageStrategy strategy)
    {
        strategy = _createVault(user, risk);
        _deposit(strategy, user, amount);
        vm.prank(user);
        strategy.supplyToAave(amount);
    }

    function _deposit(LeverageStrategy strategy, address user, uint256 amount) internal {
        vm.startPrank(user);
        vbtc.approve(address(strategy), amount);
        strategy.deposit(amount);
        vm.stopPrank();
    }
}
