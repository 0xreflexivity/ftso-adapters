// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {FtsoV2Interface} from "@flarenetwork/flare-periphery-contracts/songbird/FtsoV2Interface.sol";
import {ContractRegistry} from "@flarenetwork/flare-periphery-contracts/songbird/ContractRegistry.sol";

/**
 * @title Band Standard Reference Interface
 * @author Flare Networks
 * @notice Interface describing Band's standard reference data responses.
 */
interface IStdReference {
    struct ReferenceData {
        uint256 rate;
        uint256 lastUpdatedBase;
        uint256 lastUpdatedQuote;
    }

    /**
     * @notice Get reference data for a single base/quote pair.
     * @param _base The base symbol string, e.g., "BTC".
     * @param _quote The quote symbol string, e.g., "USD".
     * @return A `ReferenceData` struct containing rate and last updated timestamps.
     */
    function getReferenceData(
        string memory _base,
        string memory _quote
    ) external view returns (ReferenceData memory);

    /**
     * @notice Get reference data in bulk for multiple base/quote pairs.
     * @param _bases Array of base symbol strings.
     * @param _quotes Array of quote symbol strings (must match bases length).
     * @return An array of `ReferenceData` structs for each pair.
     */
    function getReferenceDataBulk(
        string[] memory _bases,
        string[] memory _quotes
    ) external view returns (ReferenceData[] memory);
}

/**
 * @title FTSO Band Adapter Library
 * @author Flare Networks
 * @notice Utility library to adapt Band price references to FTSO feed IDs and decimals.
 */
library FtsoBandAdapterLibrary {
    uint8 private constant BAND_DECIMALS = 18;
    bytes1 private constant FTSO_CRYPTO_CATEGORY = bytes1(0x01);

    // Custom errors for gas savings and clarity
    error FtsoFeedNotAvailable();
    error MismatchedInputLengths();
    error FeedNameTooLong();

    /**
     * @notice Fetches Band reference data for a base/quote pair using FTSO feeds.
     * @param _base The base symbol string, e.g., "BTC".
     * @param _quote The quote symbol string, e.g., "USD".
     * @return A `IStdReference.ReferenceData` struct with scaled rate and timestamps.
     */
    function getReferenceData(
        string memory _base,
        string memory _quote
    ) internal returns (IStdReference.ReferenceData memory) {
        FtsoV2Interface ftsoV2 = ContractRegistry.getFtsoV2();
        bytes21 ftsoFeedId = _constructFeedId(_base, _quote);
        (uint256 rawValue, int8 ftsoDecimals, uint64 ts) = ftsoV2.getFeedById(
            ftsoFeedId
        );
        if (ts == 0) revert FtsoFeedNotAvailable();
        uint256 scaledRate = _scaleValue(
            rawValue,
            ftsoDecimals,
            int8(BAND_DECIMALS)
        );
        return
            IStdReference.ReferenceData({
                rate: scaledRate,
                lastUpdatedBase: ts,
                lastUpdatedQuote: ts
            });
    }

    /**
     * @notice Fetches Band reference data for multiple base/quote pairs.
     * @param _bases Array of base symbol strings.
     * @param _quotes Array of quote symbol strings.
     * @return Array of reference data for each corresponding base/quote pair.
     */
    function getReferenceDataBulk(
        string[] memory _bases,
        string[] memory _quotes
    ) internal returns (IStdReference.ReferenceData[] memory) {
        if (_bases.length != _quotes.length) revert MismatchedInputLengths();
        IStdReference.ReferenceData[]
            memory results = new IStdReference.ReferenceData[](_bases.length);
        for (uint256 i = 0; i < _bases.length; ++i) {
            results[i] = getReferenceData(_bases[i], _quotes[i]);
        }
        return results;
    }

    /**
     * @dev Constructs a bytes21 FTSO feed ID from base/quote strings.
     * This version correctly pads the value to the right to match FTSO's format.
     * @param _base The base symbol string, e.g., "BTC".
     * @param _quote The quote symbol string, e.g., "USD".
     * @return The bytes21 feed ID.
     * @notice This function is used to construct a bytes21 feed ID from base/quote strings.
     */
    function _constructFeedId(
        string memory _base,
        string memory _quote
    ) private pure returns (bytes21) {
        bytes memory feedName = bytes.concat(bytes(_base), "/", bytes(_quote));
        if (feedName.length > 20) revert FeedNameTooLong();

        bytes memory buffer = new bytes(21);
        buffer[0] = FTSO_CRYPTO_CATEGORY;

        for (uint256 i = 0; i < feedName.length; ++i) {
            buffer[i + 1] = feedName[i];
        }

        bytes21 feedId;
        // solhint-disable-next-line no-inline-assembly
        assembly {
            // Load the 21 bytes from the buffer into the feedId variable.
            // mload reads 32 bytes, but Solidity correctly truncates it to bytes21.
            feedId := mload(add(buffer, 0x20))
        }
        return feedId;
    }

    /**
     * @notice Scales a value between different decimals.
     * @dev Scales a value from one set of decimals to another.
     * @param value The value to scale.
     * @param fromDecimals The current number of decimals of `value`.
     * @param toDecimals The target number of decimals.
     * @return The scaled value.
     * @notice This function is used to scale values from one set of decimals to another.
     */
    function _scaleValue(
        uint256 value,
        int8 fromDecimals,
        int8 toDecimals
    ) private pure returns (uint256) {
        if (fromDecimals == toDecimals) return value;
        if (fromDecimals < toDecimals) {
            return value * (10 ** uint256(uint8(toDecimals - fromDecimals)));
        } else {
            return value / (10 ** uint256(uint8(fromDecimals - toDecimals)));
        }
    }
}
