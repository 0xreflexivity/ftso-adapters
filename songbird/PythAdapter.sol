// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {FtsoV2Interface} from "@flarenetwork/flare-periphery-contracts/songbird/FtsoV2Interface.sol";
import {ContractRegistry} from "@flarenetwork/flare-periphery-contracts/songbird/ContractRegistry.sol";
import {PythStructs} from "@pythnetwork/pyth-sdk-solidity/PythStructs.sol";

/**
 * @title FtsoPythAdapterLibrary
 * @author Flare Networks
 * @notice A stateless library containing the logic to adapt FTSO prices to the Pyth format.
 * @dev All state is managed by the contract that uses this library.
 */
library FtsoPythAdapterLibrary {
    /**
     * @notice Emitted when a price is refreshed from FTSO and cached.
     * @param feedId The FTSO feed identifier.
     * @param priceId The Pyth price identifier.
     * @param price The latest price value.
     * @param expo The exponent for the price decimals.
     * @param publishTime The timestamp of the price publication.
     */
    event Refreshed(
        bytes21 indexed feedId,
        bytes32 indexed priceId,
        int64 price,
        int32 expo,
        uint256 indexed publishTime
    );

    // Custom errors for gas savings and clarity
    error FTSO_NO_DATA();
    error INVALID_PRICE_ID();
    error NO_DATA();
    error STALE_PRICE();

    /**
     * @notice Fetches a price from the FTSO and updates the provided storage variable.
     * @param _latestPrice A storage pointer to the Price struct in the calling contract.
     * @param _ftsoFeedId The FTSO feed ID to query.
     * @param _pythPriceId The corresponding Pyth Price ID for events and validation.
     */
    function refresh(
        PythStructs.Price storage _latestPrice,
        bytes21 _ftsoFeedId,
        bytes32 _pythPriceId
    ) internal {
        FtsoV2Interface ftsoV2 = ContractRegistry.getFtsoV2();
        (uint256 rawValue, int8 ftsoDecimals, uint64 ts) = ftsoV2.getFeedById(
            _ftsoFeedId
        );
        if (ts == 0) revert FTSO_NO_DATA();

        // Directly modify the state of the calling contract
        _latestPrice.price = int64(uint64(rawValue));
        _latestPrice.conf = 0; // FTSO does not provide a confidence interval
        _latestPrice.expo = -ftsoDecimals;
        _latestPrice.publishTime = ts;

        emit Refreshed(
            _ftsoFeedId,
            _pythPriceId,
            _latestPrice.price,
            _latestPrice.expo,
            _latestPrice.publishTime
        );
    }

    /**
     * @notice Reads and validates the cached price data from the provided storage variable.
     * @param _latestPrice A storage pointer to the cached Price struct.
     * @param _pythPriceId The expected Pyth price ID for validation.
     * @param _id The provided Pyth price ID to validate.
     * @param _age The maximum allowed age (in seconds) since publish time.
     * @return The validated cached `Price` value.
     */
    function getPriceNoOlderThan(
        PythStructs.Price storage _latestPrice,
        bytes32 _pythPriceId,
        bytes32 _id,
        uint256 _age
    ) internal view returns (PythStructs.Price memory) {
        if (_id != _pythPriceId) revert INVALID_PRICE_ID();
        if (_latestPrice.publishTime == 0) revert NO_DATA();
        if (block.timestamp - _latestPrice.publishTime > _age)
            revert STALE_PRICE();
        return _latestPrice;
    }

    /**
     * @notice Reads the cached price data without a staleness check.
     * @param _latestPrice A storage pointer to the cached Price struct.
     * @param _pythPriceId The expected Pyth price ID for validation.
     * @param _id The provided Pyth price ID to validate.
     * @return The cached `Price` value.
     */
    function getPriceUnsafe(
        PythStructs.Price storage _latestPrice,
        bytes32 _pythPriceId,
        bytes32 _id
    ) internal view returns (PythStructs.Price memory) {
        if (_id != _pythPriceId) revert INVALID_PRICE_ID();
        if (_latestPrice.publishTime == 0) revert NO_DATA();
        return _latestPrice;
    }
}
