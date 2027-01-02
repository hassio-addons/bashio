#!/usr/bin/env bats
# ==============================================================================
# Tests for lib/api.sh (the Supervisor API client).
#
# The network boundary is stubbed by shadowing `curl` with a Bash function, so
# no real HTTP requests are made. The stub emits a canned response body followed
# by an HTTP status code, mimicking the real call that uses
# `curl --write-out '\n%{http_code}'`.
# ==============================================================================

source "${BATS_TEST_DIRNAME}/test_helper.bash"

setup() {
    # Default to the TCP transport regardless of the environment running the
    # tests; the Unix socket cases set this explicitly.
    __BASHIO_SUPERVISOR_SOCKET=''
    MOCK_BODY='{}'
    MOCK_STATUS='200'
    curl() {
        printf '%s\n%s' "${MOCK_BODY}" "${MOCK_STATUS}"
    }
}

@test "api.supervisor returns the filtered data on a successful response" {
    MOCK_BODY='{"result":"ok","data":{"hello":"world"}}'
    MOCK_STATUS='200'
    run bashio::api.supervisor GET /test false '.hello'
    [ "${status}" -eq 0 ]
    [ "${output}" = "world" ]
}

@test "api.supervisor returns the raw body when raw output is requested" {
    MOCK_BODY='just-raw-text'
    MOCK_STATUS='200'
    run bashio::api.supervisor GET /test true
    [ "${status}" -eq 0 ]
    [ "${output}" = "just-raw-text" ]
}

@test "api.supervisor fails on an authentication error (401)" {
    MOCK_BODY='{"result":"error","message":"unauthorized"}'
    MOCK_STATUS='401'
    run bashio::api.supervisor GET /test
    [ "${status}" -ne 0 ]
}

@test "api.supervisor fails on a forbidden error (403)" {
    MOCK_BODY='{"result":"error","message":"forbidden"}'
    MOCK_STATUS='403'
    run bashio::api.supervisor GET /test
    [ "${status}" -ne 0 ]
}

@test "api.supervisor fails on a not-found error (404)" {
    MOCK_BODY='{"result":"error","message":"missing"}'
    MOCK_STATUS='404'
    run bashio::api.supervisor GET /test
    [ "${status}" -ne 0 ]
}

@test "api.supervisor fails on a method-not-allowed error (405)" {
    MOCK_BODY='{"result":"error","message":"nope"}'
    MOCK_STATUS='405'
    run bashio::api.supervisor GET /test
    [ "${status}" -ne 0 ]
}

@test "api.supervisor fails on an unexpected HTTP status with no error result" {
    # A non-200 status whose body does not carry a "result":"error" must still
    # be reported as a failure by the catch-all status check.
    MOCK_BODY='{"result":"ok"}'
    MOCK_STATUS='500'
    run bashio::api.supervisor GET /test
    [ "${status}" -ne 0 ]
}

@test "api.supervisor fails when the request to curl itself fails" {
    curl() { return 1; }
    run bashio::api.supervisor GET /test
    [ "${status}" -ne 0 ]
}

@test "api.supervisor fails when the jq filter is invalid" {
    MOCK_BODY='{"result":"ok","data":{"hello":"world"}}'
    MOCK_STATUS='200'
    run bashio::api.supervisor GET /test false '.['
    [ "${status}" -ne 0 ]
}

@test "api.supervisor fails when the API reports an error result" {
    MOCK_BODY='{"result":"error","message":"boom"}'
    MOCK_STATUS='200'
    run bashio::api.supervisor GET /test
    [ "${status}" -ne 0 ]
}

@test "api.supervisor keeps the auth token out of the curl arguments" {
    __BASHIO_SUPERVISOR_TOKEN="SUPER_SECRET_TOKEN"
    # Record curl's arguments and its stdin (the -H @- header) separately.
    curl() {
        printf '%s' "$*" > "${BATS_TEST_TMPDIR}/argv"
        cat > "${BATS_TEST_TMPDIR}/stdin"
        printf '%s\n%s' '{"result":"ok"}' '200'
    }
    bashio::api.supervisor GET /test true > /dev/null
    # The token must not appear in the process arguments...
    run cat "${BATS_TEST_TMPDIR}/argv"
    [[ "${output}" != *"SUPER_SECRET_TOKEN"* ]]
    # ...but must be supplied via stdin (the -H @- header).
    run cat "${BATS_TEST_TMPDIR}/stdin"
    [[ "${output}" == *"SUPER_SECRET_TOKEN"* ]]
}

@test "api.supervisor keeps the POST body out of the curl arguments" {
    # Record argv, and resolve the --data-binary @file reference to its content.
    curl() {
        printf '%s' "$*" > "${BATS_TEST_TMPDIR}/argv"
        local prev='' arg body=''
        for arg in "$@"; do
            if [[ "${prev}" == "--data-binary" || "${prev}" == "--data" || "${prev}" == "-d" ]]; then
                body="${arg}"
            fi
            prev="${arg}"
        done
        if [[ "${body}" == @* ]]; then
            cat "${body:1}" > "${BATS_TEST_TMPDIR}/body"
        else
            printf '%s' "${body}" > "${BATS_TEST_TMPDIR}/body"
        fi
        cat > /dev/null
        printf '%s\n%s' '{"result":"ok"}' '200'
    }
    bashio::api.supervisor POST /test '{"password":"SUPER_SECRET_BODY"}' > /dev/null
    # The body must not appear in the process arguments...
    run cat "${BATS_TEST_TMPDIR}/argv"
    [[ "${output}" != *"SUPER_SECRET_BODY"* ]]
    # ...but must still be delivered to curl (via the data file).
    run cat "${BATS_TEST_TMPDIR}/body"
    [[ "${output}" == *"SUPER_SECRET_BODY"* ]]
}

@test "api.supervisor fails cleanly when the temp file cannot be created" {
    mktemp() { return 1; }
    msg=''
    bashio::log.error() { msg="$*"; }
    curl_called=0
    curl() {
        curl_called=1
        printf '%s\n%s' '{"result":"ok"}' '200'
    }
    rc=0
    bashio::api.supervisor POST /test '{}' > /dev/null || rc=$?
    # It must report the failure...
    [ "${rc}" -ne 0 ]
    [ -n "${msg}" ]
    # ...without ever reaching the network call.
    [ "${curl_called}" -eq 0 ]
}

@test "api.supervisor cleans up and fails if the body cannot be written" {
    # Point mktemp at a path whose parent directories do not exist (and are not
    # created), so the body write deterministically fails.
    local target="${BATS_TEST_TMPDIR}/missing/subdir/bashio-body"
    mktemp() { printf '%s' "${target}"; }
    msg=''
    bashio::log.error() { msg="$*"; }
    curl_called=0
    curl() {
        curl_called=1
        printf '%s\n%s' '{"result":"ok"}' '200'
    }
    rc=0
    bashio::api.supervisor POST /test '{"password":"x"}' > /dev/null || rc=$?
    # It must report the failure without sending the request...
    [ "${rc}" -ne 0 ]
    [ -n "${msg}" ]
    [ "${curl_called}" -eq 0 ]
    # ...and must not leave the body file behind.
    [ ! -e "${target}" ]
}

@test "api.supervisor GET does not depend on mktemp" {
    # A GET has no secret body, so it must not fail when mktemp is unavailable.
    mktemp() { return 1; }
    MOCK_BODY='{"result":"ok","data":{"hello":"world"}}'
    run bashio::api.supervisor GET /test false '.hello'
    [ "${status}" -eq 0 ]
    [ "${output}" = "world" ]
}

@test "api.supervisor never logs the request body" {
    log_out=''
    bashio::log.debug() { log_out+=" $*"; }
    bashio::log.trace() { log_out+=" $*"; }
    bashio::api.supervisor POST /test '{"password":"SECRET_IN_BODY"}' > /dev/null
    [[ "${log_out}" != *"SECRET_IN_BODY"* ]]
}

@test "api.supervisor identifies bashio by User-Agent without X-Hass-Source" {
    # Bats sources the library inside a function, so its `declare`d globals do
    # not survive into the test; set it as bashio.sh does by default.
    __BASHIO_HASS_SOURCE=''
    curl() {
        printf '%s\n' "$@" > "${BATS_TEST_TMPDIR}/argv"
        printf '%s\n%s' '{"result":"ok"}' '200'
    }
    bashio::api.supervisor GET /test true > /dev/null
    run cat "${BATS_TEST_TMPDIR}/argv"
    [[ "${output}" == *$'\n--user-agent\nbashio/'"${__BASHIO_VERSION}"$'\n'* ]]
    [[ "${output}" != *"X-Hass-Source"* ]]
}

@test "api.supervisor sends X-Hass-Source when an app sets one" {
    __BASHIO_HASS_SOURCE="my-app"
    curl() {
        printf '%s\n' "$@" > "${BATS_TEST_TMPDIR}/argv"
        printf '%s\n%s' '{"result":"ok"}' '200'
    }
    bashio::api.supervisor GET /test true > /dev/null
    run cat "${BATS_TEST_TMPDIR}/argv"
    [[ "${output}" == *$'\n-H\nX-Hass-Source: my-app\n'* ]]
    [[ "${output}" == *$'\n--user-agent\nbashio/'"${__BASHIO_VERSION}"$'\n'* ]]
}

@test "bashio reads X-Hass-Source from the environment but never overrides the User-Agent" {
    # shellcheck disable=SC2016 # expanded by the inner shell, not this one
    run env BASHIO_HASS_SOURCE=my-app BASHIO_USER_AGENT=my-app/1.0 \
        bash -c 'source "$1/lib/bashio.sh"; printf "%s|%s" "${__BASHIO_USER_AGENT}" "${__BASHIO_HASS_SOURCE}"' \
        _ "${BASHIO_TEST_ROOT}"
    [ "${status}" -eq 0 ]
    [ "${output}" = "bashio/${__BASHIO_VERSION}|my-app" ]
}

@test "bashio leaves X-Hass-Source unset by default" {
    # shellcheck disable=SC2016 # expanded by the inner shell, not this one
    run env -u BASHIO_HASS_SOURCE \
        bash -c 'source "$1/lib/bashio.sh"; printf "%s" "${__BASHIO_HASS_SOURCE}"' \
        _ "${BASHIO_TEST_ROOT}"
    [ "${status}" -eq 0 ]
    [ "${output}" = "" ]
}

@test "api.supervisor uses TCP with the token header when no socket is set" {
    __BASHIO_SUPERVISOR_API="http://supervisor"
    __BASHIO_SUPERVISOR_TOKEN="SUPER_SECRET_TOKEN"
    curl() {
        printf '%s\n' "$@" > "${BATS_TEST_TMPDIR}/argv"
        cat > "${BATS_TEST_TMPDIR}/stdin"
        printf '%s\n%s' '{"result":"ok","data":{"hello":"world"}}' '200'
    }
    run bashio::api.supervisor GET /test false '.hello'
    [ "${status}" -eq 0 ]
    [ "${output}" = "world" ]
    run cat "${BATS_TEST_TMPDIR}/argv"
    [[ "${output}" != *"--unix-socket"* ]]
    [[ "${output}" == *$'\n-H\n@-\n'* ]]
    [[ "${output}" == *$'\nhttp://supervisor/test'* ]]
    run cat "${BATS_TEST_TMPDIR}/stdin"
    [ "${output}" = "Authorization: Bearer SUPER_SECRET_TOKEN" ]
}

@test "api.supervisor uses the Unix socket without a token when a socket is set" {
    __BASHIO_SUPERVISOR_SOCKET="/run/supervisor/api/supervisor.sock"
    __BASHIO_SUPERVISOR_API="http://supervisor"
    __BASHIO_SUPERVISOR_TOKEN="SUPER_SECRET_TOKEN"
    curl() {
        printf '%s\n' "$@" > "${BATS_TEST_TMPDIR}/argv"
        cat > "${BATS_TEST_TMPDIR}/stdin"
        printf '%s\n%s' '{"result":"ok","data":{"hello":"world"}}' '200'
    }
    run bashio::api.supervisor GET /test false '.hello'
    [ "${status}" -eq 0 ]
    [ "${output}" = "world" ]
    run cat "${BATS_TEST_TMPDIR}/argv"
    [[ "${output}" == *$'\n--unix-socket\n/run/supervisor/api/supervisor.sock\n'* ]]
    [[ "${output}" == *$'\nhttp://localhost/test'* ]]
    [[ "${output}" != *"http://supervisor"* ]]
    [[ "${output}" != *"@-"* ]]
    # The token is neither passed as an argument nor fed to curl's stdin.
    [[ "${output}" != *"SUPER_SECRET_TOKEN"* ]]
    run cat "${BATS_TEST_TMPDIR}/stdin"
    [[ "${output}" != *"SUPER_SECRET_TOKEN"* ]]
    [[ "${output}" != *"Authorization"* ]]
}

@test "api.supervisor works over the Unix socket when no token is issued" {
    # An app that declares the supervisor socket gets no SUPERVISOR_TOKEN.
    __BASHIO_SUPERVISOR_SOCKET="/run/supervisor/api/supervisor.sock"
    __BASHIO_SUPERVISOR_TOKEN=''
    MOCK_BODY='{"result":"ok","data":{"hello":"world"}}'
    run bashio::api.supervisor GET /test false '.hello'
    [ "${status}" -eq 0 ]
    [ "${output}" = "world" ]
}

@test "api.supervisor sends the POST body over the Unix socket" {
    __BASHIO_SUPERVISOR_SOCKET="/run/supervisor/api/supervisor.sock"
    curl() {
        printf '%s\n' "$@" > "${BATS_TEST_TMPDIR}/argv"
        local prev='' arg
        for arg in "$@"; do
            if [[ "${prev}" == "--data-binary" && "${arg}" == @* ]]; then
                cat "${arg:1}" > "${BATS_TEST_TMPDIR}/body"
            fi
            prev="${arg}"
        done
        printf '%s\n%s' '{"result":"ok"}' '200'
    }
    run bashio::api.supervisor POST /test '{"password":"SUPER_SECRET_BODY"}'
    [ "${status}" -eq 0 ]
    run cat "${BATS_TEST_TMPDIR}/argv"
    [[ "${output}" == *$'\n--unix-socket\n/run/supervisor/api/supervisor.sock\n'* ]]
    [[ "${output}" == *$'\n--request\nPOST\n'* ]]
    [[ "${output}" != *"SUPER_SECRET_BODY"* ]]
    run cat "${BATS_TEST_TMPDIR}/body"
    [ "${output}" = '{"password":"SUPER_SECRET_BODY"}' ]
}

@test "bashio reads the Supervisor socket from SUPERVISOR_SOCKET" {
    # shellcheck disable=SC2016 # expanded by the inner shell, not this one
    run env SUPERVISOR_SOCKET=/run/supervisor/api/supervisor.sock \
        bash -c 'source "$1/lib/bashio.sh"; printf "%s" "${__BASHIO_SUPERVISOR_SOCKET}"' \
        _ "${BASHIO_TEST_ROOT}"
    [ "${status}" -eq 0 ]
    [ "${output}" = "/run/supervisor/api/supervisor.sock" ]
}

@test "bashio leaves the Supervisor socket empty when SUPERVISOR_SOCKET is unset" {
    # shellcheck disable=SC2016 # expanded by the inner shell, not this one
    run env -u SUPERVISOR_SOCKET \
        bash -c 'source "$1/lib/bashio.sh"; printf "%s" "${__BASHIO_SUPERVISOR_SOCKET}"' \
        _ "${BASHIO_TEST_ROOT}"
    [ "${status}" -eq 0 ]
    [ "${output}" = "" ]
}
