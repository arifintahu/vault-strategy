// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import { BaseTest } from "./Base.t.sol";
import { OracleEMA } from "../src/OracleEMA.sol";

contract OracleEMATest is BaseTest {
    event Update(int256 price, int256 ema20, int256 ema50, int256 ema200, uint256 timestamp);

    function test_InitialValues() public view {
        (int256 price, int256 ema20, int256 ema50, int256 ema200) = oracle.get();
        assertEq(price, _usd(60_000));
        assertEq(ema20, _usd(59_000));
        assertEq(ema50, _usd(58_000));
        assertEq(ema200, _usd(55_000));
        assertEq(oracle.owner(), owner);
        assertGt(oracle.lastUpdate(), 0);
    }

    function test_SetEMAs() public {
        oracle.setEMAs(_usd(65_000), _usd(63_000), _usd(61_000), _usd(58_000));
        (int256 price, int256 ema20, int256 ema50, int256 ema200) = oracle.get();
        assertEq(price, _usd(65_000));
        assertEq(ema20, _usd(63_000));
        assertEq(ema50, _usd(61_000));
        assertEq(ema200, _usd(58_000));
    }

    function test_SetEMAs_EmitsUpdate() public {
        vm.expectEmit(address(oracle));
        emit Update(_usd(65_000), _usd(63_000), _usd(61_000), _usd(58_000), block.timestamp);
        oracle.setEMAs(_usd(65_000), _usd(63_000), _usd(61_000), _usd(58_000));
    }

    function test_SetEMAs_UpdatesTimestamp() public {
        uint256 before = oracle.lastUpdate();
        vm.warp(block.timestamp + 100);
        oracle.setEMAs(_usd(65_000), _usd(63_000), _usd(61_000), _usd(58_000));
        assertGt(oracle.lastUpdate(), before);
    }

    function test_RevertWhen_NotOwner() public {
        vm.prank(user1);
        vm.expectRevert(bytes("ONLY_OWNER"));
        oracle.setEMAs(_usd(65_000), _usd(63_000), _usd(61_000), _usd(58_000));
    }

    function test_RevertWhen_PriceNotPositive() public {
        vm.expectRevert(bytes("INVALID_PRICE"));
        oracle.setEMAs(0, _usd(63_000), _usd(61_000), _usd(58_000));
        vm.expectRevert(bytes("INVALID_PRICE"));
        oracle.setEMAs(-1, _usd(63_000), _usd(61_000), _usd(58_000));
    }

    function test_RevertWhen_EmaNotPositive() public {
        vm.expectRevert(bytes("INVALID_PRICE"));
        oracle.setEMAs(_usd(65_000), 0, _usd(61_000), _usd(58_000));
        vm.expectRevert(bytes("INVALID_PRICE"));
        oracle.setEMAs(_usd(65_000), _usd(63_000), -1, _usd(58_000));
        vm.expectRevert(bytes("INVALID_PRICE"));
        oracle.setEMAs(_usd(65_000), _usd(63_000), _usd(61_000), 0);
    }

    function test_Signal_StrongBullish() public view {
        assertEq(oracle.getSignal(), 2);
        assertTrue(oracle.isBullish());
        assertFalse(oracle.isBearish());
    }

    function test_Signal_Bullish() public {
        oracle.setEMAs(_usd(59_000), _usd(58_000), _usd(57_000), _usd(60_000));
        assertEq(oracle.getSignal(), 1);
    }

    function test_Signal_Neutral() public {
        oracle.setEMAs(_usd(58_000), _usd(59_000), _usd(57_000), _usd(56_000));
        assertEq(oracle.getSignal(), 0);
    }

    function test_Signal_Bearish() public {
        oracle.setEMAs(_usd(56_000), _usd(58_000), _usd(59_000), _usd(55_000));
        assertEq(oracle.getSignal(), -1);
    }

    function test_Signal_StrongBearish() public {
        _setBearish();
        assertEq(oracle.getSignal(), -2);
        assertTrue(oracle.isBearish());
        assertFalse(oracle.isBullish());
    }

    function test_Signal_NeutralWhenAllEqual() public {
        oracle.setEMAs(_usd(60_000), _usd(60_000), _usd(60_000), _usd(60_000));
        assertEq(oracle.getSignal(), 0);
    }

    function test_Signal_LargePrice() public {
        OracleEMA big = new OracleEMA(_usd(1_000_000), _usd(900_000), _usd(800_000), _usd(700_000));
        (int256 price,,,) = big.get();
        assertEq(price, _usd(1_000_000));
        assertEq(big.getSignal(), 2);
    }

    /// Regression (audit H-3): one update can move the price at most 20%.
    function test_PriceDeviationBound() public {
        oracle.setEMAs(_usd(72_000), _usd(59_000), _usd(58_000), _usd(55_000)); // +20% allowed
        vm.expectRevert(bytes("PRICE_DEVIATION"));
        oracle.setEMAs(_usd(86_401), _usd(59_000), _usd(58_000), _usd(55_000)); // > +20%
        oracle.setEMAs(_usd(57_600), _usd(59_000), _usd(58_000), _usd(55_000)); // -20% allowed
        vm.expectRevert(bytes("PRICE_DEVIATION"));
        oracle.setEMAs(_usd(1000), _usd(2000), _usd(3000), _usd(4000)); // the PoC's $1k post
    }

    function testFuzz_PriceDeviationBound(uint256 next) public {
        next = bound(next, 1, 200_000 * ONE);
        uint256 prev = 60_000 * ONE;
        uint256 diff = next > prev ? next - prev : prev - next;
        if (diff * 10_000 > prev * 2000) vm.expectRevert(bytes("PRICE_DEVIATION"));
        oracle.setEMAs(int256(next), _usd(59_000), _usd(58_000), _usd(55_000));
    }

    function test_Signal_SmallDifferences() public {
        // 60000.01 > 60000.00 > 59999.99 > 59999.98
        oracle.setEMAs(6_000_001_000_000, 6_000_000_000_000, 5_999_999_000_000, 5_999_998_000_000);
        assertEq(oracle.getSignal(), 2);
    }

    /// Signal is always within [-2, 2] and agrees with the isBullish/isBearish helpers.
    function testFuzz_SignalConsistent(uint64 p, uint64 e20, uint64 e50, uint64 e200) public {
        vm.assume(p > 0 && e20 > 0 && e50 > 0 && e200 > 0);
        OracleEMA o =
            new OracleEMA(int256(uint256(p)), int256(uint256(e20)), int256(uint256(e50)), int256(uint256(e200)));
        int8 signal = o.getSignal();
        assertGe(signal, -2);
        assertLe(signal, 2);
        assertEq(signal > 0, o.isBullish());
        assertEq(signal < 0, o.isBearish());
    }
}
