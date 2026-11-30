// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Minimal IReactive interface (self-authored for this project).
/// @notice Signatures mirror the official Reactive Network reactive-lib v0.2.0
///         `IReactive` interface and the docs at dev.reactive.network/reactive-contracts:
///         the network delivers matching origin-chain logs to `react(LogRecord)`.
///         A reactive contract requests a destination-chain callback via the
///         system contract's `requestCallbackV_1_0` (see ISystemContract);
///         emitting the `Callback` event below is the deprecated legacy path.
///         The first 160 bits of the callback payload (its first `address`
///         argument) are overwritten by the network with the requesting
///         reactive contract's own address, which is how the destination
///         authenticates it.
interface IReactive {
    struct LogRecord {
        uint256 chain_id;
        address _contract;
        uint256 topic_0;
        uint256 topic_1;
        uint256 topic_2;
        uint256 topic_3;
        bytes data;
        uint256 block_number;
        uint256 op_code;
        uint256 block_hash;
        uint256 tx_hash;
        uint256 log_index;
    }

    event Callback(uint256 indexed chain_id, address indexed _contract, uint64 indexed gas_limit, bytes payload);

    /// @notice Entry point for handling new event notifications.
    function react(LogRecord calldata log) external;
}
