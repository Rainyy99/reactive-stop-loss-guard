// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ScriptBase} from "./ScriptBase.sol";
import {ReactiveStopLoss} from "../src/reactive/ReactiveStopLoss.sol";

/// @notice Step 3 (Lasna, chain 5318007): deploy the ReactiveStopLoss RSC.
///         Its constructor subscribes to the oracle's PriceUpdated on Base
///         Sepolia (only runs the subscribe because block.chainid == Lasna).
///         The deployment carries RSC_FUND_WEI of lREACT so the contract holds
///         a balance the system can charge for subscription + callback.
/// @dev Required env: BASE_ORACLE, BASE_VAULT, TOKEN.
///      Optional env: ORIGIN_CHAIN_ID (default 84532), STOP_PRICE (default 1e18),
///      POSITION_ID (default 1), RSC_FUND_WEI (default 5e18 = 5 lREACT).
///      Run: forge script script/DeployReactive.s.sol --rpc-url lasna \
///             --broadcast --private-key $DEPLOYER_PRIVATE_KEY
contract DeployReactive is ScriptBase {
    function run() external {
        uint256 originChain = vm.envOr("ORIGIN_CHAIN_ID", uint256(84532));
        address oracle = vm.envAddress("BASE_ORACLE");
        address vault = vm.envAddress("BASE_VAULT");
        address token = vm.envAddress("TOKEN");
        uint256 stop = vm.envOr("STOP_PRICE", uint256(1e18));
        uint256 positionId = vm.envOr("POSITION_ID", uint256(1));
        uint256 fund = vm.envOr("RSC_FUND_WEI", uint256(5e18));

        vm.startBroadcast();
        new ReactiveStopLoss{value: fund}(originChain, oracle, vault, token, stop, positionId);
        vm.stopBroadcast();
    }
}
