// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console} from "forge-std/Test.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {EternityIdentification} from "../../src/EID.sol";
import {IGeneratorAdmin, IEternalAdmin, IFanCommunityAdmin} from "./IEternityAdmin.sol";

/// Tests EternityIdentification against the live Eternity contracts on a Polygon fork.
/// Pinned to block 70,411,318 (April 2025), when the test wallets had active fan
/// subscriptions. Needs an archive RPC; skipped unless POLYGON_RPC_URL is set:
///   POLYGON_RPC_URL=https://polygon.drpc.org forge test --match-path "test/fork/*"
contract EIDForkTest is Test {
    uint256 constant FORK_BLOCK = 70_411_318;
    address constant DAO = 0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496;
    address constant Q = address(100);

    IERC20Metadata usdt;
    EternityIdentification system;
    IGeneratorAdmin Generator;
    IEternalAdmin Eternal;
    IFanCommunityAdmin fan;

    address usdtHolder = 0xC9dA44904AD04019676319598CFbB9dABd69817E;
    address gcHolder = 0xa1340485617478F5b196669E4506b3DBE6B9D6Ea;
    address ecHolder = 0xA3BF7E8344210265416c52E1A5Ff1B312B5eAFF1;
    address fanPro = 0x2b1f3559EbBa4CeE28e3d00520a4b40cBC5cab05;
    address user = 0x1F26cb8a4A89177bb1dee58367cF6a90F12450E3;
    address user2 = address(2);
    address user3 = address(3);
    address user4 = address(4);
    address Owner;
    uint256 initialSupply = 100e18;
    uint256 private constant DECIMAl = 10 ** 18;

    function setUp() public {
        string memory rpc = vm.envOr("POLYGON_RPC_URL", string(""));
        if (bytes(rpc).length == 0) {
            vm.skip(true);
            return;
        }
        vm.createSelectFork(rpc, FORK_BLOCK);

        usdt = IERC20Metadata(0xc2132D05D31c914a87C6611C10748AEb04B58e8F);
        Generator = IGeneratorAdmin(0xD829E975B00F4cB4ccd8cEfE80525A219D2d3B15);
        fan = IFanCommunityAdmin(0xDD05ed9e4E14aD0133b285e84eCf836133FA3b7d);
        Eternal = IEternalAdmin(0xa1340485617478F5b196669E4506b3DBE6B9D6Ea);

        system = new EternityIdentification(address(Generator), address(Eternal), address(fan), address(usdt), DAO, Q);
        Owner = system.owner();

        ///variables from other contracts

        vm.startPrank(fan.owner());
        fan.changeAccess(address(system), true);
        vm.stopPrank();

        vm.startPrank(Generator.owner());
        Generator.changeWhitelist(address(system), true);
        vm.stopPrank();

        vm.startPrank(Eternal.owner());
        Eternal.changeWhitelist(address(system), true);
        vm.stopPrank();
    }

    function fundUsdt(address receiver, uint256 amount) public {
        vm.prank(usdtHolder);
        usdt.transfer(receiver, amount);
    }

    function fundGc(address receiver, uint256 amount) public {
        vm.prank(gcHolder);
        Generator.transfer(receiver, amount);
    }

    function fundEc(address receiver, uint256 amount) public {
        vm.prank(ecHolder);
        Eternal.transfer(receiver, amount);
    }

    ///tests///

    function testForkBuyReverts() public {
        fundUsdt(user, 100 * 1e6);

        vm.startPrank(user);
        usdt.approve(address(system), 3 * DECIMAl);
        usdt.approve(address(Generator), 3 * DECIMAl);
        vm.stopPrank();

        vm.startPrank(user);
        system.buy("ABCDEFG", 0);
        vm.stopPrank();

        vm.startPrank(user);
        vm.expectRevert(EternityIdentification.UsernameExists.selector);
        system.buy("ABCDEFG", 0);
        vm.stopPrank();

        vm.startPrank(user);
        vm.expectRevert(EternityIdentification.InvalidUsernameUsage.selector);
        system.buy("A", 0);
        vm.stopPrank();

        vm.startPrank(user2);
        vm.expectRevert(EternityIdentification.NotFan.selector);
        system.buy("ABCD", 0);
        vm.stopPrank();
    }

    function testForkBuyOption16Words() public {
        fundUsdt(user, 1000e6);
        vm.startPrank(user);
        usdt.approve(address(system), 1000e6);

        uint256 usdtAmount = Generator.EterToUSD(4 * DECIMAl);
        uint256 amountToTransfer = (usdtAmount * 100) / 95;
        uint256 userBalanceBefore = usdt.balanceOf(user);
        uint256 daoBalanceBefore = Generator.balanceOf(0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496);
        uint256 secBalanceBefore = Generator.balanceOf(address(100));
        uint256 gcEquivalent = Generator.USDtoEter((amountToTransfer * 100) / 105);

        vm.startPrank(user);
        system.buy("ABCDEF", 0);
        vm.stopPrank();

        uint256 userBalanceAfter = usdt.balanceOf(user);
        uint256 daoBalanceAfter = Generator.balanceOf(0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496);
        uint256 secBalanceAfter = Generator.balanceOf(address(100));
        vm.assertEq(userBalanceBefore - userBalanceAfter, amountToTransfer);
        vm.assertEq(daoBalanceAfter - daoBalanceBefore, gcEquivalent / 2);
        vm.assertEq(secBalanceAfter - secBalanceBefore, gcEquivalent / 2);
    }

    function testForkBuyOption1() public {
        fundUsdt(user, 100 * 1e6);

        vm.startPrank(user);
        usdt.approve(address(system), 3 * DECIMAl);
        usdt.approve(address(Generator), 3 * DECIMAl);
        vm.stopPrank();

        uint256 usdtAmount = Generator.EterToUSD(2 * DECIMAl);
        uint256 amountToTransfer = (usdtAmount * 100) / 95;
        uint256 userBalanceBefore = usdt.balanceOf(user);
        uint256 daoBalanceBefore = Generator.balanceOf(0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496);
        uint256 secBalanceBefore = Generator.balanceOf(address(100));
        uint256 gcEquivalent = Generator.USDtoEter((amountToTransfer * 100) / 105);

        vm.startPrank(user);
        system.buy("ABCDEFG", 0);
        vm.stopPrank();

        uint256 userBalanceAfter = usdt.balanceOf(user);
        uint256 daoBalanceAfter = Generator.balanceOf(0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496);
        uint256 secBalanceAfter = Generator.balanceOf(address(100));
        vm.assertEq(userBalanceBefore - userBalanceAfter, amountToTransfer);
        vm.assertEq(daoBalanceAfter - daoBalanceBefore, (gcEquivalent / 2));
        vm.assertEq(secBalanceAfter - secBalanceBefore, (gcEquivalent / 2));

        assertEq(system.getUserEIDCount(user), 1);
        assertEq(system.usernameExistsFor("ABCDEFG"), true);
        assertEq(system.usernameToUserAddress("ABCDEFG"), user);
        assertEq(system.getUsernameByTokenId(1), "ABCDEFG");
        assertEq(system.getTokenIdByUsername("ABCDEFG"), 1);
        assertEq(system.getCurrentTokenId(), 1);
    }

    function testForkBuyOption2() public {
        fundGc(user, 10 * DECIMAl);

        vm.startPrank(user);
        Generator.approve(address(system), 10 * DECIMAl);
        vm.stopPrank();

        uint256 userBalanceBefore = Generator.balanceOf(user);
        uint256 daoBalanceBefore = Generator.balanceOf(0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496);
        uint256 secBalanceBefore = Generator.balanceOf(address(100));

        vm.startPrank(user);
        system.buy("ABCDEFG", 1);
        vm.stopPrank();

        uint256 userBalanceAfter = Generator.balanceOf(user);
        uint256 daoBalanceAfter = Generator.balanceOf(0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496);
        uint256 secBalanceAfter = Generator.balanceOf(address(100));

        assertEq(userBalanceBefore - userBalanceAfter, 2 * DECIMAl);
        assertEq(daoBalanceAfter - daoBalanceBefore, 1 * DECIMAl);
        assertEq(secBalanceAfter - secBalanceBefore, 1 * DECIMAl);
        assertEq(system.getUserEIDCount(user), 1);
        assertEq(system.usernameExistsFor("ABCDEFG"), true);
        assertEq(system.usernameToUserAddress("ABCDEFG"), user);
    }

    function testForkBuyOption3() public {
        fundEc(user, 10 * DECIMAl);

        uint256 contractBalanceBefore = Eternal.balanceOf(address(system));
        uint256 userBalanceBefore = Eternal.balanceOf(user);
        uint256 daoBalanceBefore = Eternal.balanceOf(0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496);
        uint256 secBalanceBefore = Generator.balanceOf(address(100));

        uint256 eternalEquivalent = Eternal.EterToET(2 * DECIMAl);

        vm.startPrank(user);
        Eternal.approve(address(system), 1000e18);
        system.buy("ABCDEFG", 2);
        vm.stopPrank();

        uint256 contractBalanceAfter = Eternal.balanceOf(address(system));
        uint256 userBalanceAfter = Eternal.balanceOf(user);
        uint256 daoBalanceAfter = Eternal.balanceOf(0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496);
        uint256 secBalanceAfter = Generator.balanceOf(address(100));

        vm.assertEq(contractBalanceAfter - contractBalanceBefore, 0);
        assertEq(userBalanceBefore - userBalanceAfter, eternalEquivalent);
        assertEq(daoBalanceAfter - daoBalanceBefore, eternalEquivalent / 2);

        uint256 secEternal = eternalEquivalent / 2;
        uint256 secEternalToReceive = (secEternal * 94) / 100;
        uint256 secEter = Eternal.ETtoEter(secEternalToReceive);
        assertApproxEqAbs(secBalanceAfter - secBalanceBefore, secEter, 1e13);

        assertEq(system.getUserEIDCount(user), 1);
        assertEq(system.usernameExistsFor("ABCDEFG"), true);
        assertEq(system.usernameToUserAddress("ABCDEFG"), user);
    }

    function testForkExceedAvailableEIDCount() public {
        fundUsdt(user, 1000e6);
        vm.startPrank(user);
        usdt.approve(address(system), 1000e6);

        system.buy("ABCDEFG", 0);
        system.buy("ABCDEFH", 0);
        system.buy("ABCDEFI", 0);
        system.buy("ABCDEFJ", 0);

        vm.stopPrank();

        vm.startPrank(user);
        vm.expectRevert(EternityIdentification.CannotBuyMoreEID.selector);
        system.buy("ABCDEFK", 0);
        vm.stopPrank();
    }

    function testForkTransferToFan() public {
        vm.startPrank(fanPro);
        system.getFreeEID("ABC");
        vm.stopPrank();

        assertEq(system.getUserEIDCount(fanPro), 0);
        assertEq(system.usernameExistsFor("ABC"), true);
        assertEq(system.usernameToUserAddress("ABC"), fanPro);
        assertEq(system.getUsernameByTokenId(1), "ABC");
        assertEq(system.getTokenIdByUsername("ABC"), 1);
        assertEq(system.getCurrentTokenId(), 1);
    }

    function testForkRevertsOnfanProFails() public {
        vm.startPrank(fanPro);
        system.getFreeEID("ABC");
        vm.expectRevert(EternityIdentification.AlreadyMintedFreeEID.selector);
        system.getFreeEID("ABD");
        vm.stopPrank();

        vm.startPrank(user2);
        vm.expectRevert(EternityIdentification.NotAFanPro.selector);
        system.getFreeEID("ABE");
        vm.stopPrank();
    }

    function testForkMintByDao() public {
        vm.startPrank(0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496);
        system.mintByDao("abc", user);
        vm.stopPrank();

        vm.startPrank(user);
        vm.expectRevert(EternityIdentification.NotDaoOwner.selector);
        system.mintByDao("abd", user2);
        vm.stopPrank();

        assertEq(system.getUserEIDCount(user), 0);
        assertEq(system.usernameExistsFor("ABC"), true);
        assertEq(system.usernameToUserAddress("ABC"), user);
        assertEq(system.getUsernameByTokenId(1), "ABC");
        assertEq(system.getTokenIdByUsername("ABC"), 1);
        assertEq(system.getCurrentTokenId(), 1);
    }

    function testForkBuyOption15Words() public {
        fundUsdt(user, 1000e6);
        vm.startPrank(user);
        usdt.approve(address(system), 1000e6);

        uint256 usdtAmount = Generator.EterToUSD(6 * DECIMAl);
        uint256 amountToTransfer = (usdtAmount * 100) / 95;
        uint256 userBalanceBefore = usdt.balanceOf(user);
        uint256 daoBalanceBefore = Generator.balanceOf(0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496);
        uint256 secBalanceBefore = Generator.balanceOf(address(100));
        uint256 gcEquivalent = Generator.USDtoEter((amountToTransfer * 100) / 105);

        vm.startPrank(user);
        system.buy("ABCDE", 0);
        vm.stopPrank();

        uint256 userBalanceAfter = usdt.balanceOf(user);
        uint256 daoBalanceAfter = Generator.balanceOf(0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496);
        uint256 secBalanceAfter = Generator.balanceOf(address(100));
        vm.assertEq(userBalanceBefore - userBalanceAfter, amountToTransfer);
        vm.assertEq(daoBalanceAfter - daoBalanceBefore, gcEquivalent / 2);
        vm.assertEq(secBalanceAfter - secBalanceBefore, gcEquivalent / 2);
    }

    function testForkBuyOption14Words() public {
        fundUsdt(user, 1000e6);
        vm.startPrank(user);
        usdt.approve(address(system), 1000e6);

        uint256 usdtAmount = Generator.EterToUSD(8 * DECIMAl);
        uint256 amountToTransfer = (usdtAmount * 100) / 95;
        uint256 userBalanceBefore = usdt.balanceOf(user);
        uint256 daoBalanceBefore = Generator.balanceOf(0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496);
        uint256 secBalanceBefore = Generator.balanceOf(address(100));
        uint256 gcEquivalent = Generator.USDtoEter((amountToTransfer * 100) / 105);

        vm.startPrank(user);
        system.buy("ABCD", 0);
        vm.stopPrank();

        uint256 userBalanceAfter = usdt.balanceOf(user);
        uint256 daoBalanceAfter = Generator.balanceOf(0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496);
        uint256 secBalanceAfter = Generator.balanceOf(address(100));
        vm.assertEq(userBalanceBefore - userBalanceAfter, amountToTransfer);
        vm.assertEq(daoBalanceAfter - daoBalanceBefore, gcEquivalent / 2);
        vm.assertEq(secBalanceAfter - secBalanceBefore, gcEquivalent / 2);
    }

    function testForkIfOwnerChangesAfterTransfer() public {
        fundUsdt(user, 1000e6);
        vm.startPrank(user);
        usdt.approve(address(system), 1000e6);

        vm.startPrank(user);
        system.buy("ABCDEFG", 0);

        assertEq(system.getUserEIDCount(user), 1);
        assertEq(system.usernameExistsFor("ABCDEFG"), true);
        assertEq(system.usernameToUserAddress("ABCDEFG"), user);

        system.transferFrom(user, user2, 1);
        vm.stopPrank();
        assertEq(system.getUserEIDCount(user2), 0);
        assertEq(system.usernameExistsFor("ABCDEFG"), true);
        assertEq(system.usernameToUserAddress("ABCDEFG"), user2);
        assertEq(system.getUserEIDCount(user), 1);
        assertEq(system.usernameExistsFor("ABCDEFG"), true);
    }

    function testForkGetters() public {
        fundUsdt(user, 100 * 1e6);

        vm.startPrank(user);
        usdt.approve(address(system), 3 * DECIMAl);
        usdt.approve(address(Generator), 3 * DECIMAl);
        vm.stopPrank();

        vm.startPrank(user);
        system.buy("ABCDEFG", 0);
        vm.stopPrank();

        vm.assertEq(system.hasEID(user), true);
        vm.assertEq(system.getEIDOwned(user).length, 1);
        vm.assertEq(system.getEIDOwned(user)[0], 1);

        vm.assertEq(system.getEIDInfoByTokenId(1).dateMinted, block.timestamp);
        vm.assertEq(system.getEIDInfoByTokenId(1).minter, user);
        vm.assertEq(system.getEIDInfoByTokenId(1).username, "ABCDEFG");

        vm.prank(user);
        system.transferFrom(user, user2, 1);

        vm.assertEq(system.hasEID(user), false);
        vm.assertEq(system.getEIDOwned(user).length, 0);

        vm.assertEq(system.hasEID(user2), true);
        vm.assertEq(system.getEIDOwned(user2).length, 1);
        vm.assertEq(system.getEIDOwned(user2)[0], 1);

        vm.assertEq(system.getEIDInfoByTokenId(1).dateMinted, block.timestamp);
        vm.assertEq(system.getEIDInfoByTokenId(1).minter, user);
        vm.assertEq(system.getEIDInfoByTokenId(1).username, "ABCDEFG");

        vm.warp(block.timestamp + 100 days);

        vm.startPrank(user);
        system.buy("ABCDEFH", 0);
        vm.stopPrank();

        vm.assertEq(system.hasEID(user), true);
        vm.assertEq(system.getEIDOwned(user).length, 1);
        vm.assertEq(system.getEIDOwned(user)[0], 2);

        vm.assertEq(system.getEIDInfoByTokenId(2).dateMinted, block.timestamp);
        vm.assertEq(system.getEIDInfoByTokenId(2).minter, user);
        vm.assertEq(system.getEIDInfoByTokenId(2).username, "ABCDEFH");

        vm.startPrank(user);
        system.buy("ABCDEFI", 0);
        vm.stopPrank();

        vm.assertEq(system.hasEID(user), true);
        vm.assertEq(system.getEIDOwned(user).length, 2);
        vm.assertEq(system.getEIDOwned(user)[0], 2);
        vm.assertEq(system.getEIDOwned(user)[1], 3);

        vm.prank(user);
        system.transferFrom(user, user2, 2);

        vm.assertEq(system.hasEID(user), true);
        vm.assertEq(system.getEIDOwned(user).length, 1);
        vm.assertEq(system.getEIDOwned(user)[0], 3);

        vm.assertEq(system.getEIDOwned(user2).length, 2);
        vm.assertEq(system.getEIDOwned(user2)[0], 1);
        vm.assertEq(system.getEIDOwned(user2)[1], 2);
    }

    ///royaltyTests///
    function testForkRoyaltyCalculation() public view {
        uint256 saleprice = DECIMAl;
        uint256 royalty = system.calculateRoyalty(saleprice);

        assertEq((saleprice * 19) / 100, royalty);
    }

    function testForkSetRoyaltyInfo() public {
        vm.startPrank(system.owner());
        system.setRoyaltyInfo(system.owner(), 1500);
        vm.stopPrank();

        uint256 saleprice = DECIMAl;
        uint256 royalty = system.calculateRoyalty(saleprice);

        assertEq((saleprice * 15) / 100, royalty);
    }

    function testForkIfURIfunctionsWork() public {
        string memory contracturi = "https://www.eter.to/contractURI/EES.json";
        string memory baseuri = "https://www.eter.to/EESs/";
        assertEq(system.getBaseURI(), baseuri);
        assertEq(system.getContractURI(), contracturi);

        vm.prank(Owner);
        system.updateBaseURI("newBaseURI");
        vm.assertEq(system.getBaseURI(), "newBaseURI");

        vm.prank(Owner);
        system.updateContractURI("newContractURI");
        vm.assertEq(system.getContractURI(), "newContractURI");
    }

    function testForkInitContracts() public {
        (
            address EterContract,
            address EternalContract,
            address FanContract,
            address USDcontract,
            address DAOcontract,
            address Qcontract
        ) = system.getEternityContracts();

        vm.assertEq(EterContract, 0xD829E975B00F4cB4ccd8cEfE80525A219D2d3B15);
        vm.assertEq(EternalContract, 0xa1340485617478F5b196669E4506b3DBE6B9D6Ea);
        vm.assertEq(FanContract, 0xDD05ed9e4E14aD0133b285e84eCf836133FA3b7d);
        vm.assertEq(USDcontract, 0xc2132D05D31c914a87C6611C10748AEb04B58e8F);
        vm.assertEq(DAOcontract, 0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496);
        vm.assertEq(Qcontract, address(100));

        vm.prank(user);
        vm.expectRevert();
        system.initEternityContracts(
            address(1000), address(1001), address(1002), address(1003), address(1004), address(1005)
        );

        vm.prank(system.owner());
        system.initEternityContracts(
            address(1000), address(1001), address(1002), address(usdt), address(1004), address(1005)
        );

        // USDT allowance moves from the old generator to the new one
        vm.assertEq(usdt.allowance(address(system), address(Generator)), 0);
        vm.assertEq(usdt.allowance(address(system), address(1000)), type(uint256).max);

        (
            address EterContract2,
            address EternalContract2,
            address FanContract2,
            address USDcontract2,
            address DAOcontract2,
            address Qcontract2
        ) = system.getEternityContracts();

        vm.assertEq(EterContract2, address(1000));
        vm.assertEq(EternalContract2, address(1001));
        vm.assertEq(FanContract2, address(1002));
        vm.assertEq(USDcontract2, address(usdt));
        vm.assertEq(DAOcontract2, address(1004));
        vm.assertEq(Qcontract2, address(1005));
    }
}
