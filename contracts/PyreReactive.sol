// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

// For full Omni support, install reactive-lib-omni and import:
// import { ISystemContract } from "@reactive/src/interfaces/ISystemContract.sol";
// import { IReactive } from "@reactive/src/interfaces/IReactive.sol";
// import { AbstractReactive } from "@reactive/src/base/AbstractReactive.sol";
//
// This starter is self-contained for quick iteration. Replace with proper inheritance
// once the lib is added via forge install.

interface ISystemContract {
    struct CallbackConfiguration_V_1_0 {
        uint256 chainId;
        address recipient;
        uint64 gasLimit;
        bytes payload;
    }

    function subscribe(
        uint256 chainId_,
        address contract_,
        uint256 topic0_,
        uint256 topic1_,
        uint256 topic2_,
        uint256 topic3_
    ) external;

    function requestCallbackV_1_0(CallbackConfiguration_V_1_0 memory config_) external;
}

interface IReactive {
    struct LogRecord {
        uint256 chainId;
        address contractAddress;
        uint256 topic0;
        uint256 topic1;
        uint256 topic2;
        uint256 topic3;
        bytes data;
        uint256 blockNumber;
        uint256 opCode;
        uint256 blockHash;
        uint256 txHash;
        uint256 logIndex;
    }

    function react(LogRecord memory log_) external;
}

/// @title PyreReactive
/// @notice Reactive contract for autonomous wallet cleaning (spam burns / approval revokes).
///         Watches Transfer and Approval events on a destination chain and requests
///         callbacks to a cleaner contract. Built for Reactive Omni Buildathon.
/// @dev Deploy on Lasna (chain id 5318007). Fund the contract so it can pay for reactions.
///      First argument of callback payload is reserved and overwritten with this contract's address.
contract PyreReactive {
    /// @notice System contract on Reactive Omni (Lasna / Mainnet).
    ISystemContract public constant SYSTEM = ISystemContract(0x8888888888888888888888888888888888888888);

    uint256 public immutable originChainId;
    address public immutable destinationCleaner;
    uint64 public constant CALLBACK_GAS_LIMIT = 500_000;

    // ERC-20 Transfer(address,address,uint256) topic0
    uint256 public constant TRANSFER_TOPIC = 0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef;
    // ERC-20 Approval(address,address,uint256) topic0
    uint256 public constant APPROVAL_TOPIC = 0x8c5be1e5ebec7d5bd14f71427d1e84f3dd0314c0f7b2291e5b200ac8c7c3b925;

    event CleanRequested(address indexed wallet, address indexed token, uint256 amountOrValue, bool isApproval);

    constructor(
        uint256 originChainId_,
        address destinationCleaner_,
        address /* optional monitored token or address(0) for any */
    ) payable {
        originChainId = originChainId_;
        destinationCleaner = destinationCleaner_;

        // Subscribe to all Transfer and Approval events on the origin chain.
        // Narrow later with specific contracts or topics if gas becomes an issue.
        SYSTEM.subscribe(
            originChainId_,
            address(0),          // any contract
            TRANSFER_TOPIC,
            0,                   // REACTIVE_IGNORE equivalent for any
            0,
            0
        );

        SYSTEM.subscribe(
            originChainId_,
            address(0),
            APPROVAL_TOPIC,
            0,
            0,
            0
        );
    }

    /// @notice Entry point called by the system when a matching event is observed.
    /// @dev In production inherit AbstractReactive and use onlySystem.
    function react(IReactive.LogRecord memory log_) external {
        // Basic filter: only process if topic0 matches what we subscribed to.
        if (log_.topic0 != TRANSFER_TOPIC && log_.topic0 != APPROVAL_TOPIC) return;

        bool isApproval = log_.topic0 == APPROVAL_TOPIC;

        // topic1 = from / owner, topic2 = to / spender (for Transfer / Approval)
        address wallet = address(uint160(log_.topic1));
        address token = log_.contractAddress;

        // TODO: add spam classification logic here (e.g. known spam list, balance check,
        // or simple heuristics). For the MVP we request a clean on every matching event.

        bytes memory payload = abi.encodeWithSignature(
            "onCleanRequest(address,address,address,uint256,bool)",
            address(0),          // reserved — overwritten by system with this contract
            wallet,
            token,
            isApproval ? log_.topic3 : 0,  // amount lives in data for Transfer; simplify for starter
            isApproval
        );

        SYSTEM.requestCallbackV_1_0(ISystemContract.CallbackConfiguration_V_1_0({
            chainId: originChainId,   // callback back to the same origin chain
            recipient: destinationCleaner,
            gasLimit: CALLBACK_GAS_LIMIT,
            payload: payload
        }));

        emit CleanRequested(wallet, token, 0, isApproval);
    }

    // Allow funding after deployment
    receive() external payable {}
}
