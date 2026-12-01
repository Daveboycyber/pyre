// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ISystemContract } from "@reactive/interfaces/ISystemContract.sol";
import { IReactive } from "@reactive/interfaces/IReactive.sol";
import { AbstractReactive } from "@reactive/base/AbstractReactive.sol";

/// @title PyreReactive
/// @notice Reactive contract (Lasna) that watches ERC-20 activity of protected wallets on
///         the origin chain and asks PyreCleaner to burn incoming spam or revoke risky approvals.
/// @dev Subscriptions are narrowed per wallet:
///        - Transfer(from, to = wallet, value)          -> possible spam airdrop
///        - Approval(owner = wallet, spender, value)    -> possible risky approval
///      A wildcard subscription (any contract, any topic) reacts to every ERC-20 event on the
///      origin chain and accrues debt faster than it can be paid, so it is never used.
///      The first argument of every callback payload is reserved; the network replaces it
///      with this contract's address, which PyreCleaner checks.
contract PyreReactive is AbstractReactive {
    uint256 public immutable originChainId;
    address public immutable destinationCleaner;
    address public owner;

    uint64 public constant CALLBACK_GAS_LIMIT = 500_000;

    uint256 public constant TRANSFER_TOPIC = 0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef;
    uint256 public constant APPROVAL_TOPIC = 0x8c5be1e5ebec7d5bd14f71427d1e84f3dd0314c0f7b2291e5b200ac8c7c3b925;

    error NotOwner();
    error ZeroAddress();

    event WalletWatched(address indexed wallet);
    event WalletUnwatched(address indexed wallet);
    event CleanRequested(address indexed wallet, address indexed token, address spender, uint256 amount, bool isApproval);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    constructor(uint256 originChainId_, address destinationCleaner_, address[] memory wallets_) payable {
        if (destinationCleaner_ == address(0)) revert ZeroAddress();
        originChainId = originChainId_;
        destinationCleaner = destinationCleaner_;
        owner = msg.sender;
        for (uint256 i; i < wallets_.length; ++i) {
            _watch(wallets_[i]);
        }
    }

    // --- subscriptions ------------------------------------------------------

    /// @notice Start protecting `wallet` (adds its Transfer-in and Approval subscriptions).
    function watch(address wallet) external onlyOwner {
        _watch(wallet);
    }

    /// @notice Stop protecting `wallet`.
    function unwatch(address wallet) external onlyOwner {
        uint256 w = uint256(uint160(wallet));
        SYSTEM.unsubscribe(originChainId, address(0), TRANSFER_TOPIC, REACTIVE_IGNORE, w, REACTIVE_IGNORE);
        SYSTEM.unsubscribe(originChainId, address(0), APPROVAL_TOPIC, w, REACTIVE_IGNORE, REACTIVE_IGNORE);
        emit WalletUnwatched(wallet);
    }

    function _watch(address wallet) internal {
        if (wallet == address(0)) revert ZeroAddress();
        uint256 w = uint256(uint160(wallet));
        SYSTEM.subscribe(originChainId, address(0), TRANSFER_TOPIC, REACTIVE_IGNORE, w, REACTIVE_IGNORE);
        SYSTEM.subscribe(originChainId, address(0), APPROVAL_TOPIC, w, REACTIVE_IGNORE, REACTIVE_IGNORE);
        emit WalletWatched(wallet);
    }

    // --- funding ------------------------------------------------------------

    /// @notice Pay any outstanding debt to the system contract from this contract's balance.
    ///         Send REACT to the contract first (or in the same call) if the balance is short.
    function coverDebt() external payable {
        _coverDebt();
    }

    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert ZeroAddress();
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }

    // --- reactions ----------------------------------------------------------

    /// @inheritdoc IReactive
    function react(LogRecord calldata log_) external onlySystem {
        if (log_.chainId != originChainId) return;
        // ERC-721 shares both signatures but carries no data; only handle ERC-20 (32-byte value).
        if (log_.data.length != 32) return;

        uint256 amount = abi.decode(log_.data, (uint256));
        // Zero-value Transfers (address poisoning) leave nothing to burn, and zero-value
        // Approvals are revocations, including the cleaner's own (prevents a feedback loop).
        if (amount == 0) return;

        bool isApproval;
        address wallet;
        address spender;
        if (log_.topic0 == TRANSFER_TOPIC) {
            wallet = address(uint160(log_.topic2)); // recipient
        } else if (log_.topic0 == APPROVAL_TOPIC) {
            isApproval = true;
            wallet = address(uint160(log_.topic1)); // owner
            spender = address(uint160(log_.topic2));
        } else {
            return;
        }

        bytes memory payload = abi.encodeWithSignature(
            "onCleanRequest(address,address,address,address,uint256,bool)",
            address(0), // reserved: replaced by the network with this contract's address
            wallet,
            log_.contractAddress,
            spender,
            amount,
            isApproval
        );

        SYSTEM.requestCallbackV_1_0(ISystemContract.CallbackConfiguration_V_1_0({
            chainId: originChainId,
            recipient: destinationCleaner,
            gasLimit: CALLBACK_GAS_LIMIT,
            payload: payload
        }));

        emit CleanRequested(wallet, log_.contractAddress, spender, amount, isApproval);
    }
}
