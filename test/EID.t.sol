// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import {IERC721Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {IERC2981} from "@openzeppelin/contracts/interfaces/IERC2981.sol";
import {EternityIdentification} from "../src/EID.sol";
import {MockUSD, MockGenerator, MockEternal, MockFanCommunity} from "./mocks/EternityMocks.sol";

contract EIDTest is Test {
    EternityIdentification eid;
    MockUSD usd;
    MockGenerator eter;
    MockEternal et;
    MockFanCommunity fans;

    address owner = makeAddr("owner");
    address dao = makeAddr("dao");
    address q = makeAddr("q");
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");

    uint8 constant PAY_USD = 0;
    uint8 constant PAY_ETER = 1;
    uint8 constant PAY_ET = 2;

    function setUp() public {
        usd = new MockUSD();
        eter = new MockGenerator(usd, 2e6); // 1 ETER = 2 USDT
        et = new MockEternal(3e18); // 1 ETER = 3 ET
        fans = new MockFanCommunity();

        vm.prank(owner);
        eid = new EternityIdentification(address(eter), address(et), address(fans), address(usd), dao, q);

        _makeFan(alice, 1);
        _makeFan(bob, 1);
    }

    // ---------- helpers ----------
    function _makeFan(address user, uint256 star) internal {
        fans.setFan(user, block.timestamp + 30 days, false);
        fans.setStar(user, star);
    }

    function _buyWithEter(address user, string memory name) internal returns (uint256 id) {
        eter.mint(user, 100e18);
        vm.startPrank(user);
        eter.approve(address(eid), type(uint256).max);
        eid.buy(name, PAY_ETER);
        vm.stopPrank();
        id = eid.getCurrentTokenId();
    }

    // =========================================================
    // deployment
    // =========================================================

    function test_Constructor() public view {
        assertEq(eid.name(), "Eternity Identification");
        assertEq(eid.symbol(), "EID");
        assertEq(eid.owner(), owner);
        (address g, address e, address f, address u, address d, address qq) = eid.getEternityContracts();
        assertEq(g, address(eter));
        assertEq(e, address(et));
        assertEq(f, address(fans));
        assertEq(u, address(usd));
        assertEq(d, dao);
        assertEq(qq, q);
        assertEq(usd.allowance(address(eid), address(eter)), type(uint256).max);
    }

    function test_RevertWhen_ConstructedWithZeroAddress() public {
        vm.expectRevert(EternityIdentification.ZeroAddress.selector);
        new EternityIdentification(address(eter), address(et), address(fans), address(usd), dao, address(0));
    }

    function test_SupportsInterfaces() public view {
        assertTrue(eid.supportsInterface(type(IERC721).interfaceId));
        assertTrue(eid.supportsInterface(type(IERC2981).interfaceId));
    }

    // =========================================================
    // buying
    // =========================================================

    function test_BuyWithEter_SplitsPaymentAndMints() public {
        eter.mint(alice, 100e18);
        vm.startPrank(alice);
        eter.approve(address(eid), type(uint256).max);
        vm.expectEmit(address(eid));
        emit EternityIdentification.EIDMinted("ALICE", 1);
        eid.buy("alice", PAY_ETER);
        vm.stopPrank();
        uint256 id = eid.getCurrentTokenId();

        assertEq(id, 1);
        assertEq(eid.ownerOf(1), alice);
        // 5 characters = 6 ETER, half to the DAO and half to Q
        assertEq(eter.balanceOf(dao), 3e18);
        assertEq(eter.balanceOf(q), 3e18);
        assertEq(eter.balanceOf(alice), 94e18);
        assertEq(eter.balanceOf(address(eid)), 0);

        assertEq(eid.getUsernameByTokenId(1), "ALICE");
        assertEq(eid.getTokenIdByUsername("Alice"), 1);
        assertEq(eid.usernameToUserAddress("ALICE"), alice);
        assertEq(eid.getUserEIDCount(alice), 1);
        assertTrue(eid.hasEID(alice));
        EternityIdentification.EIDInfo memory info = eid.getEIDInfoByTokenId(1);
        assertEq(info.username, "ALICE");
        assertEq(info.minter, alice);
        assertEq(info.dateMinted, block.timestamp);
    }

    function test_PriceDependsOnUsernameLength() public {
        _makeFan(alice, 4); // allows 16 EIDs
        string[4] memory names = ["abcd", "abcde", "abcdef", "abcdefghij"];
        uint256[4] memory prices = [uint256(8e18), 6e18, 4e18, 2e18];
        eter.mint(alice, 100e18);
        vm.startPrank(alice);
        eter.approve(address(eid), type(uint256).max);
        for (uint256 i = 0; i < 4; i++) {
            uint256 before = eter.balanceOf(alice);
            eid.buy(names[i], PAY_ETER);
            assertEq(before - eter.balanceOf(alice), prices[i], names[i]);
        }
        vm.stopPrank();
    }

    function test_BuyWithUsd() public {
        usd.mint(alice, 100e6);
        vm.startPrank(alice);
        usd.approve(address(eid), type(uint256).max);
        eid.buy("alicia", PAY_USD); // 6 characters = 4 ETER = 8 USDT
        vm.stopPrank();

        // user pays the ETER price + 5.26% (x 100 / 95)
        uint256 price = 8e6;
        uint256 paid = (price * 100) / 95;
        assertEq(usd.balanceOf(alice), 100e6 - paid);
        // EID buys ETER with it and splits that ETER between the DAO and Q
        uint256 bought = (((paid * 100) / 105) * 1e18) / 2e6;
        assertEq(eter.balanceOf(dao), bought / 2);
        assertEq(eter.balanceOf(q), bought / 2);
        // only rounding dust can stay behind
        assertLe(usd.balanceOf(address(eid)), 1);
        assertEq(eid.ownerOf(1), alice);
    }

    function test_BuyWithEternal() public {
        et.mint(alice, 100e18);
        vm.startPrank(alice);
        et.approve(address(eid), type(uint256).max);
        eid.buy("alicia", PAY_ET); // 4 ETER = 12 ET
        vm.stopPrank();

        assertEq(et.balanceOf(alice), 88e18);
        assertEq(et.balanceOf(dao), 6e18); // half to the DAO
        assertEq(et.totalSold(), 6e18); // other half sold for Q
        assertEq(et.lastSellReceiver(), q);
        assertEq(et.balanceOf(address(eid)), 0);
    }

    function test_UsernamesAreCaseInsensitive() public {
        _buyWithEter(alice, "Satoshi");
        assertTrue(eid.usernameExistsFor("SATOSHI"));
        eter.mint(bob, 100e18);
        vm.startPrank(bob);
        eter.approve(address(eid), type(uint256).max);
        vm.expectRevert(EternityIdentification.UsernameExists.selector);
        eid.buy("satoshi", PAY_ETER);
        vm.stopPrank();
    }

    function test_RevertWhen_NotAFan() public {
        fans.setFan(alice, block.timestamp - 1, false); // subscription expired
        vm.prank(alice);
        vm.expectRevert(EternityIdentification.NotFan.selector);
        eid.buy("alice", PAY_ETER);
    }

    function test_RevertWhen_StarLevelZero() public {
        _makeFan(alice, 0);
        vm.prank(alice);
        vm.expectRevert(EternityIdentification.CannotBuyMoreEID.selector);
        eid.buy("alice", PAY_ETER);
    }

    function test_StarLevelLimitsPurchases() public {
        // star 1 = 2 EIDs, star 2 = 4, star 3 = 8, star 4 = 16
        _buyWithEter(alice, "alice1");
        _buyWithEter(alice, "alice2");
        vm.prank(alice);
        vm.expectRevert(EternityIdentification.CannotBuyMoreEID.selector);
        eid.buy("alice3", PAY_ETER);

        fans.setStar(alice, 2);
        _buyWithEter(alice, "alice3");
        assertEq(eid.getUserEIDCount(alice), 3);
    }

    function test_RevertWhen_UsernameTooShortToBuy() public {
        eter.mint(alice, 100e18);
        vm.startPrank(alice);
        eter.approve(address(eid), type(uint256).max);
        vm.expectRevert(EternityIdentification.InvalidUsernameUsage.selector);
        eid.buy("abc", PAY_ETER); // 3-letter names are free/DAO-only
        vm.stopPrank();
    }

    function test_RevertWhen_InvalidPaymentOption() public {
        vm.prank(alice);
        vm.expectRevert(bytes("EES28"));
        eid.buy("alice", 3);
    }

    function test_RevertWhen_NotApproved() public {
        eter.mint(alice, 100e18);
        vm.prank(alice);
        vm.expectRevert(bytes("EES25"));
        eid.buy("alice", PAY_ETER);
    }

    function testFuzz_PriceForAnyLongName(uint8 extra) public {
        uint256 len = 7 + (uint256(extra) % 40);
        bytes memory name = new bytes(len);
        for (uint256 i = 0; i < len; i++) {
            name[i] = bytes1(uint8(0x61 + (i % 26)));
        }
        eter.mint(alice, 100e18);
        vm.startPrank(alice);
        eter.approve(address(eid), type(uint256).max);
        eid.buy(string(name), PAY_ETER);
        vm.stopPrank();
        assertEq(eter.balanceOf(alice), 98e18); // 7+ characters = 2 ETER
    }

    // =========================================================
    // free EID and DAO mint
    // =========================================================

    function test_FanProGetsOneFreeThreeLetterEID() public {
        fans.setFan(alice, block.timestamp + 1 days, true);
        vm.prank(alice);
        eid.getFreeEID("abc");
        assertEq(eid.ownerOf(1), alice);
        assertEq(eid.getUserEIDCount(alice), 0); // does not use up the purchase limit

        vm.prank(alice);
        vm.expectRevert(EternityIdentification.AlreadyMintedFreeEID.selector);
        eid.getFreeEID("xyz");
    }

    function test_RevertWhen_FreeEIDNotFanPro() public {
        vm.prank(alice);
        vm.expectRevert(EternityIdentification.NotAFanPro.selector);
        eid.getFreeEID("abc");
    }

    function test_RevertWhen_FreeEIDWrongLength() public {
        fans.setFan(alice, block.timestamp + 1 days, true);
        vm.prank(alice);
        vm.expectRevert(EternityIdentification.InvalidUsernameLength.selector);
        eid.getFreeEID("abcd");
    }

    function test_DaoCanMintThreeLetterEID() public {
        vm.prank(dao);
        eid.mintByDao("ETH", bob);
        assertEq(eid.ownerOf(1), bob);
        assertEq(eid.getEIDInfoByTokenId(1).minter, dao);

        vm.prank(dao);
        vm.expectRevert(EternityIdentification.UsernameExists.selector);
        eid.mintByDao("eth", alice);
    }

    function test_RevertWhen_NonDaoMints() public {
        vm.prank(alice);
        vm.expectRevert(EternityIdentification.NotDaoOwner.selector);
        eid.mintByDao("abc", alice);
    }

    // =========================================================
    // transfers
    // =========================================================

    function test_TransferUpdatesOwnedList() public {
        _buyWithEter(alice, "alice1");
        _buyWithEter(alice, "alice2");
        vm.prank(alice);
        eid.transferFrom(alice, bob, 1);

        uint256[] memory aliceIds = eid.getEIDOwned(alice);
        uint256[] memory bobIds = eid.getEIDOwned(bob);
        assertEq(aliceIds.length, 1);
        assertEq(aliceIds[0], 2);
        assertEq(bobIds.length, 1);
        assertEq(bobIds[0], 1);
        assertEq(eid.usernameToUserAddress("alice1"), bob);
    }

    // =========================================================
    // metadata and royalties
    // =========================================================

    function test_TokenURI() public {
        _buyWithEter(alice, "alice");
        assertEq(eid.tokenURI(1), "https://www.eter.to/EESs/1.json");
        vm.expectRevert(abi.encodeWithSelector(IERC721Errors.ERC721NonexistentToken.selector, 2));
        eid.tokenURI(2);
    }

    function test_OwnerUpdatesURIs() public {
        vm.startPrank(owner);
        eid.updateBaseURI("ipfs://cid/");
        eid.updateContractURI("ipfs://contract.json");
        vm.stopPrank();
        assertEq(eid.getBaseURI(), "ipfs://cid/");
        assertEq(eid.getContractURI(), "ipfs://contract.json");
    }

    function test_RoyaltiesGoToDao() public view {
        (address receiver, uint256 amount) = eid.royaltyInfo(1, 10_000);
        assertEq(receiver, dao);
        assertEq(amount, 1_900); // 19%
        assertEq(eid.calculateRoyalty(10_000), 1_900);
    }

    function test_RevertWhen_NonOwnerChangesSettings() public {
        bytes memory err = abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice);
        vm.startPrank(alice);
        vm.expectRevert(err);
        eid.updateBaseURI("x");
        vm.expectRevert(err);
        eid.setRoyaltyInfo(alice, 100);
        vm.expectRevert(err);
        eid.initEternityContracts(address(1), address(1), address(1), address(usd), address(1), address(1));
        vm.stopPrank();
    }

    // =========================================================
    // admin
    // =========================================================

    /// The generator must be re-approved to spend USDT when the contracts change
    /// (the original version forgot this, which broke USDT payments).
    function test_InitEternityContractsMovesUsdAllowance() public {
        MockGenerator newEter = new MockGenerator(usd, 1e6);
        vm.prank(owner);
        eid.initEternityContracts(address(newEter), address(et), address(fans), address(usd), dao, q);

        assertEq(usd.allowance(address(eid), address(eter)), 0);
        assertEq(usd.allowance(address(eid), address(newEter)), type(uint256).max);

        usd.mint(alice, 100e6);
        vm.startPrank(alice);
        usd.approve(address(eid), type(uint256).max);
        eid.buy("alicia", PAY_USD);
        vm.stopPrank();
        assertGt(newEter.balanceOf(dao), 0);
    }

    function test_ReceivedEthGoesToOwner() public {
        vm.deal(alice, 1 ether);
        vm.prank(alice);
        (bool ok,) = address(eid).call{value: 1 ether}("");
        assertTrue(ok);
        assertEq(owner.balance, 1 ether);
    }
}
