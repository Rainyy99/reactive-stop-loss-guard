// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ISystemContract} from "../src/reactive/ISystemContract.sol";

/// @notice Test double for the Reactive system contract (0x8888...8888).
///         Tests `vm.etch` this contract's runtime code onto the real system
///         address, so calls the RSC makes to the system contract land here
///         and are recorded in the etched address's storage, where the test
///         can read them back through this same ABI.
///         It also accepts subscribe/unsubscribe so a Lasna-chainid
///         deployment path would not revert against it.
contract MockSystemContract {
    uint256 public requestCount;
    uint256 public lastChainId;
    address public lastRecipient;
    uint64 public lastGasLimit;
    bytes public lastPayload;
    uint256 public subscribeCount;

    function requestCallbackV_1_0(ISystemContract.CallbackConfiguration_V_1_0 memory config_) external {
        requestCount += 1;
        lastChainId = config_.chainId;
        lastRecipient = config_.recipient;
        lastGasLimit = config_.gasLimit;
        lastPayload = config_.payload;
    }

    function subscribe(uint256, address, uint256, uint256, uint256, uint256) external {
        subscribeCount += 1;
    }

    function unsubscribe(uint256, address, uint256, uint256, uint256, uint256) external {}

    function depositTo(address) external payable {}
}
