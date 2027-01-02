#!/usr/bin/env bats
# ==============================================================================
# Tests for lib/hardware.sh.
#
# The Supervisor API boundary is stubbed via a `bashio::api.supervisor` bash
# function so no real HTTP requests are made. The cache is isolated to a
# per-test temporary directory.
# ==============================================================================

source "${BATS_TEST_DIRNAME}/test_helper.bash"

# ---------------------------------------------------------------------------
# Canned JSON response used by most tests
# ---------------------------------------------------------------------------
HARDWARE_JSON='{
  "serial": ["/dev/ttyUSB0", "/dev/ttyUSB1"],
  "input": ["keyboard0", "mouse0"],
  "disk": ["/dev/sda", "/dev/sdb"],
  "gpio": ["gpiochip0"],
  "usb": ["0403:6001"]
}'

setup() {
    __BASHIO_CACHE_DIR="${BATS_TEST_TMPDIR}/cache"
}

# ---------------------------------------------------------------------------
# bashio::hardware - base fetcher
# ---------------------------------------------------------------------------

@test "hardware calls GET /hardware/info" {
    local args_file="${BATS_TEST_TMPDIR}/api_args"
    bashio::api.supervisor() {
        printf '%s' "$*" > "${args_file}"
        printf '%s' "${HARDWARE_JSON}"
    }
    run bashio::hardware
    [ "${status}" -eq 0 ]
    [ "${output}" = "${HARDWARE_JSON}" ]
    [ "$(cat "${args_file}")" = "GET /hardware/info false" ]
}

@test "hardware applies an optional jq filter" {
    bashio::api.supervisor() { printf '%s' "${HARDWARE_JSON}"; }
    run bashio::hardware 'test.filter.disk0' '.disk[0]'
    [ "${status}" -eq 0 ]
    [ "${output}" = "/dev/sda" ]
}

@test "hardware returns cached data on a second call without hitting the API" {
    local call_file="${BATS_TEST_TMPDIR}/calls"
    printf '0' > "${call_file}"
    bashio::api.supervisor() {
        local count
        count="$(cat "${call_file}")"
        printf '%d' "$((count + 1))" > "${call_file}"
        printf '%s' "${HARDWARE_JSON}"
    }
    bashio::hardware > /dev/null
    bashio::hardware > /dev/null
    [ "$(cat "${call_file}")" -eq 1 ]
}

@test "hardware propagates an API failure" {
    bashio::api.supervisor() { return 1; }
    rc=0
    bashio::hardware || rc=$?
    [ "${rc}" -ne 0 ]
}

@test "hardware propagates a jq filter failure" {
    bashio::api.supervisor() { printf '%s' "${HARDWARE_JSON}"; }
    rc=0
    bashio::hardware 'test.bad.filter' 'INVALID_FILTER_!!!' || rc=$?
    [ "${rc}" -ne 0 ]
}

# ---------------------------------------------------------------------------
# bashio::hardware.audio
# ---------------------------------------------------------------------------

AUDIO_JSON='{"audio":{"input":{"a":"Mic"},"output":{"b":"Speaker"}}}'

@test "hardware.audio calls GET /hardware/audio" {
    local args_file="${BATS_TEST_TMPDIR}/api_args"
    bashio::api.supervisor() {
        printf '%s' "$*" > "${args_file}"
        printf '%s' "${AUDIO_JSON}"
    }
    run bashio::hardware.audio
    [ "${status}" -eq 0 ]
    [ "${output}" = "${AUDIO_JSON}" ]
    [ "$(cat "${args_file}")" = "GET /hardware/audio false" ]
}

@test "hardware.audio applies an optional jq filter" {
    bashio::api.supervisor() { printf '%s' "${AUDIO_JSON}"; }
    run bashio::hardware.audio 'test.audio.input' '.audio.input.a'
    [ "${status}" -eq 0 ]
    [ "${output}" = "Mic" ]
}

@test "hardware.audio returns cached data on a second call without hitting the API" {
    local call_file="${BATS_TEST_TMPDIR}/calls"
    printf '0' > "${call_file}"
    bashio::api.supervisor() {
        local count
        local next_count
        count=$(cat "${call_file}")
        next_count=$((count + 1))
        printf '%d' "${next_count}" > "${call_file}"
        printf '%s' "${AUDIO_JSON}"
    }
    bashio::hardware.audio > /dev/null
    bashio::hardware.audio > /dev/null
    [ "$(cat "${call_file}")" -eq 1 ]
}

@test "hardware.audio propagates an API failure" {
    bashio::api.supervisor() { return 1; }
    rc=0
    bashio::hardware.audio || rc=$?
    [ "${rc}" -ne 0 ]
}

@test "hardware.audio propagates a jq filter failure" {
    bashio::api.supervisor() { printf '%s' "${AUDIO_JSON}"; }
    rc=0
    bashio::hardware.audio 'test.bad.filter' 'INVALID_FILTER_!!!' || rc=$?
    [ "${rc}" -ne 0 ]
}

@test "hardware.audio with the base key and a filter does not corrupt the base blob" {
    bashio::api.supervisor() { printf '%s' "${AUDIO_JSON}"; }
    run bashio::hardware.audio 'hardware.audio' '.audio.input.a'
    [ "${status}" -eq 0 ]
    [ "${output}" = "Mic" ]
    run bashio::cache.get 'hardware.audio'
    [ "${status}" -eq 0 ]
    [ "$(printf '%s' "${output}" | jq -r '.audio.input.a')" = "Mic" ]
}

# ---------------------------------------------------------------------------
# bashio::hardware.serial
# ---------------------------------------------------------------------------

@test "hardware.serial returns each serial device on its own line" {
    bashio::api.supervisor() { printf '%s' "${HARDWARE_JSON}"; }
    run bashio::hardware.serial
    [ "${status}" -eq 0 ]
    [ "${#lines[@]}" -eq 2 ]
    [ "${lines[0]}" = "/dev/ttyUSB0" ]
    [ "${lines[1]}" = "/dev/ttyUSB1" ]
}

@test "hardware.serial propagates an API failure" {
    bashio::api.supervisor() { return 1; }
    rc=0
    bashio::hardware.serial || rc=$?
    [ "${rc}" -ne 0 ]
}

@test "hardware.serial returns empty output when the list is empty" {
    bashio::api.supervisor() { printf '%s' '{"serial":[],"input":[],"disk":[],"gpio":[],"usb":[]}'; }
    run bashio::hardware.serial
    # bashio::jq runs jq without -e, so iterating an empty array exits 0 with
    # no output.
    [ "${status}" -eq 0 ]
    [ "${output}" = "" ]
}

# ---------------------------------------------------------------------------
# bashio::hardware.input
# ---------------------------------------------------------------------------

@test "hardware.input returns each input device on its own line" {
    bashio::api.supervisor() { printf '%s' "${HARDWARE_JSON}"; }
    run bashio::hardware.input
    [ "${status}" -eq 0 ]
    [ "${#lines[@]}" -eq 2 ]
    [ "${lines[0]}" = "keyboard0" ]
    [ "${lines[1]}" = "mouse0" ]
}

@test "hardware.input propagates an API failure" {
    bashio::api.supervisor() { return 1; }
    rc=0
    bashio::hardware.input || rc=$?
    [ "${rc}" -ne 0 ]
}

# ---------------------------------------------------------------------------
# bashio::hardware.disk
# ---------------------------------------------------------------------------

@test "hardware.disk returns each disk device on its own line" {
    bashio::api.supervisor() { printf '%s' "${HARDWARE_JSON}"; }
    run bashio::hardware.disk
    [ "${status}" -eq 0 ]
    [ "${#lines[@]}" -eq 2 ]
    [ "${lines[0]}" = "/dev/sda" ]
    [ "${lines[1]}" = "/dev/sdb" ]
}

@test "hardware.disk propagates an API failure" {
    bashio::api.supervisor() { return 1; }
    rc=0
    bashio::hardware.disk || rc=$?
    [ "${rc}" -ne 0 ]
}

# ---------------------------------------------------------------------------
# bashio::hardware.gpio
# ---------------------------------------------------------------------------

@test "hardware.gpio returns each GPIO chip on its own line" {
    bashio::api.supervisor() { printf '%s' "${HARDWARE_JSON}"; }
    run bashio::hardware.gpio
    [ "${status}" -eq 0 ]
    [ "${#lines[@]}" -eq 1 ]
    [ "${lines[0]}" = "gpiochip0" ]
}

@test "hardware.gpio propagates an API failure" {
    bashio::api.supervisor() { return 1; }
    rc=0
    bashio::hardware.gpio || rc=$?
    [ "${rc}" -ne 0 ]
}

# ---------------------------------------------------------------------------
# bashio::hardware.usb
# ---------------------------------------------------------------------------

@test "hardware.usb returns each USB device on its own line" {
    bashio::api.supervisor() { printf '%s' "${HARDWARE_JSON}"; }
    run bashio::hardware.usb
    [ "${status}" -eq 0 ]
    [ "${#lines[@]}" -eq 1 ]
    [ "${lines[0]}" = "0403:6001" ]
}

@test "hardware.usb propagates an API failure" {
    bashio::api.supervisor() { return 1; }
    rc=0
    bashio::hardware.usb || rc=$?
    [ "${rc}" -ne 0 ]
}

# ---------------------------------------------------------------------------
# Caching isolation: each filtered key gets its own cache slot
# ---------------------------------------------------------------------------

@test "hardware getters cache each field independently" {
    local call_file="${BATS_TEST_TMPDIR}/calls2"
    printf '0' > "${call_file}"
    bashio::api.supervisor() {
        local count next
        count=$(cat "${call_file}")
        next=$((count + 1))
        printf '%d' "${next}" > "${call_file}"
        printf '%s' "${HARDWARE_JSON}"
    }
    # Call both getters without `run` so the cache state is shared.
    bashio::hardware.disk > /dev/null
    bashio::hardware.usb > /dev/null
    # The raw blob is fetched only once; both getters share the same base cache.
    [ "$(cat "${call_file}")" -eq 1 ]
}
