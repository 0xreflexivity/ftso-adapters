// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {FtsoV2Interface} from "@flarenetwork/flare-periphery-contracts/songbird/FtsoV2Interface.sol";
import {ContractRegistry} from "@flarenetwork/flare-periphery-contracts/songbird/ContractRegistry.sol";

/**
 * @title FtsoChainlinkAdapterLibrary
 * @author Flare Networks
 * @notice A stateless library containing the logic to adapt FTSO prices to the Chainlink format.
 * @dev All state is managed by the contract that uses this library.
 */
library FtsoChainlinkAdapterLibrary {
    // This struct defines the shape of the cached data that the consuming contract MUST store.
    struct Round {
        int256 answer;
        uint256 startedAt;
        uint256 updatedAt;
        uint80 answeredInRound;
        uint80 roundId;
    }

    /**
     * @notice Emitted when a price is refreshed from FTSO and cached.
     * @param feedId The FTSO feed identifier.
     * @param scaledAnswer The latest scaled answer in Chainlink decimals.
     * @param ftsoTimestamp The FTSO timestamp used for the round.
     * @param ftsoDecimals The number of decimals reported by FTSO.
     * @param roundId The synthesized round ID derived from timestamp.
     */
    event Refreshed(
        bytes21 indexed feedId,
        int256 scaledAnswer,
        uint64 indexed ftsoTimestamp,
        uint8 ftsoDecimals,
        uint80 indexed roundId
    );

    // Custom errors for gas savings and clarity
    error FTSO_NO_DATA();
    error NO_DATA();
    error STALE();

    /**
     * @notice Fetches a price from the FTSO and updates the provided storage variable.
     * @param _latestState A storage pointer to the Round struct in the calling contract.
     * @param _ftsoFeedId The FTSO feed ID to query.
     * @param _chainlinkDecimals The target number of decimals for the Chainlink format.
     */
    function refresh(
        Round storage _latestState,
        bytes21 _ftsoFeedId,
        uint8 _chainlinkDecimals
    ) internal {
        FtsoV2Interface ftsoV2 = ContractRegistry.getFtsoV2();
        (uint256 rawValue, int8 ftsoDecimals, uint64 ts) = ftsoV2.getFeedById(
            _ftsoFeedId
        );
        if (ts == 0) revert FTSO_NO_DATA();

        int256 scaled = _scaleValue(
            int256(rawValue),
            ftsoDecimals,
            int8(_chainlinkDecimals)
        );
        uint80 rid = uint80(ts);

        // Directly modify the state of the calling contract
        _latestState.answer = scaled;
        _latestState.startedAt = ts;
        _latestState.updatedAt = ts;
        _latestState.answeredInRound = rid;
        _latestState.roundId = rid;

        emit Refreshed(_ftsoFeedId, scaled, ts, uint8(ftsoDecimals), rid);
    }

    /**
     * @notice Reads and validates the cached price data from the provided storage variable.
     * @param _latestState A storage pointer to the cached Round struct.
     * @param _maxAgeSeconds Maximum allowed age (in seconds) since update. Use 0 to skip age check.
     * @return roundId The latest round ID.
     * @return answer The latest scaled answer.
     * @return startedAt Timestamp when the round started.
     * @return updatedAt Timestamp when the round was last updated.
     * @return answeredInRound The round ID in which the answer was computed.
     */
    function latestRoundData(
        Round storage _latestState,
        uint256 _maxAgeSeconds
    ) internal view returns (uint80, int256, uint256, uint256, uint80) {
        if (_latestState.updatedAt == 0) revert NO_DATA();
        if (_maxAgeSeconds > 0) {
            if (block.timestamp - _latestState.updatedAt > _maxAgeSeconds)
                revert STALE();
        }
        return (
            _latestState.roundId,
            _latestState.answer,
            _latestState.startedAt,
            _latestState.updatedAt,
            _latestState.answeredInRound
        );
    }

    /**
     * @notice Scales a value between different decimals.
     * @dev Scales a value from one set of decimals to another.
     * @param value The value to scale.
     * @param fromDecimals The current number of decimals of `value`.
     * @param toDecimals The target number of decimals.
     * @return The scaled value as int256.
     */
    function _scaleValue(
        int256 value,
        int8 fromDecimals,
        int8 toDecimals
    ) private pure returns (int256) {
        if (fromDecimals == toDecimals) return value;
        if (fromDecimals < toDecimals) {
            return
                value * int256(10 ** uint256(uint8(toDecimals - fromDecimals)));
        } else {
            return
                value / int256(10 ** uint256(uint8(fromDecimals - toDecimals)));
        }
    }
}
