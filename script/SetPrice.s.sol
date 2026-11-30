// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ScriptBase} from "./ScriptBase.sol";
import {MockPriceOracle} from "../src/MockPriceOracle.sol";

/// @notice Step 4 / demo trigger (Base Sepolia): move the price. Setting it at
///         or below the stop emits PriceUpdated, which starts the reactive
///         loop: RSC react() on Lasna -> callback -> vault stop-loss execution.
/// @dev Required env: ORACLE, TOKEN, NEW_PRICE (1e18-scaled; e.g. 0.8e18 = 800000000000000000).
contract SetPrice is ScriptBase {
    function run() external {
        address oracle = vm.envAddress("ORACLE");
        address token = vm.envAddress("TOKEN");
        uint256 newPrice = vm.envUint("NEW_PRICE");

        vm.startBroadcast();
        MockPriceOracle(oracle).setPrice(token, newPrice);
        vm.stopBroadcast();
    }
}
