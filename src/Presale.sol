// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {SafeERC20} from "../lib/openzeppelin-contracts/contracts/token/ERC20/utils/SafeERC20.sol";
import {IERC20} from "../lib/openzeppelin-contracts/contracts/token/ERC20/IERC20.sol";
import {ERC20} from "../lib/openzeppelin-contracts/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "../lib/openzeppelin-contracts/contracts/access/Ownable.sol";
import {IAggregator} from "./interfaces/IAggregator.sol";

contract Presale is Ownable {
    using SafeERC20 for IERC20;

    address public immutable saleTokenAddress;
    address public immutable usdtAddress;
    address public immutable usdcAddress;
    address public immutable fundsReceiverAddress;
    address public immutable dataFeedAddress;
    uint256 public immutable maxSellingAmount;
    uint256 public immutable startingTime;
    uint256 public immutable endingTime;

    uint256[][3] public phases;
    uint256 public totalSold;
    uint256 public currentPhase;

    mapping(address => bool) public isBlacklisted;
    mapping(address => uint256) public userTokenBalance;

    event TokenBuy(address indexed user, uint256 amount);

    error InvalidAddress();
    error InvalidPresaleTimes();
    error ZeroAmount();
    error UserBlacklisted();
    error PresaleNotActive();
    error PresaleNotEnded();
    error InvalidToken();
    error SoldOut();
    error NothingToClaim();
    error InvalidOraclePrice();
    error TransferFailed();

    /**
     * @notice Initializes the presale configuration and locks the tokens to be sold
     * @param _saleTokenAddress Address of the ERC20 token being sold
     * @param _usdtAddress Address of the USDT token
     * @param _usdcAddress Address of the USDC token
     * @param _fundsReceiverAddress Address that will receive the raised funds
     * @param _dataFeedAddress Chainlink ETH/USD price feed address
     * @param _maxSellingAmount Total amount of tokens available for the presale
     * @param _startingTime Unix timestamp when the presale starts
     * @param _endingTime Unix timestamp when the presale ends
     * @param _phases Matrix containing [maxTokens, usdPrice, endTime] for each of the 3 phases
     */
    constructor(
        address _saleTokenAddress,
        address _usdtAddress,
        address _usdcAddress,
        address _fundsReceiverAddress,
        address _dataFeedAddress,
        uint256 _maxSellingAmount,
        uint256 _startingTime,
        uint256 _endingTime,
        uint256[][3] memory _phases
    ) Ownable(msg.sender) {
        if (
            _saleTokenAddress == address(0) ||
            _usdtAddress == address(0) ||
            _usdcAddress == address(0) ||
            _fundsReceiverAddress == address(0) ||
            _dataFeedAddress == address(0)
        ) revert InvalidAddress();
        if (_endingTime <= _startingTime) revert InvalidPresaleTimes();
        if (_maxSellingAmount == 0) revert ZeroAmount();

        saleTokenAddress = _saleTokenAddress;
        usdtAddress = _usdtAddress;
        usdcAddress = _usdcAddress;
        fundsReceiverAddress = _fundsReceiverAddress;
        dataFeedAddress = _dataFeedAddress;
        maxSellingAmount = _maxSellingAmount;
        startingTime = _startingTime;
        endingTime = _endingTime;
        phases = _phases;

        IERC20(_saleTokenAddress).safeTransferFrom(msg.sender, address(this), _maxSellingAmount);
    }

    /**
     * @notice Adds a user to the blacklist, preventing them from participating in the presale
     * @param user Address of the user to blacklist
     */
    function blackList(address user) external onlyOwner {
        isBlacklisted[user] = true;
    }

    /**
     * @notice Removes a user from the blacklist
     * @param user Address of the user to remove from the blacklist
     */
    function removeBlacklist(address user) external onlyOwner {
        isBlacklisted[user] = false;
    }

    /**
     * @notice Advances the current phase if the phase time limit has expired
     */
    function _syncPhaseByTime() private {
        while (currentPhase < 2 && block.timestamp >= phases[currentPhase][2]) {
            currentPhase++;
        }
    }

    /**
     * @notice Advances the current phase if the token cap for the current phase is reached
     * @param amount Amount of tokens being purchased in the current transaction
     */
    function _syncPhaseBySupply(uint256 amount) private {
        while (currentPhase < 2 && totalSold + amount >= phases[currentPhase][0]) {
            currentPhase++;
        }
    }

    /**
     * @notice Purchases presale tokens using USDT or USDC
     * @param tokenUsedToBuy Address of the stablecoin used for payment
     * @param amount Amount of stablecoin tokens to spend
     */
    function buyWithStable(address tokenUsedToBuy, uint256 amount) external {
        if (isBlacklisted[msg.sender]) revert UserBlacklisted();
        if (block.timestamp < startingTime || block.timestamp > endingTime) revert PresaleNotActive();
        if (tokenUsedToBuy != usdtAddress && tokenUsedToBuy != usdcAddress) revert InvalidToken();
        if (amount == 0) revert ZeroAmount();

        _syncPhaseByTime();

        uint8 decimals = ERC20(tokenUsedToBuy).decimals();
        uint256 tokenAmountToReceive;
        if (decimals == 18) {
            tokenAmountToReceive = (amount * 1e6) / phases[currentPhase][1];
        } else {
            tokenAmountToReceive = (amount * (10 ** (18 - decimals)) * 1e6) / phases[currentPhase][1];
        }

        if (tokenAmountToReceive == 0) revert ZeroAmount();
        if (totalSold + tokenAmountToReceive > maxSellingAmount) revert SoldOut();

        _syncPhaseBySupply(tokenAmountToReceive);
        totalSold += tokenAmountToReceive;
        userTokenBalance[msg.sender] += tokenAmountToReceive;

        IERC20(tokenUsedToBuy).safeTransferFrom(msg.sender, fundsReceiverAddress, amount);

        emit TokenBuy(msg.sender, tokenAmountToReceive);
    }

    /**
     * @notice Purchases presale tokens using native Ether valued via Chainlink Data Feed
     */
    function buyWithEther() external payable {
        if (isBlacklisted[msg.sender]) revert UserBlacklisted();
        if (block.timestamp < startingTime || block.timestamp > endingTime) revert PresaleNotActive();
        if (msg.value == 0) revert ZeroAmount();

        _syncPhaseByTime();

        uint256 usdValue = (msg.value * getEtherPrice()) / 1e18;
        uint256 tokenAmountToReceive = (usdValue * 1e6) / phases[currentPhase][1];

        if (tokenAmountToReceive == 0) revert ZeroAmount();
        if (totalSold + tokenAmountToReceive > maxSellingAmount) revert SoldOut();

        _syncPhaseBySupply(tokenAmountToReceive);
        totalSold += tokenAmountToReceive;
        userTokenBalance[msg.sender] += tokenAmountToReceive;

        (bool success, ) = fundsReceiverAddress.call{value: msg.value}("");
        if (!success) revert TransferFailed();

        emit TokenBuy(msg.sender, tokenAmountToReceive);
    }

    /**
     * @notice Allows participants to claim their purchased tokens once the presale has ended
     */
    function claim() external {
        if (block.timestamp <= endingTime) revert PresaleNotEnded();

        uint256 amount = userTokenBalance[msg.sender];
        if (amount == 0) revert NothingToClaim();

        delete userTokenBalance[msg.sender];
        IERC20(saleTokenAddress).safeTransfer(msg.sender, amount);
    }

    /**
     * @notice Fetches the latest ETH/USD price from Chainlink scaled to 18 decimals
     * @return Current ETH price in USD with 18 decimals
     */
    function getEtherPrice() public view returns (uint256) {
        (, int256 price, , , ) = IAggregator(dataFeedAddress).latestRoundData();
        if (price <= 0) revert InvalidOraclePrice();
        return uint256(price) * 1e10;
    }

    /**
     * @notice Allows the owner to withdraw ERC20 tokens from the contract in case of emergency
     * @param tokenAddress Address of the ERC20 token to withdraw
     * @param amount Amount of tokens to withdraw
     */
    function emergencyERC20Withdraw(address tokenAddress, uint256 amount) external onlyOwner {
        if (amount == 0) revert ZeroAmount();
        IERC20(tokenAddress).safeTransfer(msg.sender, amount);
    }

    /**
     * @notice Allows the owner to withdraw any stuck Ether balance from the contract
     */
    function emergencyETHWithdraw() external onlyOwner {
        uint256 balance = address(this).balance;
        if (balance == 0) revert ZeroAmount();
        (bool success, ) = msg.sender.call{value: balance}("");
        if (!success) revert TransferFailed();
    }
}