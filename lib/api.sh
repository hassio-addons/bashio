#!/usr/bin/env bash
# ==============================================================================
# Home Assistant Community Apps: Bashio
# Bashio is a bash function library for use with Home Assistant apps.
#
# It contains a set of commonly used operations and can be used
# to be included in app scripts to reduce code duplication across apps.
# ==============================================================================

# ------------------------------------------------------------------------------
# Makes a call to the Supervisor API.
#
# Arguments:
#   $1 HTTP Method (GET/POST)
#   $2 API Resource requested
#   $3 For GET: whether this resource returns raw data instead of JSON (optional)
#      For POST: the JSON document to send as the request body (optional)
#   $4 jq filter command (optional)
# ------------------------------------------------------------------------------
function bashio::api.supervisor() {
    local method=${1}
    local resource=${2}
    local raw=${3:-}
    local filter=${4:-}
    local auth_header='Authorization: Bearer'
    local -a transport_args
    local url
    local response
    local status
    local data='{}'
    local data_file=''
    local result

    # The request body can carry secrets (for example app options), so it is
    # deliberately kept out of the trace log.
    bashio::log.trace "${FUNCNAME[0]}" "${method}" "${resource}"

    if [[ -n "${__BASHIO_SUPERVISOR_SOCKET:-}" ]]; then
        # The Supervisor gives every app its own Unix socket and identifies the
        # app by it, so no token is sent. An app that sets
        # `supervisor_api_tcp: false` gets no token at all.
        auth_header=''
        transport_args=(--unix-socket "${__BASHIO_SUPERVISOR_SOCKET}")
        url="http://localhost${resource}"
    else
        # Pass the authorization header via stdin (curl -H @-) instead of a
        # command-line argument, so the Supervisor token is not exposed in the
        # process list (/proc/<pid>/cmdline). Reading the header from stdin
        # keeps the value literal, so tokens with special characters are
        # handled safely.
        if [[ -n "${__BASHIO_SUPERVISOR_TOKEN:-}" ]]; then
            auth_header="Authorization: Bearer ${__BASHIO_SUPERVISOR_TOKEN}"
        fi
        transport_args=(-H @-)
        url="${__BASHIO_SUPERVISOR_API}${resource}"
    fi

    # Use a plain emptiness test (not bashio::var.has_value) so the request
    # body, which can carry secrets, is never passed to a helper that traces
    # its arguments.
    if [[ "${method}" = "POST" ]] && [[ -n "${raw}" ]]; then
        data="${raw}"
        raw=
    fi

    # Only a POST body can carry secrets, so just that case is routed through a
    # temporary file (curl --data-binary @file) instead of a command-line
    # argument, keeping it out of the process list (/proc/<pid>/cmdline). The
    # file is created with restrictive permissions by mktemp and removed right
    # after the call. Other methods send their constant, non-sensitive body
    # inline and therefore do not depend on mktemp.
    local data_args
    if [[ "${method}" = "POST" ]]; then
        if ! data_file=$(mktemp); then
            bashio::log.error "Could not create a temporary file for the API request"
            return "${__BASHIO_EXIT_NOK}"
        fi
        # Remove the file (which may hold a secret) if the body cannot be
        # written, rather than sending a partial body or leaking it on disk.
        if ! printf '%s' "${data}" > "${data_file}"; then
            rm -f "${data_file}"
            bashio::log.error "Could not write the API request body to disk"
            return "${__BASHIO_EXIT_NOK}"
        fi
        data_args=(--data-binary @"${data_file}")
    else
        data_args=(--data-binary "${data}")
    fi

    # Identify the caller to the Supervisor. X-Hass-Source is only sent when an
    # app sets one: the User-Agent already identifies bashio.
    local -a identity_args=(--user-agent "${__BASHIO_USER_AGENT}")
    if [[ -n "${__BASHIO_HASS_SOURCE:-}" ]]; then
        identity_args+=(-H "X-Hass-Source: ${__BASHIO_HASS_SOURCE}")
    fi

    if ! response=$(
        # stdin carries the authorization header for the TCP transport only
        # (see above); over the Unix socket curl does not read it.
        curl --silent --show-error \
            --write-out '\n%{http_code}' --request "${method}" \
            "${transport_args[@]}" \
            -H "Content-Type: application/json" \
            "${identity_args[@]}" \
            "${data_args[@]}" \
            "${url}" <<< "${auth_header}"
    ); then
        [[ -n "${data_file}" ]] && rm -f "${data_file}"
        bashio::log.debug "${response}"
        bashio::log.error "Something went wrong contacting the API"
        return "${__BASHIO_EXIT_NOK}"
    fi
    [[ -n "${data_file}" ]] && rm -f "${data_file}"

    status=${response##*$'\n'}
    response=${response%"$status"}

    bashio::log.debug "Requested API resource: ${url}"
    if [[ -n "${__BASHIO_SUPERVISOR_SOCKET:-}" ]]; then
        bashio::log.debug "Requested via Unix socket: ${__BASHIO_SUPERVISOR_SOCKET}"
    fi
    bashio::log.debug "Request method: ${method}"
    bashio::log.debug "API HTTP Response code: ${status}"
    bashio::log.debug "API Response: ${response}"

    if [[ "${status}" -eq 401 ]]; then
        bashio::log.error "Unable to authenticate with the API, permission denied"
        return "${__BASHIO_EXIT_NOK}"
    fi

    if [[ "${status}" -eq 403 ]]; then
        bashio::log.error "Unable to access the API, forbidden"
        return "${__BASHIO_EXIT_NOK}"
    fi

    if [[ "${status}" -eq 404 ]]; then
        bashio::log.error "Requested resource ${resource} was not found"
        return "${__BASHIO_EXIT_NOK}"
    fi

    if [[ "${status}" -eq 405 ]]; then
        bashio::log.error "Requested resource ${resource} was called using an" \
            "unallowed method."
        return "${__BASHIO_EXIT_NOK}"
    fi

    if ! bashio::var.true "${raw}"; then
        result=$(bashio::jq "${response}" ".result")
        if bashio::var.equals "${result}" "error"; then
            bashio::log.error "Got unexpected response from the API:" \
                "$(bashio::jq "${response}" '.message // empty')"
            return "${__BASHIO_EXIT_NOK}"
        fi
    fi

    if [[ "${status}" -ne 200 ]]; then
        bashio::log.error "Unknown HTTP error occurred"
        return "${__BASHIO_EXIT_NOK}"
    fi

    if bashio::var.true "${raw}"; then
        echo "${response}"
        return "${__BASHIO_EXIT_OK}"
    fi

    result=$(bashio::jq "${response}" 'if .data == {} then empty else .data end')

    if bashio::var.has_value "${filter}"; then
        bashio::log.debug "Filtering response using: ${filter}"
        result=$(bashio::jq "${result}" "${filter}")
        if [ "$?" -ne "${__BASHIO_EXIT_OK}" ]; then
            bashio::log.error "Failed to execute the jq filter"
            return "${__BASHIO_EXIT_NOK}"
        fi
    fi

    echo "${result}"
    return "${__BASHIO_EXIT_OK}"
}
