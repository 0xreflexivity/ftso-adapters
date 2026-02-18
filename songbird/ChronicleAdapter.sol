// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {FtsoV2Interface} from "@flarenetwork/flare-periphery-contracts/songbird/FtsoV2Interface.sol";
import {ContractRegistry} from "@flarenetwork/flare-periphery-contracts/songbird/ContractRegistry.sol";

/**
 * @title FtsoChronicleAdapterLibrary
 * @author Flare Networks
 * @notice A stateless library with logic to adapt FTSO prices to the Chronicle Protocol format.
 * @dev All state is managed by the contract that uses this library.
 */
library FtsoChronicleAdapterLibrary {
    // This struct defines the cached data that the consuming contract MUST store.
    struct DataPoint {
        uint256 value; // Value scaled to 18 decimals
        uint256 timestamp;
    }

    // Custom errors for gas savings and clarity
    error FTSO_NO_DATA();
    error NO_DATA();

    /**
     * @notice Emitted when a value is refreshed from FTSO and cached.
     * @param feedId The FTSO feed identifier.
     * @param value The latest value scaled to Chronicle decimals.
     * @param timestamp The timestamp of the value publication.
     */
    event Refreshed(
        bytes21 indexed feedId,
        uint256 indexed value,
        uint256 indexed timestamp
    );

    // Chronicle convention is often 18 decimals for crypto assets.
    uint8 private constant CHRONICLE_DECIMALS = 18;

    /**
     * @notice Fetches a price from the FTSO and updates the provided storage variable.
     * @param _latestState A storage pointer to the DataPoint struct in the calling contract.
     * @param _ftsoFeedId The FTSO feed ID to query.
     */
    function refresh(
        DataPoint storage _latestState,
        bytes21 _ftsoFeedId
    ) internal {
        FtsoV2Interface ftsoV2 = ContractRegistry.getFtsoV2();
        (uint256 rawValue, int8 ftsoDecimals, uint64 ts) = ftsoV2.getFeedById(
            _ftsoFeedId
        );
        if (ts == 0) revert FTSO_NO_DATA();

        // Scale the value to the standard 18 decimals for Chronicle compatibility.
        uint256 scaledValue = _scaleValue(
            rawValue,
            ftsoDecimals,
            int8(CHRONICLE_DECIMALS)
        );

        // Directly modify the state of the calling contract.
        _latestState.value = scaledValue;
        _latestState.timestamp = ts;

        emit Refreshed(_ftsoFeedId, scaledValue, ts);
    }

    /**
     * @notice Reads the cached price, reverting if it's not set.
     * @param _latestState A storage pointer to the cached DataPoint.
     * @return value The cached value scaled to Chronicle decimals.
     */
    function read(
        DataPoint storage _latestState
    ) internal view returns (uint256) {
        if (_latestState.timestamp == 0) revert NO_DATA();
        return _latestState.value;
    }
    /**
     * @notice Reads the cached price and its age, reverting if not set.
     * @param _latestState A storage pointer to the cached DataPoint.
     * @return value The cached value scaled to Chronicle decimals.
     * @return ageSeconds The number of seconds since the last update.
     */
    function readWithAge(
        DataPoint storage _latestState
    ) internal view returns (uint256, uint256) {
        if (_latestState.timestamp == 0) revert NO_DATA();
        return (_latestState.value, block.timestamp - _latestState.timestamp);
    }

    /**
     * @notice Safely reads the cached price without reverting.
     * @param _latestState A storage pointer to the cached DataPoint.
     * @return ok True if a value is present, false otherwise.
     * @return value The cached value when present, otherwise 0.
     */
    function tryRead(
        DataPoint storage _latestState
    ) internal view returns (bool, uint256) {
        if (_latestState.timestamp == 0) {
            return (false, 0);
        }
        return (true, _latestState.value);
    }

    /**
     * @notice Safely reads the cached price and its age without reverting.
     * @param _latestState A storage pointer to the cached DataPoint.
     * @return ok True if a value is present, false otherwise.
     * @return value The cached value when present, otherwise 0.
     * @return ageSeconds The number of seconds since the last update, otherwise 0.
     */
    function tryReadWithAge(
        DataPoint storage _latestState
    ) internal view returns (bool, uint256, uint256) {
        if (_latestState.timestamp == 0) {
            return (false, 0, 0);
        }
        return (
            true,
            _latestState.value,
            block.timestamp - _latestState.timestamp
        );
    }

    /**
     * @notice Scales a value between different decimals.
     * @dev Scales a value from one set of decimals to another.
     * @param value The value to scale.
     * @param fromDecimals The current number of decimals of `value`.
     * @param toDecimals The target number of decimals.
     * @return The scaled value.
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
