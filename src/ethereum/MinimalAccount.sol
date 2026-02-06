// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IAccount} from "lib/account-abstraction/contracts/interfaces/IAccount.sol";
import {PackedUserOperation} from "lib/account-abstraction/contracts/interfaces/PackedUserOperation.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {SIG_VALIDATION_FAILED, SIG_VALIDATION_SUCCESS} from "lib/account-abstraction/contracts/core/Helpers.sol";
import {IEntryPoint} from "lib/account-abstraction/contracts/interfaces/IEntryPoint.sol";

contract MinimalAccount is IAccount, Ownable {
    //////////////////////////////////////////////////////////////////
    //                     ERRORS                                   //
    //////////////////////////////////////////////////////////////////
    error MinimalAccount__NotFromEntryPoint();
    error MinimalAccount__NotFromEntryPointOrOwner();
    error MinimalAccount__CallFailed(bytes);

    //////////////////////////////////////////////////////////////////
    //                 STATE VARIABLES                              //
    //////////////////////////////////////////////////////////////////

    IEntryPoint private immutable i_entryPoint;

    //////////////////////////////////////////////////////////////////
    //                 MODIFIERS                                    //
    //////////////////////////////////////////////////////////////////
    modifier requireFromEntryPoint() {
        if (msg.sender != address(i_entryPoint)) {
            revert MinimalAccount__NotFromEntryPoint();
        }
        _;
    }

    modifier requireFromEntryPointOrOwner() {
        if (msg.sender != address(i_entryPoint) && msg.sender != owner()) {
            revert MinimalAccount__NotFromEntryPointOrOwner();
        }
        _;
    }

    //////////////////////////////////////////////////////////////////
    //                 CONSTRUCTOR                                  //
    //////////////////////////////////////////////////////////////////

    constructor(address entryPoint) Ownable(msg.sender) {
        i_entryPoint = IEntryPoint(entryPoint);
    }

    receive() external payable {}

    //////////////////////////////////////////////////////////////////
    //                 EXTERNAL FUNCTIONS                           //
    //////////////////////////////////////////////////////////////////

    // function that interacts with dapps on EVM compatible chains
    // Entry Point contract interacts with this function
    /**
     *
     * @param dest destination chain address
     * @param value the value or amount of ETH sent with the transaction
     * @param functionData abi encoded function data
     */

    function execute(address dest, uint256 value, bytes calldata functionData) external requireFromEntryPointOrOwner {
        // sends a transaction and checks for not success.
        (bool success, bytes memory result) = dest.call{value: value}(functionData);

        if (!success) {
            revert MinimalAccount__CallFailed(result);
        }
    }

    // For test purposes: signature will be valid if it is the MinimalAccount owner
    // Should only be callable by the Entry Point contract

    function validateUserOp(PackedUserOperation calldata userOp, bytes32 userOpHash, uint256 missingAccountFunds)
        external
        requireFromEntryPoint
        returns (uint256 validationData)
    {
        validationData = _validateSignature(userOp, userOpHash);
        // _validateNonce() - ideal to do some type of nonce validation
        _payPrefund(missingAccountFunds);
    }

    //////////////////////////////////////////////////////////////////
    //                 INTERNAL FUNCTIONS                           //
    //////////////////////////////////////////////////////////////////

    // EIP-191 version of the signed hash
    function _validateSignature(PackedUserOperation calldata userOp, bytes32 userOpHash)
        internal
        view
        returns (uint256 validationData)
    {
        // get userOpHash
        bytes32 ethSignedMessageHash = MessageHashUtils.toEthSignedMessageHash(userOpHash);
        address signer = ECDSA.recover(ethSignedMessageHash, userOp.signature);

        if (signer != owner()) {
            return SIG_VALIDATION_FAILED;
        }
        return SIG_VALIDATION_SUCCESS;
    }

    function _payPrefund(uint256 missingAccountFunds) internal {
        // paying the entry point contract the amount it is owed
        if (missingAccountFunds != 0) {
            (bool success,) = payable(msg.sender).call{value: missingAccountFunds, gas: type(uint256).max}("");
            (success);
        }
    }

    ///////////////////////////////////////////////////////
    //                 GETTERS                           //
    ///////////////////////////////////////////////////////

    function getEntryPoint() external view returns (address) {
        return address(i_entryPoint);
    }
}
