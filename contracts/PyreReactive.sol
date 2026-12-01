// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ISystemContract } from "@reactive/interfaces/ISystemContract.sol";
import { IReactive } from "@reactive/interfaces/IReactive.sol";
import { AbstractReactive } from "@reactive/base/AbstractReactive.sol";

/// @title PyreReactive
/// @notice Reactive contract that watches ERC-20 Transfer / Approval events and
///         requests a callback to PyreCleaner for autonomous spam / approval cleanup.
/// @dev Deploy on Lasna (5318007). Fund the contract on deploy or via receive().
///      First argument of every callback payload is reserved and overwritten by the system.
contract PyreReactive is AbstractReactive {
    uint256 public immutable originChainId;
    address public immutable destinationCleaner;
    uint64 public constant CALLBACK_GAS_LIMIT = 500_000;

    uint256 public constant TRANSFER_TOPIC = 0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef;
    uint256 public constant APPROVAL_TOPIC = 0x8c5be1e5ebec7d5bd14f71427d1e84f3dd0314c0f7b2291e5b200ac8c7c3b925;

    event CleanRequested(address indexed wallet, address indexed token, bool isApproval);

    constructor(uint256 originChainId_, address destinationCleaner_) payable {
        originChainId = originChainId_;
        destinationCleaner = destinationCleaner_;

        // Broad subscriptions for MVP. Narrow to specific contracts later.
        SYSTEM.subscribe(originChainId_, address(0), TRANSFER_TOPIC, REACTIVE_IGNORE, REACTIVE_IGNORE, REACTIVE_IGNORE);
        SYSTEM.subscribe(originChainId_, address(0), APPROVAL_TOPIC, REACTIVE_IGNORE, REACTIVE_IGNORE, REACTIVE_IGNORE);
    }

    /// @inheritdoc IReactive
    function react(LogRecord memory log_) external onlySystem {
        if (log_.topic0 != TRANSFER_TOPIC && log_.topic0 != APPROVAL_TOPIC) return;

        bool isApproval = log_.topic0 == APPROVAL_TOPIC;
        address wallet = address(uint160(log_.topic1));
        address token = log_.contractAddress;

        // TODO: spam classification / allow-list / velocity checks go here.

        bytes memory payload = abi.encodeWithSignature(
            "onCleanRequest(address,address,address,uint256,bool)",
            address(0), // reserved — system overwrites with this contract address
            wallet,
            token,
            0,          // amount extracted from data in a fuller version
            isApproval
        );

        SYSTEM.requestCallbackV_1_0(ISystemContract.CallbackConfiguration_V_1_0({
            chainId: originChainId,
            recipient: destinationCleaner,
            gasLimit: CALLBACK_GAS_LIMIT,
            payload: payload
        }));

        emit CleanRequested(wallet, token, isApproval);
    }
}
