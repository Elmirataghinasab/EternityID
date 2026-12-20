// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IfanCommunity} from "../../src/interfaces/IEternity.sol";

/// USDT stand-in (6 decimals).
contract MockUSD is ERC20 {
    constructor() ERC20("Tether USD", "USDT") {}

    function decimals() public pure override returns (uint8) {
        return 6;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

/// ETERNITY (ETER) stand-in. Like the live generator, `buy(usd)` pulls
/// usd + 5% levy from the caller and mints ETER at a fixed price.
contract MockGenerator is ERC20 {
    MockUSD public immutable usd;
    uint256 public usdPerEter; // USD (6 decimals) per 1 ETER
    address public treasury = address(0xBEEF);

    constructor(MockUSD usd_, uint256 usdPerEter_) ERC20("ETERNITY", "ETER") {
        usd = usd_;
        usdPerEter = usdPerEter_;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function EterToUSD(uint256 amount) public view returns (uint256) {
        return (amount * usdPerEter) / 1e18;
    }

    function buy(uint256 usdAmount) external returns (uint256 eterAmount) {
        usd.transferFrom(msg.sender, treasury, (usdAmount * 105) / 100);
        eterAmount = (usdAmount * 1e18) / usdPerEter;
        _mint(msg.sender, eterAmount);
    }
}

/// ETERNAL (ET) stand-in with a fixed ETER/ET rate. `sell` burns the ET and
/// records who should receive the proceeds.
contract MockEternal is ERC20 {
    uint256 public etPerEter; // ET (18 decimals) per 1 ETER
    address public lastSellReceiver;
    uint256 public totalSold;

    constructor(uint256 etPerEter_) ERC20("ETERNAL", "ET") {
        etPerEter = etPerEter_;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function EterToET(uint256 eterAmount) external view returns (uint256) {
        return (eterAmount * etPerEter) / 1e18;
    }

    function sell(uint256 etAmount, address receiver) external returns (uint256) {
        _burn(msg.sender, etAmount);
        lastSellReceiver = receiver;
        totalSold += etAmount;
        return etAmount;
    }
}

/// Fan community stand-in: subscriptions, star levels and Fan Pro.
contract MockFanCommunity {
    mapping(address => IfanCommunity.Fan) private _fans;
    mapping(address => uint256) private _stars;

    function setFan(address user, uint256 endOfSubscription, bool isFanPro) external {
        _fans[user].endOfSubscriptionDate = endOfSubscription;
        _fans[user].isFanPro = isFanPro;
    }

    function setStar(address user, uint256 star) external {
        _stars[user] = star;
    }

    function getFan(address fan) external view returns (IfanCommunity.Fan memory) {
        return _fans[fan];
    }

    function getStar(address fan) external view returns (uint256) {
        return _stars[fan];
    }
}
