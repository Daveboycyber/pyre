// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Test, Vm } from "forge-std/Test.sol";
import { PyreReactive } from "../PyreReactive.sol";
import { PyreCleaner } from "../PyreCleaner.sol";
import { PyreGuard } from "../PyreGuard.sol";
import { IPayable } from "@reactive/interfaces/IPayable.sol";
import { IReactive } from "@reactive/interfaces/IReactive.sol";
import { AbstractPayer } from "@reactive/base/AbstractPayer.sol";
import { AbstractCallback } from "@reactive/base/AbstractCallback.sol";
import { ISystemContract } from "@reactive/interfaces/ISystemContract.sol";
import { ISubscriptionService } from "@reactive/interfaces/ISubscriptionService.sol";

contract MockToken {
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    bool public broken;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function setBroken(bool b) external {
        broken = b;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        require(!broken, "broken");
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(!broken, "broken");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        emit Transfer(msg.sender, to, amount);
        return true;
    }
}

contract PyreReactiveTest is Test {
    address constant SYSTEM = 0x8888888888888888888888888888888888888888;
    uint256 constant REACTIVE_IGNORE = 0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;
    uint256 constant ORIGIN_CHAIN = 84532; // Base Sepolia
    uint256 constant TRANSFER_TOPIC = 0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef;
    uint256 constant APPROVAL_TOPIC = 0x8c5be1e5ebec7d5bd14f71427d1e84f3dd0314c0f7b2291e5b200ac8c7c3b925;
    address constant DEAD = 0x000000000000000000000000000000000000dEaD;
    address payable constant CALLBACK_PROXY = payable(address(0xCA11));

    PyreReactive reactive;
    PyreCleaner cleaner;
    PyreGuard guard;
    MockToken token;

    address wallet = address(0xA11CE);
    address spender = address(0xBAD);
    address sender = address(0x5BA3);

    function setUp() public {
        vm.mockCall(SYSTEM, abi.encodeWithSelector(ISubscriptionService.subscribe.selector), "");
        vm.mockCall(SYSTEM, abi.encodeWithSelector(ISubscriptionService.unsubscribe.selector), "");
        vm.mockCall(SYSTEM, abi.encodeWithSelector(ISystemContract.requestCallbackV_1_0.selector), "");

        // Predict the reactive address so the cleaner can trust it (same trick as the deploy flow).
        address predicted = vm.computeCreateAddress(address(this), vm.getNonce(address(this)) + 2);
        cleaner = new PyreCleaner(IPayable(CALLBACK_PROXY), predicted);
        guard = new PyreGuard(address(cleaner));
        reactive = new PyreReactive(ORIGIN_CHAIN, address(cleaner), new address[](0));
        assertEq(address(reactive), predicted);

        cleaner.setGuard(address(guard));
        token = new MockToken();
    }

    // --- helpers ------------------------------------------------------------

    function _log(uint256 topic0, uint256 topic1, uint256 topic2, bytes memory data)
        internal
        view
        returns (IReactive.LogRecord memory log)
    {
        log.chainId = ORIGIN_CHAIN;
        log.contractAddress = address(token);
        log.topic0 = topic0;
        log.topic1 = topic1;
        log.topic2 = topic2;
        log.data = data;
    }

    function _addr(address a) internal pure returns (uint256) {
        return uint256(uint160(a));
    }

    function _delegate(address who) internal {
        vm.etch(who, abi.encodePacked(hex"ef0100", address(guard)));
    }

    function _optIn(bool burnUntrusted, bool revokeUnlimited) internal {
        vm.prank(wallet);
        cleaner.setPolicy(true, burnUntrusted, revokeUnlimited);
    }

    function _callback(bool isApproval, uint256 amount) internal {
        vm.prank(CALLBACK_PROXY);
        cleaner.onCleanRequest(address(reactive), wallet, address(token), isApproval ? spender : address(0), amount, isApproval);
    }

    // --- PyreReactive: subscriptions ----------------------------------------

    function testConstructorSubscribesPerWalletNotWildcard() public {
        address[] memory wallets = new address[](1);
        wallets[0] = wallet;

        vm.expectCall(
            SYSTEM,
            abi.encodeCall(
                ISubscriptionService.subscribe,
                (ORIGIN_CHAIN, address(0), TRANSFER_TOPIC, REACTIVE_IGNORE, _addr(wallet), REACTIVE_IGNORE)
            )
        );
        vm.expectCall(
            SYSTEM,
            abi.encodeCall(
                ISubscriptionService.subscribe,
                (ORIGIN_CHAIN, address(0), APPROVAL_TOPIC, _addr(wallet), REACTIVE_IGNORE, REACTIVE_IGNORE)
            )
        );
        new PyreReactive(ORIGIN_CHAIN, address(cleaner), wallets);
    }

    function testConstructorRejectsZeroWallet() public {
        address[] memory wallets = new address[](1);
        vm.expectRevert(PyreReactive.ZeroAddress.selector);
        new PyreReactive(ORIGIN_CHAIN, address(cleaner), wallets);
    }

    function testWatchAndUnwatchOnlyOwner() public {
        vm.prank(address(0xBEEF));
        vm.expectRevert(PyreReactive.NotOwner.selector);
        reactive.watch(wallet);

        vm.expectCall(
            SYSTEM,
            abi.encodeCall(
                ISubscriptionService.subscribe,
                (ORIGIN_CHAIN, address(0), TRANSFER_TOPIC, REACTIVE_IGNORE, _addr(wallet), REACTIVE_IGNORE)
            )
        );
        reactive.watch(wallet);

        vm.expectCall(
            SYSTEM,
            abi.encodeCall(
                ISubscriptionService.unsubscribe,
                (ORIGIN_CHAIN, address(0), APPROVAL_TOPIC, _addr(wallet), REACTIVE_IGNORE, REACTIVE_IGNORE)
            )
        );
        reactive.unwatch(wallet);
    }

    // --- PyreReactive: react ------------------------------------------------

    function testReactOnlySystem() public {
        IReactive.LogRecord memory log = _log(TRANSFER_TOPIC, _addr(sender), _addr(wallet), abi.encode(1));
        vm.expectRevert(abi.encodeWithSelector(AbstractPayer.NotAuthorized.selector, address(this), SYSTEM));
        reactive.react(log);
    }

    function testReactTransferUsesRecipientAsWallet() public {
        IReactive.LogRecord memory log = _log(TRANSFER_TOPIC, _addr(sender), _addr(wallet), abi.encode(42));
        bytes memory payload = abi.encodeCall(
            PyreCleaner.onCleanRequest, (address(0), wallet, address(token), address(0), 42, false)
        );
        vm.expectCall(
            SYSTEM,
            abi.encodeCall(
                ISystemContract.requestCallbackV_1_0,
                (ISystemContract.CallbackConfiguration_V_1_0(ORIGIN_CHAIN, address(cleaner), 500_000, payload))
            )
        );
        vm.prank(SYSTEM);
        reactive.react(log);
    }

    function testReactApprovalUsesOwnerAndSpender() public {
        IReactive.LogRecord memory log =
            _log(APPROVAL_TOPIC, _addr(wallet), _addr(spender), abi.encode(type(uint256).max));
        bytes memory payload = abi.encodeCall(
            PyreCleaner.onCleanRequest, (address(0), wallet, address(token), spender, type(uint256).max, true)
        );
        vm.expectCall(
            SYSTEM,
            abi.encodeCall(
                ISystemContract.requestCallbackV_1_0,
                (ISystemContract.CallbackConfiguration_V_1_0(ORIGIN_CHAIN, address(cleaner), 500_000, payload))
            )
        );
        vm.prank(SYSTEM);
        reactive.react(log);
    }

    function testReactIgnoresNoise() public {
        bytes4 sel = ISystemContract.requestCallbackV_1_0.selector;
        vm.expectCall(SYSTEM, abi.encodePacked(sel), 0);
        vm.startPrank(SYSTEM);
        // zero-value approval = a revocation (incl. the cleaner's own) -> no feedback loop
        reactive.react(_log(APPROVAL_TOPIC, _addr(wallet), _addr(spender), abi.encode(0)));
        // zero-value transfer (address poisoning) -> nothing to burn
        reactive.react(_log(TRANSFER_TOPIC, _addr(sender), _addr(wallet), abi.encode(0)));
        // ERC-721 Transfer: same topic0, no data
        reactive.react(_log(TRANSFER_TOPIC, _addr(sender), _addr(wallet), ""));
        // other chain
        IReactive.LogRecord memory other = _log(TRANSFER_TOPIC, _addr(sender), _addr(wallet), abi.encode(1));
        other.chainId = 1;
        reactive.react(other);
        // unknown topic
        reactive.react(_log(uint256(1), _addr(sender), _addr(wallet), abi.encode(1)));
        vm.stopPrank();
    }

    function testCoverDebtPaysSystem() public {
        vm.mockCall(SYSTEM, abi.encodeWithSelector(IPayable.debt.selector, address(reactive)), abi.encode(1 ether));
        vm.deal(address(this), 1 ether);
        reactive.coverDebt{ value: 1 ether }();
        assertEq(SYSTEM.balance, 1 ether);
        assertEq(address(reactive).balance, 0);
    }

    // --- PyreCleaner: auth --------------------------------------------------

    function testCleanerRejectsNonProxy() public {
        vm.expectRevert(abi.encodeWithSelector(AbstractPayer.NotAuthorized.selector, address(this), CALLBACK_PROXY));
        cleaner.onCleanRequest(address(reactive), wallet, address(token), address(0), 1, false);
    }

    function testCleanerRejectsWrongReactive() public {
        vm.prank(CALLBACK_PROXY);
        vm.expectRevert(
            abi.encodeWithSelector(AbstractCallback.CallbackNotAuthorized.selector, address(0xE11), address(reactive))
        );
        cleaner.onCleanRequest(address(0xE11), wallet, address(token), address(0), 1, false);
    }

    // --- PyreCleaner: policy ------------------------------------------------

    function testSkipsWalletThatDidNotOptIn() public {
        _delegate(wallet);
        token.mint(wallet, 100);
        vm.expectEmit(address(cleaner));
        emit PyreCleaner.CleanSkipped(wallet, address(token), address(0), false, PyreCleaner.Skip.NotOptedIn);
        _callback(false, 100);
        assertEq(token.balanceOf(wallet), 100);
    }

    function testSkipsWalletNotDelegated() public {
        _optIn(true, true);
        token.mint(wallet, 100);
        vm.expectEmit(address(cleaner));
        emit PyreCleaner.CleanSkipped(wallet, address(token), address(0), false, PyreCleaner.Skip.NotDelegated);
        _callback(false, 100);
        assertEq(token.balanceOf(wallet), 100);
    }

    function testSkipsWalletDelegatedToOtherCode() public {
        _optIn(true, true);
        vm.etch(wallet, abi.encodePacked(hex"ef0100", address(0x1234)));
        assertFalse(cleaner.isDelegated(wallet));
    }

    function testBurnsUntrustedIncomingToken() public {
        _delegate(wallet);
        _optIn(true, false);
        token.mint(wallet, 100);

        vm.expectEmit(address(cleaner));
        emit PyreCleaner.CleanExecuted(wallet, address(token), address(0), 100, false, true);
        _callback(false, 100);

        assertEq(token.balanceOf(wallet), 0);
        assertEq(token.balanceOf(DEAD), 100);
    }

    function testBurnCapsAtBalance() public {
        _delegate(wallet);
        _optIn(true, false);
        token.mint(wallet, 30);
        _callback(false, 100);
        assertEq(token.balanceOf(DEAD), 30);
    }

    function testKeepsTrustedToken() public {
        _delegate(wallet);
        _optIn(true, false);
        address[] memory list = new address[](1);
        list[0] = address(token);
        vm.prank(wallet);
        cleaner.setTrustedTokens(list, true);
        // wallet trust beats Pyre's global list
        cleaner.setGlobalSpamTokens(list, true);

        token.mint(wallet, 100);
        _callback(false, 100);
        assertEq(token.balanceOf(wallet), 100);
    }

    function testBurnsGlobalSpamEvenWithoutBurnUntrusted() public {
        _delegate(wallet);
        _optIn(false, false);
        address[] memory list = new address[](1);
        list[0] = address(token);
        cleaner.setGlobalSpamTokens(list, true);

        token.mint(wallet, 100);
        _callback(false, 100);
        assertEq(token.balanceOf(DEAD), 100);
    }

    function testKeepsTokenWhenPolicyAllows() public {
        _delegate(wallet);
        _optIn(false, false);
        token.mint(wallet, 100);
        vm.expectEmit(address(cleaner));
        emit PyreCleaner.CleanSkipped(wallet, address(token), address(0), false, PyreCleaner.Skip.PolicyAllows);
        _callback(false, 100);
        assertEq(token.balanceOf(wallet), 100);
    }

    function testRevokesUnlimitedApproval() public {
        _delegate(wallet);
        _optIn(false, true);
        vm.prank(wallet);
        token.approve(spender, type(uint256).max);

        _callback(true, type(uint256).max);
        assertEq(token.allowance(wallet, spender), 0);
    }

    function testKeepsLimitedApprovalUnlessBlocked() public {
        _delegate(wallet);
        _optIn(false, true);
        vm.prank(wallet);
        token.approve(spender, 50);

        _callback(true, 50);
        assertEq(token.allowance(wallet, spender), 50);

        address[] memory list = new address[](1);
        list[0] = spender;
        vm.prank(wallet);
        cleaner.setBlockedSpenders(list, true);
        _callback(true, 50);
        assertEq(token.allowance(wallet, spender), 0);
    }

    function testKeepsTrustedSpender() public {
        _delegate(wallet);
        _optIn(false, true);
        address[] memory list = new address[](1);
        list[0] = spender;
        vm.prank(wallet);
        cleaner.setTrustedSpenders(list, true);
        vm.prank(wallet);
        token.approve(spender, type(uint256).max);

        _callback(true, type(uint256).max);
        assertEq(token.allowance(wallet, spender), type(uint256).max);
    }

    function testBrokenTokenDoesNotRevertCallback() public {
        _delegate(wallet);
        _optIn(true, true);
        token.mint(wallet, 100);
        token.setBroken(true);

        vm.expectEmit(address(cleaner));
        emit PyreCleaner.CleanExecuted(wallet, address(token), address(0), 100, false, false);
        _callback(false, 100);
        assertEq(token.balanceOf(wallet), 100);
    }

    function testOwnerOnly() public {
        address[] memory list = new address[](0);
        vm.startPrank(address(0xBEEF));
        vm.expectRevert(PyreCleaner.NotOwner.selector);
        cleaner.setGuard(address(1));
        vm.expectRevert(PyreCleaner.NotOwner.selector);
        cleaner.setGlobalSpamTokens(list, true);
        vm.expectRevert(PyreCleaner.NotOwner.selector);
        cleaner.setGlobalBlockedSpenders(list, true);
        vm.expectRevert(PyreCleaner.NotOwner.selector);
        cleaner.withdraw(payable(address(0xBEEF)), 0);
        vm.stopPrank();
    }

    // --- PyreGuard ----------------------------------------------------------

    function testGuardOnlyCleaner() public {
        _delegate(wallet);
        token.mint(wallet, 100);
        vm.expectRevert(PyreGuard.NotCleaner.selector);
        PyreGuard(payable(wallet)).pyreBurn(address(token), 100);
        vm.expectRevert(PyreGuard.NotCleaner.selector);
        PyreGuard(payable(wallet)).pyreRevoke(address(token), spender);
    }

    function testDelegatedWalletStillReceivesEthAndNfts() public {
        _delegate(wallet);
        vm.deal(address(this), 1 ether);
        (bool ok,) = wallet.call{ value: 1 ether }("");
        assertTrue(ok);
        assertEq(wallet.balance, 1 ether);
        assertEq(
            PyreGuard(payable(wallet)).onERC721Received(address(0), address(0), 0, ""),
            PyreGuard.onERC721Received.selector
        );
    }
}
