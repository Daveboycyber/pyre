// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import "forge-std/Test.sol";
import "../PyreReactive.sol";
import "../PyreCleaner.sol";

contract PyreReactiveTest is Test {
    PyreReactive reactive;
    PyreCleaner cleaner;

    address constant SYSTEM = 0x8888888888888888888888888888888888888888;
    address constant CALLBACK_PROXY = address(0xCA11);
    uint256 constant ORIGIN_CHAIN = 84532; // Base Sepolia

    function setUp() public {
        // Deploy cleaner first so we can pass its address
        cleaner = new PyreCleaner(CALLBACK_PROXY, address(0)); // reactive address filled after

        // Deploy reactive (constructor will try to subscribe — we mock SYSTEM)
        vm.mockCall(
            SYSTEM,
            abi.encodeWithSelector(ISystemContract.subscribe.selector),
            ""
        );

        reactive = new PyreReactive(ORIGIN_CHAIN, address(cleaner));

        // Update cleaner with the real reactive address (in a real deploy you set this correctly)
        // For the test we redeploy cleaner with the correct authorized address
        cleaner = new PyreCleaner(CALLBACK_PROXY, address(reactive));
    }

    function testReactRequestsCallback() public {
        IReactive.LogRecord memory log;
        log.chainId = ORIGIN_CHAIN;
        log.contractAddress = address(0x1111);
        log.topic0 = 0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef; // Transfer
        log.topic1 = uint256(uint160(address(0x2222))); // wallet
        log.topic2 = uint256(uint160(address(0x3333)));

        vm.mockCall(
            SYSTEM,
            abi.encodeWithSelector(ISystemContract.requestCallbackV_1_0.selector),
            ""
        );

        vm.prank(SYSTEM);
        reactive.react(log);

        // Further assertions on the exact payload can be added with vm.expectCall
    }

    function testCleanerRejectsUnauthorized() public {
        vm.expectRevert(PyreCleaner.NotAuthorized.selector);
        cleaner.onCleanRequest(address(reactive), address(1), address(2), 0, false);
    }

    function testCleanerAcceptsAuthorizedCallback() public {
        vm.prank(CALLBACK_PROXY);
        cleaner.onCleanRequest(address(reactive), address(1), address(2), 100, true);

        // Event was emitted (can be asserted with vm.expectEmit if desired)
    }
}
