// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Vm} from "../test/MinVm.sol";

/// @notice Minimal script base (broadcast + env cheatcodes only), self-authored
///         so the project needs no external script library.
abstract contract ScriptBase {
    Vm internal constant vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);
}
