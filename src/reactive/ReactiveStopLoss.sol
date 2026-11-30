// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IReactive} from "./IReactive.sol";
import {ISubscriptionService} from "./ISubscriptionService.sol";
import {ISystemContract} from "./ISystemContract.sol";

/// @title ReactiveStopLoss — the Reactive Smart Contract (Lasna side).
/// @notice Subscribes to the MockPriceOracle's `PriceUpdated` events on
///         Base Sepolia. On each price update it compares the price to the
///         configured stop threshold; on a breach it requests a callback to
///         `StopLossVault.executeStopLoss(address,uint256)` on Base Sepolia
///         via the system contract's `requestCallbackV_1_0`, exactly once.
///
///         Pattern notes (per dev.reactive.network/reactive-contracts):
///         - The system contract is at 0x8888...8888; `react()` is guarded to
///           its calls only (`onlySystem`).
///         - The subscription is created in the constructor, but ONLY when
///           actually deployed on Lasna (chain ID 5318007) — local/test
///           deployments skip it so unit tests never touch the system contract.
///         - Callbacks are requested via `requestCallbackV_1_0` (the current
///           API): the system contract emits `CallbackRequest` in the same
///           transaction, and that event is what the network picks up. The
///           legacy `Callback` event is still emitted for continuity with
///           explorers/tooling, but it is deprecated and is NOT what queues
///           the delivery (30 Nov self-audit, Bug #1).
///         - The callback payload's first argument is an `address` placeholder;
///           the network overwrites it with **this contract's own address**,
///           which is what the vault authorizes (30 Nov self-audit, Bug #2).
///         - CALLBACK_GAS_LIMIT is 500_000 — comfortably above the documented
///           100_000 minimum below which callback requests are silently
///           ignored (docs' Debugging page).
///         - The contract must hold reserves with the system contract
///           (`depositTo`) before its first event, or charges accrue as debt
///           and the contract goes quiet (round-1 lesson, DEPLOY-01).
contract ReactiveStopLoss is IReactive {
    ISubscriptionService internal constant SERVICE = ISubscriptionService(0x8888888888888888888888888888888888888888);
    ISystemContract internal constant SYSTEM = ISystemContract(0x8888888888888888888888888888888888888888);
    uint256 internal constant REACTIVE_IGNORE = 0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;
    uint256 public constant LASNA_CHAIN_ID = 5318007;
    uint64 public constant CALLBACK_GAS_LIMIT = 500_000;
    bytes32 public constant PRICE_UPDATED_TOPIC = keccak256("PriceUpdated(address,uint256,uint256)");

    uint256 public immutable originChainId; // Base Sepolia = 84532 (origin AND destination)
    address public immutable oracle;
    address public immutable vault;
    address public immutable token;
    uint256 public immutable stopPrice;
    uint256 public immutable positionId;

    /// @notice One-shot latch: after the stop fires once, later price updates
    ///         are ignored (the vault would reject a second execution anyway).
    bool public triggered;
    uint256 public lastPrice;
    uint256 public lastPriceTimestamp;

    event Triggered(uint256 positionId, uint256 price, uint256 timestamp);
    event NoBreach(uint256 price, uint256 timestamp);

    modifier onlySystem() {
        require(msg.sender == address(SERVICE), "caller not system contract");
        _;
    }

    constructor(
        uint256 originChainId_,
        address oracle_,
        address vault_,
        address token_,
        uint256 stopPrice_,
        uint256 positionId_
    ) payable {
        require(oracle_ != address(0) && vault_ != address(0) && token_ != address(0), "zero addr");
        require(stopPrice_ > 0, "stop zero");
        originChainId = originChainId_;
        oracle = oracle_;
        vault = vault_;
        token = token_;
        stopPrice = stopPrice_;
        positionId = positionId_;

        if (block.chainid == LASNA_CHAIN_ID) {
            // Real Lasna deployment: subscribe to PriceUpdated for our token.
            // topic_1 is the indexed token address, zero-padded to 32 bytes.
            SERVICE.subscribe(
                originChainId_, oracle_, uint256(PRICE_UPDATED_TOPIC), uint256(uint160(token_)), REACTIVE_IGNORE, REACTIVE_IGNORE
            );
        }
    }

    /// @notice Pure breach check, factored out for testability.
    function isBreached(uint256 price, uint256 stop) public pure returns (bool) {
        return price <= stop;
    }

    /// @inheritdoc IReactive
    function react(LogRecord calldata log) external override onlySystem {
        // Only our oracle's PriceUpdated for our token, from the origin chain.
        require(log.chain_id == originChainId, "wrong origin chain");
        require(log._contract == oracle, "wrong origin contract");
        require(log.topic_0 == uint256(PRICE_UPDATED_TOPIC), "wrong topic0");
        require(log.topic_1 == uint256(uint160(token)), "wrong token");

        (uint256 price, uint256 ts) = abi.decode(log.data, (uint256, uint256));
        lastPrice = price;
        lastPriceTimestamp = ts;

        if (triggered) return;
        if (!isBreached(price, stopPrice)) {
            emit NoBreach(price, ts);
            return;
        }

        triggered = true;
        emit Triggered(positionId, price, ts);
        bytes memory payload = abi.encodeWithSignature("executeStopLoss(address,uint256)", address(0), positionId);
        // Current API: ask the system contract to post the callback. This
        // makes the system contract emit `CallbackRequest` in this very
        // transaction — the record the network picks up for delivery.
        SYSTEM.requestCallbackV_1_0(
            ISystemContract.CallbackConfiguration_V_1_0({
                chainId: originChainId, recipient: vault, gasLimit: CALLBACK_GAS_LIMIT, payload: payload
            })
        );
        // Legacy event, kept for continuity only (deprecated; not what
        // queues the delivery).
        emit Callback(originChainId, vault, CALLBACK_GAS_LIMIT, payload);
    }
}
