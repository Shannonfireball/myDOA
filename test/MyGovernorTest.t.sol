// SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import { Test, console } from "forge-std/Test.sol";
import { Box } from "../src/Box.sol";
import { MyGovernor } from "../src/MyGovernor.sol";
import { TimeLock } from "../src/TimeLock.sol";
import { GovToken } from "../src/GovToken.sol";


contract MyGovernorTest is Test {
    Box box;
    MyGovernor myGovernor;
    TimeLock timeLock;
    GovToken govToken;


    address bob = makeAddr("bob");
    address alice = makeAddr("alice");

    uint256 constant INITIAL_SUPPLY = 100 ether;
    uint256 constant MIN_DELAy = 3600; // 1 hour
    uint256 constant VOTING_DELAY = 1;
    uint256 constant VOTING_PERIOD = 50400;

    address[] proposers;
    address[] executors;
    uint256[] values;
    bytes[] calldatas;
    address[] targets;


    function setUp() external {
        govToken = new GovToken();

        govToken.mint( alice, INITIAL_SUPPLY );
        vm.startPrank(alice);

        govToken.delegate( alice );// voting power
        timeLock = new TimeLock(MIN_DELAy, proposers, executors);
        myGovernor = new MyGovernor(govToken, timeLock);

        bytes32 proposerRole = timeLock.PROPOSER_ROLE();
        bytes32 executorRole = timeLock.EXECUTOR_ROLE();
        bytes32 adminRole = timeLock.DEFAULT_ADMIN_ROLE();

        timeLock.grantRole(proposerRole, address(myGovernor));
        timeLock.grantRole(executorRole, address(0));
        timeLock.revokeRole(adminRole, alice);

        vm.stopPrank();

        box = new Box();
        box.transferOwnership(address(timeLock));

    }

    function testCannotUpdateBoxWithoutGovernance() public {
        vm.expectRevert();
        box.store(1);
    }

    function testUpdateBoxWithGovernance() public {
        uint256 valueToStore = 777;
        string memory description = "Store 1 in box";
        bytes memory encodedFunctionCall = abi.encodeWithSignature("store(uint256)", valueToStore);
        
        values.push(0);
        calldatas.push(encodedFunctionCall);
        targets.push(address(box));

        // propose to the DOA
        uint256 proposalId = myGovernor.propose(targets, values, calldatas, description);

        // view proposal state
        console.log("proposal state: ", uint256(myGovernor.state(proposalId)));

        vm.warp( block.timestamp + VOTING_DELAY + 1 );
        vm.roll( block.number + VOTING_DELAY + 1 );

        console.log("proposal state: ", uint256(myGovernor.state(proposalId)));

        // vote
        string memory reason = "cause the sky is high";
        uint8 voteWay = 1; // for, yes 
        vm.prank(alice);
        myGovernor.castVoteWithReason(proposalId, voteWay, reason);

        // pass time
        vm.warp( block.timestamp + VOTING_PERIOD + 1 );
        vm.roll( block.number + VOTING_PERIOD + 1 );

        // queue the transaction
        bytes32 descriptionHash = keccak256(abi.encodePacked(description));
        myGovernor.queue(targets, values, calldatas, descriptionHash);

        // pass time
        vm.warp( block.timestamp + MIN_DELAy + 1 );
        vm.roll( block.number + MIN_DELAy + 1 );

        // execute

        myGovernor.execute(targets, values, calldatas, descriptionHash);
        console.log("box.getNumber() state: ", box.getNumber());

        assert(box.getNumber() == valueToStore);

    }

}