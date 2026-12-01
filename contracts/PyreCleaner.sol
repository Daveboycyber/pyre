// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { IPayable } from "@reactive/interfaces/IPayable.sol";
import { AbstractCallback } from "@reactive/base/AbstractCallback.sol";
import { PyreGuard } from "./PyreGuard.sol";

/// @title PyreCleaner
/// @notice Destination contract (Base Sepolia) for PyreReactive callbacks. Applies each
///         wallet's own cleaning policy and, when it says so, tells the wallet's PyreGuard
///         (EIP-7702 delegate) to revoke an approval or burn an incoming spam token.
/// @dev Callbacks are double-guarded: `onlyServiceProvider` (the callback proxy) and
///      `onlyCallbackSender` (the address injected by the network, i.e. PyreReactive).
///      A wallet is only touched if it opted in here AND delegated to `guard`.
///      Callbacks never revert on a policy miss or a failing token: they emit an event,
///      so a bad token can't make the proxy retry or waste the payment.
contract PyreCleaner is AbstractCallback {
    /// @notice Gas forwarded to the wallet for a single revoke/burn. Spam tokens are untrusted.
    uint256 public constant ACTION_GAS = 200_000;

    struct Policy {
        bool enabled;          // wallet opted in to autonomous cleaning
        bool burnUntrusted;    // burn any incoming token not on the wallet's trusted list
        bool revokeUnlimited;  // revoke any unlimited approval to an untrusted spender
    }

    enum Skip {
        NotOptedIn,
        NotDelegated,
        PolicyAllows
    }

    address public owner;
    /// @notice PyreGuard implementation wallets must delegate to.
    address public guard;

    mapping(address wallet => Policy) public policyOf;
    mapping(address wallet => mapping(address token => bool)) public trustedToken;
    mapping(address wallet => mapping(address spender => bool)) public trustedSpender;
    mapping(address wallet => mapping(address token => bool)) public walletSpamToken;
    mapping(address wallet => mapping(address spender => bool)) public walletBlockedSpender;
    /// @notice Pyre-maintained lists, applied to every opted-in wallet unless it trusts the entry.
    mapping(address token => bool) public globalSpamToken;
    mapping(address spender => bool) public globalBlockedSpender;

    error NotOwner();
    error ZeroAddress();
    error WithdrawFailed();

    event CleanExecuted(
        address indexed wallet,
        address indexed token,
        address spender,
        uint256 amount,
        bool isApproval,
        bool success
    );
    event CleanSkipped(address indexed wallet, address indexed token, address spender, bool isApproval, Skip reason);
    event PolicyUpdated(address indexed wallet, bool enabled, bool burnUntrusted, bool revokeUnlimited);
    event WalletListUpdated(address indexed wallet, address indexed subject, uint8 list, bool value);
    event GlobalListUpdated(address indexed subject, uint8 list, bool value);
    event GuardUpdated(address guard);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    uint8 internal constant LIST_TRUSTED_TOKEN = 0;
    uint8 internal constant LIST_TRUSTED_SPENDER = 1;
    uint8 internal constant LIST_SPAM_TOKEN = 2;
    uint8 internal constant LIST_BLOCKED_SPENDER = 3;

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    /// @param callbackProxy_ Callback proxy of this chain (Base Sepolia: 0x476F44b11F5C942c58f4c8E3d0300E5710743585).
    /// @param authorizedReactive_ PyreReactive address on Lasna (predict it from the deployer nonce).
    constructor(IPayable callbackProxy_, address authorizedReactive_)
        payable
        AbstractCallback(callbackProxy_, authorizedReactive_)
    {
        if (address(callbackProxy_) == address(0) || authorizedReactive_ == address(0)) revert ZeroAddress();
        owner = msg.sender;
    }

    // --- callback -----------------------------------------------------------

    /// @notice Entry point called by the callback proxy.
    /// @param reactive_ Injected by the network (address of the calling reactive contract).
    function onCleanRequest(
        address reactive_,
        address wallet,
        address token,
        address spender,
        uint256 amount,
        bool isApproval
    ) external onlyServiceProvider onlyCallbackSender(reactive_) {
        Policy memory p = policyOf[wallet];
        if (!p.enabled) return _skip(wallet, token, spender, isApproval, Skip.NotOptedIn);
        if (!isDelegated(wallet)) return _skip(wallet, token, spender, isApproval, Skip.NotDelegated);

        bytes memory action;
        if (isApproval) {
            if (!shouldRevoke(wallet, spender, amount)) {
                return _skip(wallet, token, spender, isApproval, Skip.PolicyAllows);
            }
            action = abi.encodeCall(PyreGuard.pyreRevoke, (token, spender));
        } else {
            if (!shouldBurn(wallet, token)) return _skip(wallet, token, spender, isApproval, Skip.PolicyAllows);
            action = abi.encodeCall(PyreGuard.pyreBurn, (token, amount));
        }

        (bool success, bytes memory ret) = wallet.call{ gas: ACTION_GAS }(action);
        success = success && ret.length >= 32 && abi.decode(ret, (bool));
        emit CleanExecuted(wallet, token, spender, amount, isApproval, success);
    }

    // --- policy views -------------------------------------------------------

    /// @notice True if `wallet` is an EIP-7702 account delegated to the current guard.
    function isDelegated(address wallet) public view returns (bool) {
        address g = guard;
        if (g == address(0)) return false;
        return keccak256(wallet.code) == keccak256(abi.encodePacked(hex"ef0100", g));
    }

    function shouldBurn(address wallet, address token) public view returns (bool) {
        if (trustedToken[wallet][token]) return false;
        if (globalSpamToken[token] || walletSpamToken[wallet][token]) return true;
        return policyOf[wallet].burnUntrusted;
    }

    function shouldRevoke(address wallet, address spender, uint256 amount) public view returns (bool) {
        if (trustedSpender[wallet][spender]) return false;
        if (globalBlockedSpender[spender] || walletBlockedSpender[wallet][spender]) return true;
        return policyOf[wallet].revokeUnlimited && amount == type(uint256).max;
    }

    // --- wallet settings (msg.sender is the wallet) -------------------------

    function setPolicy(bool enabled, bool burnUntrusted, bool revokeUnlimited) external {
        policyOf[msg.sender] = Policy(enabled, burnUntrusted, revokeUnlimited);
        emit PolicyUpdated(msg.sender, enabled, burnUntrusted, revokeUnlimited);
    }

    function setTrustedTokens(address[] calldata tokens, bool value) external {
        for (uint256 i; i < tokens.length; ++i) {
            trustedToken[msg.sender][tokens[i]] = value;
            emit WalletListUpdated(msg.sender, tokens[i], LIST_TRUSTED_TOKEN, value);
        }
    }

    function setTrustedSpenders(address[] calldata spenders, bool value) external {
        for (uint256 i; i < spenders.length; ++i) {
            trustedSpender[msg.sender][spenders[i]] = value;
            emit WalletListUpdated(msg.sender, spenders[i], LIST_TRUSTED_SPENDER, value);
        }
    }

    function setSpamTokens(address[] calldata tokens, bool value) external {
        for (uint256 i; i < tokens.length; ++i) {
            walletSpamToken[msg.sender][tokens[i]] = value;
            emit WalletListUpdated(msg.sender, tokens[i], LIST_SPAM_TOKEN, value);
        }
    }

    function setBlockedSpenders(address[] calldata spenders, bool value) external {
        for (uint256 i; i < spenders.length; ++i) {
            walletBlockedSpender[msg.sender][spenders[i]] = value;
            emit WalletListUpdated(msg.sender, spenders[i], LIST_BLOCKED_SPENDER, value);
        }
    }

    // --- owner --------------------------------------------------------------

    /// @notice Set the PyreGuard wallets must delegate to. Zero pauses all cleaning.
    function setGuard(address guard_) external onlyOwner {
        guard = guard_;
        emit GuardUpdated(guard_);
    }

    function setGlobalSpamTokens(address[] calldata tokens, bool value) external onlyOwner {
        for (uint256 i; i < tokens.length; ++i) {
            globalSpamToken[tokens[i]] = value;
            emit GlobalListUpdated(tokens[i], LIST_SPAM_TOKEN, value);
        }
    }

    function setGlobalBlockedSpenders(address[] calldata spenders, bool value) external onlyOwner {
        for (uint256 i; i < spenders.length; ++i) {
            globalBlockedSpender[spenders[i]] = value;
            emit GlobalListUpdated(spenders[i], LIST_BLOCKED_SPENDER, value);
        }
    }

    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert ZeroAddress();
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }

    /// @notice Withdraw ETH not needed for callback payments.
    function withdraw(address payable to, uint256 amount) external onlyOwner {
        if (to == address(0)) revert ZeroAddress();
        (bool ok,) = to.call{ value: amount }("");
        if (!ok) revert WithdrawFailed();
    }

    /// @notice Pay any outstanding debt to the callback proxy from this contract's balance.
    function coverDebt() external payable {
        _coverDebt();
    }

    function _skip(address wallet, address token, address spender, bool isApproval, Skip reason) private {
        emit CleanSkipped(wallet, token, spender, isApproval, reason);
    }
}
