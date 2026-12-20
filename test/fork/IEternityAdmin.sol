// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Igenerator, Ieternal, IfanCommunity} from "../../src/interfaces/IEternity.sol";

/// Extra functions of the live Eternity contracts that the fork tests use
/// (whitelisting the new EID contract and reading exchange rates).

interface IGeneratorAdmin is Igenerator {
    function owner() external returns (address);
    function changeWhitelist(address whitelist, bool add) external;
    function USDtoEter(uint256 USDamount) external view returns (uint256);
}

interface IEternalAdmin is Ieternal {
    function owner() external returns (address);
    function changeWhitelist(address whitelist, bool add) external;
    function ETtoEter(uint256 ETamount) external view returns (uint256);
}

interface IFanCommunityAdmin is IfanCommunity {
    function owner() external returns (address);
    function changeAccess(address account, bool add) external;
}
