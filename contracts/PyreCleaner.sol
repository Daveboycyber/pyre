// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { IPayable } from "@reactive/interfaces/IPayable.sol";
import { AbstractCallback } from "@reactive/base/AbstractCallback.sol";

/// @title PyreCleaner
/// @notice Destination-side contract that receives callbacks from PyreReactive
///         and performs (or records) autonomous cleaning actions.
/// @dev Deploy on Base Sepolia / Unichain Sepolia. Fund so the callback proxy can charge it.
///      First argument of the callback is the reactive contract address injected by the system.
contract PyreCleaner is AbstractCallback {
    event CleanExecuted(
        address indexed reactive,
        address indexed wallet,
        address indexed token,
        uint256 amount,
        bool isApproval
    );

    constructor(IPayable callbackProxy_, address authorizedReactive_)
        payable
        AbstractCallback(callbackProxy_, authorizedReactive_)
    {}

    /// @notice Entry point called by the callback proxy.
    /// @param reactive_ Injected by the system (first reserved address argument).
    function onCleanRequest(
        address reactive_,
        address wallet,
        address token,
        uint256 amount,
        bool isApproval
    ) external onlyServiceProvider onlyCallbackSender(reactive_) {
        // TODO: actual cleaning
        // - if isApproval: call token.approve(spender, 0) or use Permit2 revoke
        // - if transfer/spam: burn or transfer to 0xdead (respect Stock Token allow-list from original Pyre)

        emit CleanExecuted(reactive_, wallet, token, amount, isApproval);
    }
}
