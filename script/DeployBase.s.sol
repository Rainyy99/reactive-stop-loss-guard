// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ScriptBase} from "./ScriptBase.sol";
import {MockToken} from "../src/MockToken.sol";
import {MockPriceOracle} from "../src/MockPriceOracle.sol";
import {StopLossVault} from "../src/StopLossVault.sol";

/// @notice Step 1 (Base Sepolia, chain 84532): deploy mock tokens, oracle, vault;
///         fund the vault's pair-token reserve; set the entry price; mint demo
///         position tokens to the demo user.
/// @dev Required env: DEPLOYER_ADDRESS (the demo user / RVM-ID address).
///      Optional env: CALLBACK_PROXY (default = real Base Sepolia callback proxy
///      0xa6eA49Ed671B8a4dfCDd34E36b7a75Ac79B8A5a6 from the Reactive docs),
///      RVM_ID (default = DEPLOYER_ADDRESS — the RVM ID is the RSC deployer's
///      address; confirm on Reactscan after the first live loop and rotate via
///      StopLossVault.setCallbackConfig if it differs),
///      INITIAL_PRICE (default 2e18), PAIR_RESERVE (default 1_000_000e18).
///      Run: forge script script/DeployBase.s.sol --rpc-url base_sepolia \
///             --broadcast --private-key $DEPLOYER_PRIVATE_KEY
///      Deployed addresses land in broadcast/DeployBase.s.sol/84532/run-latest.json.
contract DeployBase is ScriptBase {
    address internal constant BASE_SEPOLIA_CALLBACK_PROXY = 0xa6eA49Ed671B8a4dfCDd34E36b7a75Ac79B8A5a6;

    function run() external {
        address demoUser = vm.envAddress("DEPLOYER_ADDRESS");
        address proxy = vm.envOr("CALLBACK_PROXY", BASE_SEPOLIA_CALLBACK_PROXY);
        address rvmId = vm.envOr("RVM_ID", demoUser);
        uint256 initialPrice = vm.envOr("INITIAL_PRICE", uint256(2e18));
        uint256 reserve = vm.envOr("PAIR_RESERVE", uint256(1_000_000e18));

        vm.startBroadcast();
        MockToken token = new MockToken("Mock TokenX", "mTKX");
        MockToken pair = new MockToken("Mock USD", "mUSD");
        MockPriceOracle oracle = new MockPriceOracle();
        StopLossVault vault = new StopLossVault(address(oracle), proxy, rvmId);
        pair.mint(address(vault), reserve); // mock-swap liquidity
        token.mint(demoUser, 1_000e18); // demo user's position funds
        oracle.setPrice(address(token), initialPrice); // emits the first PriceUpdated
        vm.stopBroadcast();
    }
}
