// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Ownable} from "../lib/openzeppelin-contracts/contracts/access/Ownable.sol";

contract Presale is Ownable {
    
    address public usdtAddress;
    address public usdcAddress;
    address public fundsReceiverAddress;
    uint256 public maxSellingAmount;
    uint256[][3] public phases;

    mapping(address => bool) public isBlackListed;

    constructor(address usdtAddress_, address usdcAddress_, address fundsReceiverAddress_, uint256 maxSellingAmount_, uint256[][3] memory phases_) Ownable(msg.sender) {
        usdtAddress = usdtAddress_;
        usdcAddress = usdcAddress_;
        fundsReceiverAddress = fundsReceiverAddress_;
        maxSellingAmount = maxSellingAmount_;
        phases = phases_;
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
        


    }
}
