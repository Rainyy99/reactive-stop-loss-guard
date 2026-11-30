// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title MockPriceOracle — owner-settable price feed (Base Sepolia side).
/// @notice Price convention: pair-token (stable) value of 1 whole token,
///         scaled by 1e18. E.g. price = 2e18 means 1 token = 2 pair tokens.
///         Every `setPrice` emits `PriceUpdated` — this event is the ORIGIN
///         event the Reactive Stop-Loss contract subscribes to on Lasna.
///         The timestamp is emitted explicitly because on Base Sepolia
///         (200 ms blocks) all timing must use timestamps, not block counts.
contract MockPriceOracle {
    address public owner;

    mapping(address => uint256) public prices;

    event PriceUpdated(address indexed token, uint256 price, uint256 timestamp);
    event OwnershipTransferred(address indexed from, address indexed to);

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    constructor() {
        owner = msg.sender;
    }

    function setPrice(address token, uint256 price) external onlyOwner {
        require(price > 0, "price zero");
        prices[token] = price;
        emit PriceUpdated(token, price, block.timestamp);
    }

    function getPrice(address token) external view returns (uint256) {
        return prices[token];
    }

    function transferOwnership(address to) external onlyOwner {
        require(to != address(0), "zero addr");
        emit OwnershipTransferred(owner, to);
        owner = to;
    }
}
