// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script, console } from "forge-std/Script.sol";
import { PyreCleaner } from "../PyreCleaner.sol";
import { PyreGuard } from "../PyreGuard.sol";
import { IPayable } from "@reactive/interfaces/IPayable.sol";

/// @notice Step 1 (Base Sepolia): deploy PyreCleaner + PyreGuard and wire them together.
/// @dev AUTHORIZED_REACTIVE must be the address PyreReactive WILL have on Lasna:
///        cast compute-address $DEPLOYER --nonce $(cast nonce $DEPLOYER --rpc-url $LASNA_RPC)
///      Deploy the reactive contract as the very next transaction from that account on Lasna.
contract DeployPyreCleaner is Script {
    address payable constant BASE_SEPOLIA_CALLBACK_PROXY = payable(0x476F44b11F5C942c58f4c8E3d0300E5710743585);

    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address authorizedReactive = vm.envAddress("AUTHORIZED_REACTIVE");
        uint256 funding = vm.envOr("CLEANER_FUNDING", uint256(0.01 ether));

        vm.startBroadcast(pk);
        PyreCleaner cleaner = new PyreCleaner{ value: funding }(IPayable(BASE_SEPOLIA_CALLBACK_PROXY), authorizedReactive);
        PyreGuard guard = new PyreGuard(address(cleaner));
        cleaner.setGuard(address(guard));
        vm.stopBroadcast();

        console.log("PyreCleaner:", address(cleaner));
        console.log("PyreGuard:  ", address(guard));
        console.log("Trusts reactive:", authorizedReactive);
    }
}
