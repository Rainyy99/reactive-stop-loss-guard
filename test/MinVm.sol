// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Minimal Foundry cheatcode interface + assertion helpers, self-authored
///         so this project needs no external test library. Cheatcodes are
///         selector-based calls to the well-known cheatcode address; declaring
///         the subset we use here is enough for forge to execute them.
interface Vm {
    function prank(address msgSender) external;
    function etch(address target, bytes calldata newRuntimeBytecode) external;
    function warp(uint256 newTimestamp) external;
    function deal(address account, uint256 newBalance) external;
    function expectRevert() external;
    function expectEmit(bool checkTopic1, bool checkTopic2, bool checkTopic3, bool checkData, address emitter) external;
    function startBroadcast() external;
    function stopBroadcast() external;
    function envAddress(string calldata name) external returns (address);
    function envUint(string calldata name) external returns (uint256);
    function envOr(string calldata name, address defaultValue) external returns (address);
    function envOr(string calldata name, uint256 defaultValue) external returns (uint256);
}

abstract contract MinTest {
    Vm internal constant vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    function assertTrue(bool cond, string memory msg_) internal pure {
        if (!cond) revert(msg_);
    }

    function assertFalse(bool cond, string memory msg_) internal pure {
        if (cond) revert(msg_);
    }

    function assertEq(uint256 a, uint256 b, string memory msg_) internal pure {
        if (a != b) revert(msg_);
    }

    function assertEq(address a, address b, string memory msg_) internal pure {
        if (a != b) revert(msg_);
    }

    function assertEq(bytes memory a, bytes memory b, string memory msg_) internal pure {
        if (keccak256(a) != keccak256(b)) revert(msg_);
    }
}
