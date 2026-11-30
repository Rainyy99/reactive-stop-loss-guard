// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {MinTest} from "./MinVm.sol";
import {IReactive} from "../src/reactive/IReactive.sol";
import {ReactiveStopLoss} from "../src/reactive/ReactiveStopLoss.sol";
import {MockSystemContract} from "./MockSystemContract.sol";

/// @notice RSC decision logic: a PriceUpdated log above the stop must NOT
///         trigger; at/below the stop it must request the callback through
///         the system contract's `requestCallbackV_1_0` (the current API —
///         a mock system contract etched at 0x8888...8888 records the call)
///         with destination = vault, gas = 500k, payload =
///         executeStopLoss(address,uint256) with a placeholder first slot.
///         The legacy Callback event is still emitted alongside.
contract ReactiveStopLossTest is MinTest {
    // Identical signature to IReactive.Callback, redeclared so the test can
    // emit the expected log for vm.expectEmit.
    event Callback(uint256 indexed chain_id, address indexed _contract, uint64 indexed gas_limit, bytes payload);

    address internal constant SYSTEM = 0x8888888888888888888888888888888888888888;
    uint256 internal constant BASE_SEPOLIA = 84532;
    address internal oracle = address(0x0AC1E);
    address internal vault = address(0xB0B1);
    address internal token = address(0x70E1);
    uint256 internal constant STOP = 1e18;
    uint256 internal constant POSITION_ID = 1;

    ReactiveStopLoss internal rsc;
    MockSystemContract internal system; // etched at SYSTEM; reads hit its storage there

    function setUp() public {
        // Etch the recording mock onto the real system-contract address so
        // the RSC's requestCallbackV_1_0 calls are captured.
        MockSystemContract mock = new MockSystemContract();
        vm.etch(SYSTEM, address(mock).code);
        system = MockSystemContract(SYSTEM);
        // Local chain id (31337) != Lasna, so the constructor skips the
        // system-contract subscription, exactly as designed.
        rsc = new ReactiveStopLoss(BASE_SEPOLIA, oracle, vault, token, STOP, POSITION_ID);
    }

    function _log(uint256 price, uint256 ts) internal view returns (IReactive.LogRecord memory log) {
        log = IReactive.LogRecord({
            chain_id: BASE_SEPOLIA,
            _contract: oracle,
            topic_0: uint256(keccak256("PriceUpdated(address,uint256,uint256)")),
            topic_1: uint256(uint160(token)),
            topic_2: 0,
            topic_3: 0,
            data: abi.encode(price, ts),
            block_number: 1,
            op_code: 0,
            block_hash: 0,
            tx_hash: 0,
            log_index: 0
        });
    }

    function test_PriceAboveStop_NoTrigger() public {
        vm.prank(SYSTEM);
        rsc.react(_log(1.5e18, 1_700_000_000)); // 1.50 > stop 1.00
        assertFalse(rsc.triggered(), "must not trigger above stop");
        assertEq(rsc.lastPrice(), 1.5e18, "last price should be recorded");
        assertEq(system.requestCount(), 0, "no callback may be requested above stop");
    }

    function test_PriceExactlyAtStop_Triggers() public {
        bytes memory payload = abi.encodeWithSignature("executeStopLoss(address,uint256)", address(0), POSITION_ID);
        vm.expectEmit(true, true, true, true, address(rsc));
        emit Callback(BASE_SEPOLIA, vault, 500_000, payload);
        vm.prank(SYSTEM);
        rsc.react(_log(1e18, 1_700_000_000)); // exactly at stop -> breach (<=)
        assertTrue(rsc.triggered(), "must trigger at stop");
    }

    /// @notice The fix for DEPLOY-01 Bug #1: a breach must produce exactly one
    ///         requestCallbackV_1_0 call carrying the V_1_0 configuration the
    ///         vault expects — destination chain, recipient, gas, payload.
    function test_BreachRequestsCallbackV_1_0() public {
        bytes memory payload = abi.encodeWithSignature("executeStopLoss(address,uint256)", address(0), POSITION_ID);
        vm.prank(SYSTEM);
        rsc.react(_log(0.8e18, 1_700_000_000)); // 0.80 <= stop 1.00 -> breach
        assertEq(system.requestCount(), 1, "exactly one V_1_0 callback request");
        assertEq(system.lastChainId(), BASE_SEPOLIA, "destination chain must be the origin chain (Base Sepolia)");
        assertEq(system.lastRecipient(), vault, "recipient must be the vault");
        assertEq(uint256(system.lastGasLimit()), 500_000, "gas limit must be 500k");
        assertEq(system.lastPayload(), payload, "payload must be executeStopLoss(address(0), positionId)");
    }

    function test_PriceBelowStop_TriggersOnce() public {
        vm.prank(SYSTEM);
        rsc.react(_log(0.5e18, 1_700_000_000));
        assertTrue(rsc.triggered(), "must trigger below stop");
        assertEq(system.requestCount(), 1, "first breach requests one callback");
        // Second, deeper crash: latch holds, no state change, no revert,
        // and crucially no second callback request.
        vm.prank(SYSTEM);
        rsc.react(_log(0.2e18, 1_700_000_100));
        assertTrue(rsc.triggered(), "latch must hold");
        assertEq(rsc.lastPrice(), 0.2e18, "last price still updates");
        assertEq(system.requestCount(), 1, "latch must prevent a second callback request");
    }

    function test_ReactRejectsNonSystemCaller() public {
        vm.prank(address(0xBAD));
        vm.expectRevert();
        rsc.react(_log(0.5e18, 1_700_000_000));
    }

    function test_CallbackGasAboveDocumentedMinimum() public view {
        assertTrue(rsc.CALLBACK_GAS_LIMIT() >= 100_000, "callback gas below the 100k minimum gets silently ignored");
    }
}
