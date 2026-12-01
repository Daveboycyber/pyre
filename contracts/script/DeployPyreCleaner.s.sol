// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import "forge-std/Script.sol";
import "../PyreCleaner.sol";
import { IPayable } from "@reactive/interfaces/IPayable.sol";

contract DeployPyreCleaner is Script {
    // Base Sepolia callback proxy (from Reactive docs)
    address payable constant BASE_SEPOLIA_CALLBACK_PROXY = payable(0x476F44b11F5C942c58f4c8E3d0300E5710743585);

    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address authorizedReactive = vm.envAddress("AUTHORIZED_REACTIVE"); // address of PyreReactive once deployed, or placeholder

        vm.startBroadcast(deployerPrivateKey);

        PyreCleaner cleaner = new PyreCleaner(
            IPayable(BASE_SEPOLIA_CALLBACK_PROXY),
            authorizedReactive
        );

        vm.stopBroadcast();

        console.log("PyreCleaner deployed at:", address(cleaner));
    }
}
