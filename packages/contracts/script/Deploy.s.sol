// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import { Script, console } from "forge-std/Script.sol";
import { VaultBTC } from "../src/VaultBTC.sol";
import { MockAave, IPriceSource } from "../src/MockAave.sol";
import { OracleEMA } from "../src/OracleEMA.sol";
import { IOracleEMA } from "../src/LeverageStrategy.sol";
import { StrategyFactory } from "../src/StrategyFactory.sol";

/// @notice Deploys VaultBTC → OracleEMA → MockAave → StrategyFactory, links the pool to the factory and records
/// the addresses.
/// Writes deployments/<chainId>.json; on the local chain (31337) also deployments/31337.env for the web app.
///
///   forge script script/Deploy.s.sol:DeployScript --rpc-url localhost --private-key <key> --broadcast
contract DeployScript is Script {
    // Initial oracle state, 8 decimals: price 60k above every EMA (strong bullish).
    int256 internal constant PRICE = 60_000e8;
    int256 internal constant EMA20 = 59_000e8;
    int256 internal constant EMA50 = 58_000e8;
    int256 internal constant EMA200 = 55_000e8;
    uint256 internal constant DEPLOYER_MINT = 10e8; // 10 vBTC for demo use

    function run() external {
        uint256 startBlock = block.number;
        vm.startBroadcast();
        (, address deployer,) = vm.readCallers();

        VaultBTC vbtc = new VaultBTC();
        OracleEMA oracle = new OracleEMA(PRICE, EMA20, EMA50, EMA200);
        MockAave aave = new MockAave(vbtc, IPriceSource(address(oracle)));
        StrategyFactory factory = new StrategyFactory(vbtc, aave, IOracleEMA(address(oracle)));
        aave.setFactory(address(factory));
        vbtc.mint(deployer, DEPLOYER_MINT);

        vm.stopBroadcast();

        console.log("VaultBTC:        ", address(vbtc));
        console.log("MockAave:        ", address(aave));
        console.log("OracleEMA:       ", address(oracle));
        console.log("StrategyFactory: ", address(factory));

        _record(deployer, startBlock, address(vbtc), address(aave), address(oracle), address(factory));
    }

    function _record(address deployer, uint256 startBlock, address vbtc, address aave, address oracle, address factory)
        internal
    {
        string memory network = vm.envOr("NETWORK", string("local"));
        string memory key = "deployment";
        vm.serializeString(key, "network", network);
        vm.serializeUint(key, "chainId", block.chainid);
        vm.serializeUint(key, "startBlock", startBlock);
        vm.serializeAddress(key, "deployer", deployer);
        vm.serializeAddress(key, "vaultBTC", vbtc);
        vm.serializeAddress(key, "mockAave", aave);
        vm.serializeAddress(key, "oracleEMA", oracle);
        string memory json = vm.serializeAddress(key, "strategyFactory", factory);

        string memory base = string.concat(vm.projectRoot(), "/deployments/", vm.toString(block.chainid));
        vm.writeJson(json, string.concat(base, ".json"));

        if (block.chainid == 31_337) {
            string memory env = string.concat(
                "VITE_VAULT_BTC_ADDRESS=",
                vm.toString(vbtc),
                "\nVITE_MOCK_AAVE_ADDRESS=",
                vm.toString(aave),
                "\nVITE_ORACLE_EMA_ADDRESS=",
                vm.toString(oracle),
                "\nVITE_STRATEGY_FACTORY_ADDRESS=",
                vm.toString(factory),
                "\n"
            );
            vm.writeFile(string.concat(base, ".env"), env);
        }
    }
}
