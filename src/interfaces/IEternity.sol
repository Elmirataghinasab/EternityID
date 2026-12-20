// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";

/// @notice The parts of the Eternity contracts (Polygon) that EternityIdentification uses.
///         The Eternity contracts themselves belong to the client and are not included here.

/// ETERNITY (ETER) token: also sells ETER for USDT.
interface Igenerator is IERC20Metadata {
    function EterToUSD(uint256 amount) external view returns (uint256);
    function buy(uint256 USDamount) external returns (uint256);
}

/// ETERNAL (ET) token.
interface Ieternal is IERC20Metadata {
    function EterToET(uint256 eterAmount) external view returns (uint256);
    function sell(uint256 ETamount, address receiver) external returns (uint256 eterAmount);
}

/// Fan community: subscriptions, star levels and Fan Pro status.
interface IfanCommunity {
    struct Fan {
        address referrer;
        bool isFanPro;
        uint256 slot;
        uint256 earning;
        uint256 endOfSubscriptionDate;
        bool[5] isAwardee;
        uint256[5] prizeEarning;
        address[] referees;
    }

    function getFan(address fan) external view returns (Fan memory);
    function getStar(address fan) external view returns (uint256);
}
