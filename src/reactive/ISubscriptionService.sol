// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Minimal subscription-service interface for the Reactive system contract.
/// @notice Signature mirrors the official reactive-lib v0.2.0 `ISubscriptionService`.
///         The system contract lives at 0x8888888888888888888888888888888888888888
///         on both Reactive mainnet and the Lasna testnet. A topic value of
///         REACTIVE_IGNORE acts as a wildcard for that topic position.
interface ISubscriptionService {
    function subscribe(
        uint256 chain_id,
        address _contract,
        uint256 topic_0,
        uint256 topic_1,
        uint256 topic_2,
        uint256 topic_3
    ) external;

    function unsubscribe(
        uint256 chain_id,
        address _contract,
        uint256 topic_0,
        uint256 topic_1,
        uint256 topic_2,
        uint256 topic_3
    ) external;
}
