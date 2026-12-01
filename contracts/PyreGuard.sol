// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

/// @title PyreGuard
/// @notice EIP-7702 delegate for wallets protected by Pyre's reactive cleaner.
///         A wallet delegates to this code; afterwards only PyreCleaner may ask it to
///         (a) set an ERC-20 allowance back to zero or (b) send an ERC-20 to the dead address.
///         Nothing else is exposed: the cleaner can never move tokens to itself or anyone else.
/// @dev Under 7702 this code runs on the wallet's own storage, so it uses no storage at all.
///      `CLEANER` is an immutable (part of the code), so it is the same for every wallet.
///      The wallet keeps signing ordinary transactions with its key as before.
contract PyreGuard {
    /// @notice Burn sink, matches the app's burn path and the stats dashboard.
    address public constant DEAD = 0x000000000000000000000000000000000000dEaD;

    /// @notice The only caller allowed to trigger clean actions.
    address public immutable CLEANER;

    error NotCleaner();
    error ZeroAddress();

    modifier onlyCleaner() {
        if (msg.sender != CLEANER) revert NotCleaner();
        _;
    }

    constructor(address cleaner_) {
        if (cleaner_ == address(0)) revert ZeroAddress();
        CLEANER = cleaner_;
    }

    /// @notice Set this wallet's allowance for `spender` on `token` to zero.
    /// @return ok Whether the token accepted the call.
    function pyreRevoke(address token, address spender) external onlyCleaner returns (bool ok) {
        ok = _call(token, abi.encodeWithSelector(0x095ea7b3, spender, uint256(0))); // approve
    }

    /// @notice Send up to `amount` of `token` from this wallet to the dead address.
    /// @return ok Whether the token accepted the call.
    function pyreBurn(address token, uint256 amount) external onlyCleaner returns (bool ok) {
        (bool success, bytes memory data) = token.staticcall(abi.encodeWithSelector(0x70a08231, address(this))); // balanceOf
        if (!success || data.length < 32) return false;
        uint256 balance = abi.decode(data, (uint256));
        if (amount > balance) amount = balance;
        if (amount == 0) return false;
        ok = _call(token, abi.encodeWithSelector(0xa9059cbb, DEAD, amount)); // transfer
    }

    /// @dev Accepts tokens that return nothing (USDT style) as well as `true`.
    function _call(address token, bytes memory data) private returns (bool) {
        if (token.code.length == 0) return false;
        (bool success, bytes memory ret) = token.call(data);
        return success && (ret.length == 0 || (ret.length >= 32 && abi.decode(ret, (bool))));
    }

    // A delegated wallet has code, so token standards with receiver hooks would otherwise
    // reject transfers to it. Keep receiving ETH and NFTs working exactly as for a plain EOA.

    receive() external payable {}

    function onERC721Received(address, address, uint256, bytes calldata) external pure returns (bytes4) {
        return this.onERC721Received.selector;
    }

    function onERC1155Received(address, address, uint256, uint256, bytes calldata) external pure returns (bytes4) {
        return this.onERC1155Received.selector;
    }

    function onERC1155BatchReceived(address, address, uint256[] calldata, uint256[] calldata, bytes calldata)
        external
        pure
        returns (bytes4)
    {
        return this.onERC1155BatchReceived.selector;
    }

    function supportsInterface(bytes4 id) external pure returns (bool) {
        return id == 0x01ffc9a7 // ERC-165
            || id == 0x150b7a02 // ERC721TokenReceiver
            || id == 0x4e2312e0; // ERC1155TokenReceiver
    }
}
