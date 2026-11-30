// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Minimal system-contract interface for callback requests (current API).
/// @notice Mirrors the current official docs (dev.reactive.network/reactive-contracts,
///         "Requesting Callbacks", crawled 30 Nov 2026). The system contract lives
///         at 0x8888888888888888888888888888888888888888 on Lasna and mainnet.
///         `requestCallbackV_1_0` is the supported way to request a callback: the
///         system contract emits `CallbackRequest` in the same transaction, and
///         that event is what the network picks up to submit the destination
///         transaction. (Emitting an `IReactive.Callback` event from the reactive
///         contract itself is the deprecated legacy path — see the 30 Nov
///         self-audit in DEPLOY-01.md, Bug #1.)
interface ISystemContract {
    enum CallbackVersion {
        V_1_0
    }

    struct CallbackConfiguration_V_1_0 {
        uint256 chainId; // destination network
        address recipient; // target contract on the destination chain
        uint64 gasLimit; // execution gas limit on the destination chain
        bytes payload; // ABI-encoded function call; first arg must be an
        // `address` placeholder (address(0)) — the network overwrites its
        // first 160 bits with the requesting reactive contract's address.
    }

    event CallbackRequest(
        uint256 indexed chainId, address indexed sender, address indexed recipient, CallbackVersion version, bytes configuration
    );

    function requestCallbackV_1_0(CallbackConfiguration_V_1_0 memory config_) external;

    /// @notice Credits `contract_`'s reserves from the caller's balance.
    ///         Reserves are drawn on before debt accrues; a contract with
    ///         neither reserves nor balance goes quiet (docs, Economy).
    function depositTo(address contract_) external payable;
}
