// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ScriptBase} from "./ScriptBase.sol";
import {MockToken} from "../src/MockToken.sol";
import {StopLossVault} from "../src/StopLossVault.sol";

/// @notice Step 2 (Base Sepolia): the demo user opens the stop-loss position.
///         Run as the demo user (same key as DEPLOYER). The first position on a
///         fresh vault gets positionId = 1 — pass that to DeployReactive.
/// @dev Required env: VAULT, TOKEN, PAIR. Optional: AMOUNT (default 100e18),
///      STOP_PRICE (default 1e18).
contract OpenPosition is ScriptBase {
    function run() external {
        address vault = vm.envAddress("VAULT");
        address token = vm.envAddress("TOKEN");
        address pair = vm.envAddress("PAIR");
        uint256 amount = vm.envOr("AMOUNT", uint256(100e18));
        uint256 stop = vm.envOr("STOP_PRICE", uint256(1e18));

        vm.startBroadcast();
        MockToken(token).approve(vault, amount);
        StopLossVault(vault).openPosition(token, pair, amount, stop);
        vm.stopBroadcast();
    }
}
