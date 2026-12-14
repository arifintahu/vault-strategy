// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import { Script, console } from "forge-std/Script.sol";
import { OracleEMA } from "../src/OracleEMA.sol";

/// @notice Moves the demo oracle into a market scenario so rebalances can be exercised.
/// Reads the oracle address from deployments/<chainId>.json. Must be sent by the oracle owner (the deployer).
///
///   forge script script/SetOracle.s.sol:SetOracleScript --sig "run(string)" bearish \
///     --rpc-url localhost --private-key <key> --broadcast
///
/// Scenarios: strong-bullish, bullish, neutral, bearish, strong-bearish.
contract SetOracleScript is Script {
    function run(string calldata scenario) external {
        (int256 price, int256 ema20, int256 ema50, int256 ema200) = _preset(keccak256(bytes(scenario)));
        string memory path = string.concat(vm.projectRoot(), "/deployments/", vm.toString(block.chainid), ".json");
        OracleEMA oracle = OracleEMA(vm.parseJsonAddress(vm.readFile(path), ".oracleEMA"));

        vm.broadcast();
        oracle.setEMAs(price, ema20, ema50, ema200);

        console.log("Oracle set to", scenario);
        console.logInt(oracle.getSignal());
    }

    function _preset(bytes32 s) internal pure returns (int256, int256, int256, int256) {
        if (s == keccak256("strong-bullish")) return (60_000e8, 59_000e8, 58_000e8, 55_000e8);
        if (s == keccak256("bullish")) return (59_000e8, 58_000e8, 57_000e8, 60_000e8);
        if (s == keccak256("neutral")) return (58_000e8, 59_000e8, 57_000e8, 56_000e8);
        if (s == keccak256("bearish")) return (56_000e8, 58_000e8, 59_000e8, 55_000e8);
        if (s == keccak256("strong-bearish")) return (50_000e8, 55_000e8, 58_000e8, 60_000e8);
        revert("UNKNOWN_SCENARIO");
    }
}
