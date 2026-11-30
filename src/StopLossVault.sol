// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {MockToken} from "./MockToken.sol";
import {MockPriceOracle} from "./MockPriceOracle.sol";

/// @title StopLossVault — position vault with a Reactive-callback stop-loss (Base Sepolia side).
/// @notice A user deposits a mock token and sets a stop price. When the price
///         breaches the stop, the ReactiveStopLoss contract on Lasna requests a
///         callback; the callback is delivered to this vault by the Base Sepolia
///         callback proxy, calling `executeStopLoss(rvmId, positionId)`.
///         Authentication is two-factor, per the Reactive callback pattern:
///           1. `msg.sender` must be the chain's callback proxy, and
///           2. the first payload argument — overwritten by the network with the
///              RSC's RVM ID — must equal `authorizedRvmId`.
///         The "swap" is a mock: the vault holds a pair-token liquidity reserve
///         and pays the user `amount * oraclePrice / 1e18` of pair token, which
///         models an exit into the pair/stable at the oracle price. The sold
///         token stays in the vault (the mock counterparty side).
///         Execution is one-shot: a position can be stopped out exactly once.
contract StopLossVault {
    struct Position {
        address user;
        address token;
        address pairToken;
        uint256 amount;
        uint256 stopPrice;
        bool active;
        uint256 openedAt; // timestamp — Base Sepolia timing is timestamp-based
    }

    address public owner;
    MockPriceOracle public immutable oracle;
    address public callbackProxy;
    address public authorizedRvmId;

    mapping(uint256 => Position) public positions;
    uint256 public nextPositionId = 1;

    event PositionOpened(
        uint256 indexed positionId, address indexed user, address token, address pairToken, uint256 amount, uint256 stopPrice
    );
    event StopLossExecuted(
        uint256 indexed positionId,
        address indexed user,
        address token,
        uint256 amountIn,
        address pairToken,
        uint256 amountOut,
        uint256 executionPrice,
        uint256 timestamp
    );
    event CallbackConfigUpdated(address callbackProxy, address authorizedRvmId);

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    constructor(address oracle_, address callbackProxy_, address authorizedRvmId_) {
        require(oracle_ != address(0), "zero oracle");
        owner = msg.sender;
        oracle = MockPriceOracle(oracle_);
        callbackProxy = callbackProxy_;
        authorizedRvmId = authorizedRvmId_;
    }

    /// @notice Owner may rotate the proxy / RVM ID (e.g. after the RSC is deployed
    ///         and its real RVM ID is read from Reactscan).
    function setCallbackConfig(address callbackProxy_, address authorizedRvmId_) external onlyOwner {
        callbackProxy = callbackProxy_;
        authorizedRvmId = authorizedRvmId_;
        emit CallbackConfigUpdated(callbackProxy_, authorizedRvmId_);
    }

    /// @notice Open a stop-loss position. Caller must have approved the vault
    ///         to spend `amount` of `token`.
    function openPosition(address token, address pairToken, uint256 amount, uint256 stopPrice)
        external
        returns (uint256 positionId)
    {
        require(amount > 0, "amount zero");
        require(stopPrice > 0, "stop zero");
        require(token != address(0) && pairToken != address(0), "zero token");
        MockToken(token).transferFrom(msg.sender, address(this), amount);
        positionId = nextPositionId++;
        positions[positionId] = Position({
            user: msg.sender,
            token: token,
            pairToken: pairToken,
            amount: amount,
            stopPrice: stopPrice,
            active: true,
            openedAt: block.timestamp
        });
        emit PositionOpened(positionId, msg.sender, token, pairToken, amount, stopPrice);
    }

    /// @notice Callback entry point. The `rvmId` argument is a placeholder in the
    ///         RSC's payload; the Reactive Network overwrites it with the RSC's
    ///         RVM ID before delivery, and the callback proxy is the caller.
    function executeStopLoss(address rvmId, uint256 positionId) external {
        require(msg.sender == callbackProxy, "caller not callback proxy");
        require(rvmId == authorizedRvmId, "rvm id mismatch");
        Position storage p = positions[positionId];
        require(p.active, "position not active");
        uint256 price = oracle.getPrice(p.token);
        require(price > 0, "no price");
        // Defense in depth: even an authenticated callback cannot execute
        // above the stop — the breach is re-verified against the live oracle.
        require(price <= p.stopPrice, "stop not breached");

        p.active = false; // one-shot: mark closed before paying out
        uint256 amountOut = (p.amount * price) / 1e18;
        require(MockToken(p.pairToken).transfer(p.user, amountOut), "payout failed");
        emit StopLossExecuted(positionId, p.user, p.token, p.amount, p.pairToken, amountOut, price, block.timestamp);
    }
}
