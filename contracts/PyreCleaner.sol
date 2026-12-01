// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

/// @title PyreCleaner
/// @notice Destination-side contract that receives callbacks from PyreReactive
///         and performs (or records) autonomous cleaning actions.
/// @dev Deploy on Base Sepolia / Unichain Sepolia. Fund so the callback proxy can charge it.
///      First argument of the callback is the reactive contract address injected by the system.
contract PyreCleaner {
    address public immutable callbackProxy;   // service provider that delivers callbacks
    address public immutable authorizedReactive; // the PyreReactive contract we trust

    event CleanExecuted(
        address indexed reactive,
        address indexed wallet,
        address indexed token,
        uint256 amount,
        bool isApproval
    );

    error NotAuthorized();
    error CallbackNotAuthorized();

    constructor(address callbackProxy_, address authorizedReactive_) payable {
        callbackProxy = callbackProxy_;
        authorizedReactive = authorizedReactive_;
    }

    modifier onlyServiceProvider() {
        if (msg.sender != callbackProxy) revert NotAuthorized();
        _;
    }

    modifier onlyCallbackSender(address reactive_) {
        if (reactive_ != authorizedReactive) revert CallbackNotAuthorized();
        _;
    }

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

    receive() external payable {}
}
