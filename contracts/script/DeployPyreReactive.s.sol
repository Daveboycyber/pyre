// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script, console } from "forge-std/Script.sol";
import { PyreReactive } from "../PyreReactive.sol";

/// @notice Step 2 (Lasna): deploy PyreReactive for the protected wallets.
/// @dev Fails before broadcasting if the address would not match AUTHORIZED_REACTIVE,
///      because the cleaner would then reject every callback.
contract DeployPyreReactive is Script {
    uint256 constant BASE_SEPOLIA = 84532;

    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address cleaner = vm.envAddress("CLEANER");
        address expected = vm.envAddress("AUTHORIZED_REACTIVE");
        address[] memory wallets = vm.envAddress("WALLETS", ",");
        uint256 funding = vm.envOr("REACTIVE_FUNDING", uint256(1 ether));

        address deployer = vm.addr(pk);
        address predicted = vm.computeCreateAddress(deployer, vm.getNonce(deployer));
        require(predicted == expected, "next Lasna address != AUTHORIZED_REACTIVE; redeploy the cleaner");

        vm.startBroadcast(pk);
        PyreReactive reactive = new PyreReactive{ value: funding }(BASE_SEPOLIA, cleaner, wallets);
        vm.stopBroadcast();

        console.log("PyreReactive:", address(reactive));
    }
}
