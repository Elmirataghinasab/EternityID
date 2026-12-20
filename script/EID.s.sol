// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {EternityIdentification} from "../src/EID.sol";

/// @notice Deploys EternityIdentification wired to the Eternity contracts on Polygon.
///         DAO_ADDRESS and Q_ADDRESS (the two fee receivers) are required: there are
///         no safe defaults for them. The other addresses can be overridden for testnets.
contract EIDScript is Script {
    address constant ETERNITY = 0xD829E975B00F4cB4ccd8cEfE80525A219D2d3B15; // ETER
    address constant ETERNAL = 0xa1340485617478F5b196669E4506b3DBE6B9D6Ea; // ET
    address constant FAN_COMMUNITY = 0xDD05ed9e4E14aD0133b285e84eCf836133FA3b7d;
    address constant USDT = 0xc2132D05D31c914a87C6611C10748AEb04B58e8F;

    function run() external returns (EternityIdentification eid) {
        address dao = vm.envAddress("DAO_ADDRESS");
        address q = vm.envAddress("Q_ADDRESS");

        vm.startBroadcast();
        eid = new EternityIdentification(
            vm.envOr("ETERNITY_ADDRESS", ETERNITY),
            vm.envOr("ETERNAL_ADDRESS", ETERNAL),
            vm.envOr("FAN_COMMUNITY_ADDRESS", FAN_COMMUNITY),
            vm.envOr("USDT_ADDRESS", USDT),
            dao,
            q
        );
        vm.stopBroadcast();
        // After deploying, the Eternity owners must whitelist the new contract
        // (generator + eternal: changeWhitelist, fan community: changeAccess).
    }
}
