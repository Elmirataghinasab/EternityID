// SPDX-License-Identifier: MIT
pragma solidity ^0.8.2;

// External Imports
import {Igenerator, Ieternal, IfanCommunity} from "./ExternalContracts/Eternity_Interfaces.sol";
import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ERC2981, IERC2981} from "@openzeppelin/contracts/token/common/ERC2981.sol";
import {String} from "./ExternalContracts/stringlib.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract EternityIdentification is ERC721, ERC2981, Ownable {
    using SafeERC20 for IERC20;

    /*//////////////////////////////////////////////////////////////
                              STRUCTS
    //////////////////////////////////////////////////////////////*/
    struct EIDInfo {
        uint256 dateMinted;
        string username;
        address minter;
    }

    /*//////////////////////////////////////////////////////////////
                              CUSTOM ERRORS
    //////////////////////////////////////////////////////////////*/

    error CannotBuyMoreEID(); // You cannot buy more EIDs from the contract.
    error UsernameExists(); // The username is already taken.
    error TransactionFailed(); // Your transaction has failed.
    error InvalidUsernameUsage(); // You cannot use this username.
    error AlreadyMintedFreeEID(); // You have already minted your free EID.
    error NotDaoOwner(); // Caller is not the DAO owner.
    error NotAFanPro(); // Caller is not a Fan Pro.
    error InvalidUsernameLength(); // The username length is invalid.
    error TransferFailed(); // Token transfer failed.
    error NotFan(); //user is not fan

    /*//////////////////////////////////////////////////////////////
                              EVENTS
    //////////////////////////////////////////////////////////////*/

    event EIDMinted(string username, uint256 tokenId);
    event ContractURIUpdated(string newURI);
    event BaseURIUpdated(string newURI);
    event ContractsInitilaized(
        address _GC,
        address _EC,
        address _FCC,
        address _USD,
        address _DAO,
        address _Q
    );

    /*//////////////////////////////////////////////////////////////
                              CONSTANTS
    //////////////////////////////////////////////////////////////*/

    // Prices are denominated in "eter" (1 eter = 10**18)
    uint256 private constant PRICE_FOR_4_CHARACTERS = 8;
    uint256 private constant PRICE_FOR_5_CHARACTERS = 6;
    uint256 private constant PRICE_FOR_6_CHARACTERS = 4;
    uint256 private constant PRICE_FOR_7_OR_MORE_CHARACTERS = 2;

    // Predefined addresses for fee distribution (immutable constants)
    address private DAO_CONTRACT_ADDRESS =
        0xA8452Ec99ce0C64f20701dB7dD3abDb607c00496;
    address private Q_Contract_ADDRESS = address(100);

    /*//////////////////////////////////////////////////////////////
                           STATE VARIABLES
    //////////////////////////////////////////////////////////////*/

    // Token counter for EID IDs
    uint256 private _tokenId = 0;

    // Contract URI info
    string private contractURI = "www.eter.to/contractURI/EES.json";
    string private baseURI = "www.eter.to/EESs/";

    // Royalty fee (in basis points)
    uint96 private _royaltyFee = 1900;

    // External contract interfaces
    Igenerator private GC =
        Igenerator(0xD829E975B00F4cB4ccd8cEfE80525A219D2d3B15);
    IERC20 private USD = IERC20(0xc2132D05D31c914a87C6611C10748AEb04B58e8F);
    Ieternal private EC = Ieternal(0xa1340485617478F5b196669E4506b3DBE6B9D6Ea);
    IfanCommunity FCC =
        IfanCommunity(0xDD05ed9e4E14aD0133b285e84eCf836133FA3b7d);

    // Mappings
    mapping(address => uint256) private userEIDCount;
    mapping(uint256 => string) private tokenIdToUsername;
    mapping(string => uint256) private usernameToTokenId;
    mapping(string => bool) private usernameExists;
    mapping(uint256 => uint256) private unlockedEIDsByLevel;
    mapping(address => bool) private fanProFreeMinted;
    mapping(uint256 => EIDInfo) private tokenIdToEIDInfo;
    mapping(address => uint256[]) private _eidsOwned;

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    constructor() ERC721("Eternity Identification", "EID") Ownable(msg.sender) {
        // Set initial royalty info
        setRoyaltyInfo(DAO_CONTRACT_ADDRESS, _royaltyFee);

        // Approve maximum USD spending for generator contract
        USD.approve(address(GC), type(uint256).max);

        // Initialize unlocked EID counts per level
        unlockedEIDsByLevel[1] = 2;
        unlockedEIDsByLevel[2] = 4;
        unlockedEIDsByLevel[3] = 8;
        unlockedEIDsByLevel[4] = 16;
    }

    /*//////////////////////////////////////////////////////////////
                              MODIFIERS
    //////////////////////////////////////////////////////////////*/

    /// @notice Restricts function access to the DAO owner.
    modifier onlyDaoOwner() {
        if (msg.sender != DAO_CONTRACT_ADDRESS) {
            revert NotDaoOwner();
        }
        _;
    }

    /*//////////////////////////////////////////////////////////////
                              ROYALTY FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /// @notice Override supportsInterface to include ERC2981 support.
    /// @inheritdoc ERC2981
    function supportsInterface(
        bytes4 interfaceId
    ) public view override(ERC721, ERC2981) returns (bool) {
        return
            interfaceId == type(IERC2981).interfaceId ||
            super.supportsInterface(interfaceId);
    }

    /// @notice Calculates the royalty based on the sale price.
    /// @param salePrice The sale price of the EID.
    /// @return The calculated royalty fee.
    function calculateRoyalty(uint256 salePrice) public view returns (uint256) {
        return (salePrice * _royaltyFee) / 10000;
    }

    /// @notice Sets the default royalty information.
    /// @param receiver The address that will receive royalty fees.
    /// @param royaltyFee_ The royalty fee in basis points.
    function setRoyaltyInfo(
        address receiver,
        uint96 royaltyFee_
    ) public onlyOwner {
        _royaltyFee = royaltyFee_;
        _setDefaultRoyalty(receiver, _royaltyFee);
    }

    /*//////////////////////////////////////////////////////////////
                          EID MINTING FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /// @notice Buys and mints a new EID with the specified username.
    /// @param username The desired username (case-insensitive).
    /// @param paymentOption The payment option to use (0 = USD, 1 = GC, 2 = ETERNAL).
    function buy(string memory username, uint256 paymentOption) external {
        // Check if the user is fan
        _checkIsFan(msg.sender);

        // Check if the user has reached their allowed EID limit based on level
        uint256 allowedEIDs = unlockedEIDsByLevel[FCC.getStar(msg.sender)];
        if (allowedEIDs <= userEIDCount[msg.sender]) {
            revert CannotBuyMoreEID();
        }
        // Check for duplicate username (case-insensitive)
        if (usernameExists[String.upper(username)]) {
            revert UsernameExists();
        }

        // Determine the payment amount based on username length
        uint256 decimal = GC.decimals();
        uint256 decimalUnit = 10 ** decimal;
        uint256 amountToPay = decimalUnit;
        uint256 nameLength = String.length(username);
        if (nameLength == 4) {
            amountToPay *= PRICE_FOR_4_CHARACTERS;
        } else if (nameLength == 5) {
            amountToPay *= PRICE_FOR_5_CHARACTERS;
        } else if (nameLength == 6) {
            amountToPay *= PRICE_FOR_6_CHARACTERS;
        } else if (nameLength >= 7) {
            amountToPay *= PRICE_FOR_7_OR_MORE_CHARACTERS;
        } else {
            revert InvalidUsernameUsage();
        }

        // Complete the payment based on the chosen option
        bool success = _completePayment(msg.sender, paymentOption, amountToPay);
        if (!success) {
            revert TransactionFailed();
        }

        // Mint the EID and update state
        _tokenId++;
        _safeMint(msg.sender, _tokenId);
        string memory upperUsername = String.upper(username);
        EIDInfo memory newMinter = EIDInfo({
            dateMinted: block.timestamp,
            username: upperUsername,
            minter: msg.sender
        });
        tokenIdToEIDInfo[_tokenId] = newMinter;
        userEIDCount[msg.sender]++; //?
        _eidsOwned[msg.sender].push(_tokenId);
        tokenIdToUsername[_tokenId] = upperUsername;
        usernameToTokenId[upperUsername] = _tokenId;
        usernameExists[upperUsername] = true;

        emit EIDMinted(upperUsername, _tokenId);
    }

    /// @notice Mints a free EID for Fan Pro users with a 3-character username.
    /// @param username The desired username (must be exactly 3 characters).
    function getFreeEID(string calldata username) external {
        if (!FCC.getFan(msg.sender).isFanPro) {
            revert NotAFanPro();
        }
        if (fanProFreeMinted[msg.sender]) {
            revert AlreadyMintedFreeEID();
        }
        if (String.length(username) != 3) {
            revert InvalidUsernameLength();
        }
        if (usernameExists[String.upper(username)]) {
            revert UsernameExists();
        }

        _tokenId++;
        _safeMint(msg.sender, _tokenId);
        string memory upperUsername = String.upper(username);
        EIDInfo memory newMinter = EIDInfo({
            dateMinted: block.timestamp,
            username: upperUsername,
            minter: msg.sender
        });
        tokenIdToEIDInfo[_tokenId] = newMinter;
        _eidsOwned[msg.sender].push(_tokenId);
        tokenIdToUsername[_tokenId] = upperUsername;
        usernameToTokenId[upperUsername] = _tokenId;
        usernameExists[upperUsername] = true;
        fanProFreeMinted[msg.sender] = true;

        emit EIDMinted(upperUsername, _tokenId);
    }

    /// @notice Mints an EID by the DAO for a given user with a 3-character username.
    /// @param username The desired username (must be exactly 3 characters).
    /// @param user The address to receive the EID.
    function mintByDao(
        string calldata username,
        address user
    ) external onlyDaoOwner {
        if (String.length(username) != 3) {
            revert InvalidUsernameLength();
        }
        if (usernameExists[String.upper(username)]) {
            revert UsernameExists();
        }

        _tokenId++;
        _safeMint(user, _tokenId);
        string memory upperUsername = String.upper(username);
        EIDInfo memory newMinter = EIDInfo({
            dateMinted: block.timestamp,
            username: upperUsername,
            minter: msg.sender
        });
        tokenIdToEIDInfo[_tokenId] = newMinter;
        _eidsOwned[user].push(_tokenId);
        tokenIdToUsername[_tokenId] = upperUsername;
        usernameToTokenId[upperUsername] = _tokenId;
        usernameExists[upperUsername] = true;

        emit EIDMinted(upperUsername, _tokenId);
    }

    /*//////////////////////////////////////////////////////////////
                          INTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /// @notice Internal function to process payments in different tokens.
    /// @param caller The address of the caller.
    /// @param paymentOption The payment option (0 = USD, 1 = GC, 2 = ETERNAL).
    /// @param eterAmount The amount in eter to be paid.
    /// @return True if payment was successful.
    function _completePayment(
        address caller,
        uint256 paymentOption,
        uint256 eterAmount
    ) internal returns (bool) {
        if (paymentOption == 0) {
            // Payment via USD
            uint256 usdAmount = (GC.EterToUSD(eterAmount) * 100) / 95;
            require(USD.balanceOf(caller) >= usdAmount, "EES22"); //? EES
            require(USD.allowance(caller, address(this)) >= usdAmount, "EES23");

            USD.safeTransferFrom(caller, address(this), usdAmount);
            eterAmount = GC.buy((usdAmount * 100) / 105);
            bool success1 = GC.transfer(DAO_CONTRACT_ADDRESS, eterAmount / 2);
            bool success2 = GC.transfer(Q_Contract_ADDRESS, eterAmount / 2);
            if (!success1 || !success2) {
                revert TransferFailed();
            }
            return true;
        } else if (paymentOption == 1) {
            // Payment via ETER
            require(GC.balanceOf(caller) >= eterAmount, "EES24");
            require(GC.allowance(caller, address(this)) >= eterAmount, "EES25");
            bool success1 = GC.transferFrom(caller, address(this), eterAmount);
            bool success2 = GC.transfer(DAO_CONTRACT_ADDRESS, eterAmount / 2);
            bool success3 = GC.transfer(Q_Contract_ADDRESS, eterAmount / 2);
            if (!success1 || !success2 || !success3) {
                revert TransferFailed();
            }
            return true;
        } else if (paymentOption == 2) {
            // Payment via ETERNAL
            uint256 etAmount = EC.EterToET(eterAmount);
            require(EC.balanceOf(caller) >= etAmount, "EES26");
            require(EC.allowance(caller, address(this)) >= etAmount, "EES27");
            bool success1 = EC.transferFrom(caller, address(this), etAmount);
            bool success2 = EC.transfer(DAO_CONTRACT_ADDRESS, etAmount / 2);
            if (!success1 || !success2) {
                revert TransferFailed();
            }
            EC.sell(etAmount / 2, Q_Contract_ADDRESS);
            return true;
        } else {
            revert("EES28");
        }
    }

    /// @notice checks if buyer is fan
    function _checkIsFan(address fan) internal view {
        IfanCommunity.Fan memory f = FCC.getFan(fan);
        uint256 endDate = f.endOfSubscriptionDate;
        if (endDate < block.timestamp) {
            revert NotFan();
        }
    }

    /// @notice edits _eidsOwned mapping after transfer
    function _editEIDsOwned(
        uint256 tokenId,
        address oldOwner,
        address newOwner
    ) internal {
        // if (DAO.hasVoted(oldOwner)) revert("EES5"); //?

        uint256[] storage tokenIds = _eidsOwned[oldOwner];
        uint256 len = tokenIds.length;

        for (uint i = 0; i < len; i++) {
            if (tokenIds[i] == tokenId) {
                tokenIds[i] = tokenIds[len - 1];
                break;
            }
        }

        tokenIds.pop();
        _eidsOwned[newOwner].push(tokenId);
    }

    /// @inheritdoc ERC721
    function _update(
        address to,
        uint256 tokenId,
        address auth
    ) internal override(ERC721) returns (address) {
        address from = _ownerOf(tokenId);
        if (from != address(0)) {
            _editEIDsOwned(tokenId, from, to);
        }
        super._update(to, tokenId, auth);
        return from;
    }

    /*//////////////////////////////////////////////////////////////
                          CONTRACT INITIALIZE FUNCTION
    //////////////////////////////////////////////////////////////*/
    function initEternityContracts(
        address _GC,
        address _EC,
        address _FCC,
        address _USD,
        address _DAO,
        address _Q
    ) external onlyOwner {
        GC = Igenerator(_GC);
        EC = Ieternal(_EC);
        FCC = IfanCommunity(_FCC);
        USD = IERC20(_USD);
        DAO_CONTRACT_ADDRESS = _DAO;
        Q_Contract_ADDRESS = _Q;
        
        emit ContractsInitilaized(_GC, _EC, _FCC, _USD, _DAO, _Q);
    }

    /*//////////////////////////////////////////////////////////////
                              URI FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /// @notice Returns the base URI for tokens.
    /// @inheritdoc ERC721
    function _baseURI() internal view override returns (string memory) {
        return baseURI;
    }

    /// @notice Updates the base token URI.
    /// @param newURI The new base URI.
    function updateBaseURI(string memory newURI) external onlyOwner {
        baseURI = newURI;
        emit BaseURIUpdated(newURI);
    }

    /// @notice Returns the current base token URI.
    function getBaseURI() public view returns (string memory) {
        return baseURI;
    }

    /// @notice Returns the contract metadata URI.
    function getContractURI() public view returns (string memory) {
        return contractURI;
    }

    /// @notice Updates the contract metadata URI.
    /// @param newURI The new contract URI.
    function updateContractURI(string memory newURI) external onlyOwner {
        contractURI = newURI;
        emit ContractURIUpdated(newURI);
    }

    /// @notice Returns the token URI for a given tokenId.
    /// @param tokenId The token ID.
    /// @inheritdoc ERC721
    function tokenURI(
        uint256 tokenId
    ) public view override returns (string memory) {
        _requireOwned(tokenId);
        // Concatenate base URI, tokenId, and ".json"
        return string.concat(baseURI, toString(tokenId), ".json");
    }

    /*//////////////////////////////////////////////////////////////
                         STRING HELPER FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    bytes16 private constant HEX_DIGITS = "0123456789abcdef";

    /// @notice Converts a uint256 to its ASCII string decimal representation.
    /// @param value The number to convert.
    /// @return The string representation of the number.
    function toString(uint256 value) internal pure returns (string memory) {
        unchecked {
            uint256 length = Math.log10(value) + 1;
            string memory buffer = new string(length);
            uint256 ptr;
            assembly ("memory-safe") {
                ptr := add(buffer, add(32, length))
            }
            while (true) {
                ptr--;
                assembly ("memory-safe") {
                    mstore8(ptr, byte(mod(value, 10), HEX_DIGITS))
                }
                value /= 10;
                if (value == 0) break;
            }
            return buffer;
        }
    }

    /*//////////////////////////////////////////////////////////////
                          GETTER FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /// @notice Returns the number of EIDs minted by a user.
    function getUserEIDCount(address user) public view returns (uint256) {
        return userEIDCount[user];
    }

    /// @notice Checks if a username (case-insensitive) exists.
    /// @param username The username to check.
    function usernameExistsFor(
        string calldata username
    ) public view returns (bool) {
        return usernameExists[String.upper(username)];
    }

    /// @notice Returns the DAO contract address.
    function getDaoAddress() external view returns (address) {
        return DAO_CONTRACT_ADDRESS;
    }

    /// @notice Returns the secondary contract address.
    function getQContractAddress() external view returns (address) {
        return Q_Contract_ADDRESS;
    }

    /// @notice Returns the token ID associated with a username.
    /// @param username The username (case-insensitive).
    function getTokenIdByUsername(
        string memory username
    ) external view returns (uint256) {
        return usernameToTokenId[String.upper(username)];
    }

    /// @notice Returns the username associated with a token ID.
    /// @param tokenId The token ID.
    function getUsernameByTokenId(
        uint256 tokenId
    ) external view returns (string memory) {
        return tokenIdToUsername[tokenId];
    }

    /// @notice Returns the current token counter.
    function getCurrentTokenId() external view returns (uint256) {
        return _tokenId;
    }

    /// @notice Returns the owner address for a given username.
    /// @param username The username (case-insensitive).
    function usernameToUserAddress(
        string memory username
    ) external view returns (address) {
        uint256 tokenId = usernameToTokenId[String.upper(username)];
        return ownerOf(tokenId);
    }

    /// @notice Returns the tokenIds EIDInfo.
    function getEIDInfoByTokenId(
        uint256 tokenId
    ) external view returns (EIDInfo memory) {
        return tokenIdToEIDInfo[tokenId];
    }

    function hasEID(address user) external view returns (bool) {
        return balanceOf(user) > 0;
    }

    function getEIDOwned(
        address account
    ) external view returns (uint256[] memory) {
        return _eidsOwned[account];
    }

    function getEternityContracts()
        external
        view
        returns (
            address EterContract,
            address EternalContract,
            address FanContract,
            address USDcontract,
            address DAOcontract,
            address Qcontract
        )
    {
        return (
            address(GC),
            address(EC),
            address(FCC),
            address(USD),
            DAO_CONTRACT_ADDRESS,
            Q_Contract_ADDRESS
        );
    }

    /*//////////////////////////////////////////////////////////////
                              receive
    //////////////////////////////////////////////////////////////*/

    receive() external payable {
        uint256 amount = address(this).balance;
        require(amount > 0, "No Ethers in contract");

        address _owner = payable(owner());
        (bool success, ) = _owner.call{value: amount}("");

        require(success, "Transaction will fail while transfering Ethers");
    }
}
