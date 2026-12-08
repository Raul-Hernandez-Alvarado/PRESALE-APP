// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {SafeERC20} from "../lib/openzeppelin-contracts/contracts/token/ERC20/util/SafeERC20.sol";
import {Ownable} from "../lib/openzeppelin-contracts/contracts/access/Ownable.sol";
import {IRC20} from "../lib/forge-std/src/interfaces/IERC20.sol";

contract Presale is Ownable {
    using SafeERC20 for IERC20;
    
    address public usdtAddress;
    address public usdcAddress;
    address public fundsReceiverAddress;
    uint256 public maxSellingAmount;
    uint256 public statingTime;
    uint256 public endingTime;
    uint256[][3] public phases;

    mapping(address => bool) public isBlackListed;

    constructor(address usdtAddress_, address usdcAddress_, address fundsReceiverAddress_, uint256 startingTime_, uint256 endingTime_, uint256 maxSellingAmount_, uint256[][3] memory phases_) Ownable(msg.sender) {
        usdtAddress = usdtAddress_;
        usdcAddress = usdcAddress_;
        fundsReceiverAddress = fundsReceiverAddress_;
        maxSellingAmount = maxSellingAmount_;
        startingTime = startingTime_;
        endingTime = endingTime_;
        phases = phases_;

        require(endingTime > startingTime_, "Incorrect presale times");
    }

    /** 
     * Used to blacklist users
     * @param user_ The address of the user to be blacklisted
     */
    function blackList(address user_) external onlyOwner {
        isBlackListed[user_] = true;
    }

    function removeFromBlackList(address user) external onlyOwner {
        isBlackListed[user] = false;
    }

    function buyWithStable() external  onlyOwner {
        require(!isBlackListed[msg.sender], "User is blacklisted");
        require(block.timestamp >= startingTime, "Presale not started yet");
    }

    function emergencyWithdraw(address tokenAddress_, uint256 amount_) onlyOwner() external  {
        IERC20(tokenAddress_).safeTransfer(msg.sender, amount_);
    }

    function emergencyERCWithdraw() onlyOwner() external {
        uint256 amount = address(this).balance;
        (bool success, ) = msg.sender.call{value: balance} (); 
        require(success, "Transfer fail");
    }
}
