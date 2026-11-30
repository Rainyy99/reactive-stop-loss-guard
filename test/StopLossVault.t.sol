// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {MinTest} from "./MinVm.sol";
import {MockToken} from "../src/MockToken.sol";
import {MockPriceOracle} from "../src/MockPriceOracle.sol";
import {StopLossVault} from "../src/StopLossVault.sol";

/// @notice Vault + oracle behavior: authorization, one-shot execution, and the
///         mock swap paying out at the live oracle price.
contract StopLossVaultTest is MinTest {
    // Identical signature to StopLossVault.StopLossExecuted, redeclared so the
    // test can emit the expected log for vm.expectEmit.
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

    address internal constant SYSTEM_PROXY = address(0xCA11); // stands in for the Base Sepolia callback proxy
    address internal constant RVM_ID = address(0xBEEF); // stands in for the RSC's RVM ID
    address internal user = address(0xA11CE);
    address internal stranger = address(0xBAD);

    MockToken internal token; // volatile position token
    MockToken internal pair; // stable pair token
    MockPriceOracle internal oracle;
    StopLossVault internal vault;
    uint256 internal positionId;

    function setUp() public {
        token = new MockToken("Mock TokenX", "mTKX");
        pair = new MockToken("Mock USD", "mUSD");
        oracle = new MockPriceOracle();
        vault = new StopLossVault(address(oracle), SYSTEM_PROXY, RVM_ID);

        // Liquidity reserve for the mock swap + a user position of 100 mTKX.
        pair.mint(address(vault), 1_000_000e18);
        token.mint(user, 100e18);
        oracle.setPrice(address(token), 2e18); // entry price: 1 mTKX = 2 mUSD

        vm.prank(user);
        token.approve(address(vault), 100e18);
        vm.prank(user);
        positionId = vault.openPosition(address(token), address(pair), 100e18, 1e18); // stop at 1.00
    }

    function test_PositionOpened() public {
        (address u, , , uint256 amount, uint256 stop, bool active, ) = vault.positions(positionId);
        assertEq(u, user, "wrong user");
        assertEq(amount, 100e18, "wrong amount");
        assertEq(stop, 1e18, "wrong stop");
        assertTrue(active, "should be active");
        assertEq(token.balanceOf(address(vault)), 100e18, "vault should hold the tokens");
    }

    function test_CallbackRejectsUnauthorizedCaller() public {
        oracle.setPrice(address(token), 0.8e18);
        vm.prank(stranger);
        vm.expectRevert();
        vault.executeStopLoss(RVM_ID, positionId);
    }

    function test_CallbackRejectsWrongRvmId() public {
        oracle.setPrice(address(token), 0.8e18);
        vm.prank(SYSTEM_PROXY);
        vm.expectRevert();
        vault.executeStopLoss(stranger, positionId); // right proxy, wrong RVM ID
    }

    function test_CallbackRevertsWhenStopNotBreached() public {
        // Price still 2.00, stop 1.00: even an authenticated callback must not execute.
        vm.prank(SYSTEM_PROXY);
        vm.expectRevert();
        vault.executeStopLoss(RVM_ID, positionId);
    }

    function test_CallbackExecutesOnceAndPaysOraclePrice() public {
        oracle.setPrice(address(token), 0.8e18); // price fell through the 1.00 stop
        uint256 pairBefore = pair.balanceOf(user);

        vm.expectEmit(true, true, false, true, address(vault));
        emit StopLossExecuted(positionId, user, address(token), 100e18, address(pair), 80e18, 0.8e18, block.timestamp);
        vm.prank(SYSTEM_PROXY);
        vault.executeStopLoss(RVM_ID, positionId);

        // Swap math: 100 mTKX * 0.8 mUSD = 80 mUSD paid to the user.
        assertEq(pair.balanceOf(user), pairBefore + 80e18, "payout must be amount * oracle price");
        (, , , , , bool active, ) = vault.positions(positionId);
        assertFalse(active, "position must be closed");

        // One-shot: a second callback must revert.
        vm.prank(SYSTEM_PROXY);
        vm.expectRevert();
        vault.executeStopLoss(RVM_ID, positionId);
    }
}
