// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

// After `forge install Reactive-Network/reactive-lib-omni` and remapping,
// replace the local interfaces below with:
// import { AbstractReactive } from "@reactive/src/base/AbstractReactive.sol";
// import { IReactive } from "@reactive/src/interfaces/IReactive.sol";
// import { ISystemContract } from "@reactive/src/interfaces/ISystemContract.sol";
// and inherit AbstractReactive.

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
/// @notice Reactive contract that watches ERC-20 Transfer / Approval events and
///         requests a callback to PyreCleaner for autonomous spam / approval cleanup.
/// @dev Deploy on Lasna (5318007). Fund the contract on deploy or via receive().
///      First argument of every callback payload is reserved and overwritten by the system.
contract PyreReactive {
    ISystemContract public constant SYSTEM = ISystemContract(0x8888888888888888888888888888888888888888);
    uint256 public constant REACTIVE_IGNORE = 0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;

    uint256 public immutable originChainId;
    address public immutable destinationCleaner;
    uint64 public constant CALLBACK_GAS_LIMIT = 500_000;

    uint256 public constant TRANSFER_TOPIC = 0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef;
    uint256 public constant APPROVAL_TOPIC = 0x8c5be1e5ebec7d5bd14f71427d1e84f3dd0314c0f7b2291e5b200ac8c7c3b925;

    event CleanRequested(address indexed wallet, address indexed token, bool isApproval);

    modifier onlySystem() {
        require(msg.sender == address(SYSTEM), "NotAuthorized");
        _;
    }

    constructor(uint256 originChainId_, address destinationCleaner_) payable {
        originChainId = originChainId_;
        destinationCleaner = destinationCleaner_;

        // Broad subscriptions for MVP. Narrow to specific contracts later.
        SYSTEM.subscribe(originChainId_, address(0), TRANSFER_TOPIC, REACTIVE_IGNORE, REACTIVE_IGNORE, REACTIVE_IGNORE);
        SYSTEM.subscribe(originChainId_, address(0), APPROVAL_TOPIC, REACTIVE_IGNORE, REACTIVE_IGNORE, REACTIVE_IGNORE);
    }

    /// @inheritdoc IReactive
    function react(IReactive.LogRecord memory log_) external onlySystem {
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

    receive() external payable {}
}
