#!/usr/bin/env bash
# ==============================================================================
# Home Assistant Community Apps: Bashio
# Bashio is a bash function library for use with Home Assistant apps.
#
# It contains a set of commonly used operations and can be used
# to be included in app scripts to reduce code duplication across apps.
# ==============================================================================

# ------------------------------------------------------------------------------
# Reloads the apps.
# ------------------------------------------------------------------------------
function bashio::apps.reload() {
    bashio::log.trace "${FUNCNAME[0]}"
    bashio::api.supervisor POST /addons/reload || return "${__BASHIO_EXIT_NOK}"
    bashio::cache.flush_all
}

# ------------------------------------------------------------------------------
# Start the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.start() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}"
    bashio::api.supervisor POST "/addons/${slug}/start"
}

# ------------------------------------------------------------------------------
# Restart the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.restart() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}"
    bashio::api.supervisor POST "/addons/${slug}/restart"
}

# ------------------------------------------------------------------------------
# Stop the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.stop() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}"
    bashio::api.supervisor POST "/addons/${slug}/stop"
}

# ------------------------------------------------------------------------------
# Install the specified app.
#
# Arguments:
#   $1 App slug
# ------------------------------------------------------------------------------
function bashio::app.install() {
    local slug=${1}
    bashio::log.trace "${FUNCNAME[0]}"
    bashio::api.supervisor POST "/store/addons/${slug}/install" || return "${__BASHIO_EXIT_NOK}"
    bashio::cache.flush_all
}

# ------------------------------------------------------------------------------
# Rebuild the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.rebuild() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}"
    bashio::api.supervisor POST "/addons/${slug}/rebuild"
}

# ------------------------------------------------------------------------------
# Uninstall the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.uninstall() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}"
    bashio::api.supervisor POST "/addons/${slug}/uninstall" || return "${__BASHIO_EXIT_NOK}"
    bashio::cache.flush_all
}

# ------------------------------------------------------------------------------
# Update the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.update() {
    local slug=${1:-'self'}
    # This call is redirected to the store, and store doesn't support 'self'
    if bashio::var.equals "${slug}" 'self'; then
        slug=$(bashio::app.slug)
    fi
    bashio::log.trace "${FUNCNAME[0]}"
    bashio::api.supervisor POST "/store/addons/${slug}/update" || return "${__BASHIO_EXIT_NOK}"
    bashio::cache.flush_all
}

# ------------------------------------------------------------------------------
# RAW Docker logs of the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.logs() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}"
    bashio::api.supervisor GET "/addons/${slug}/logs" true
}

# ------------------------------------------------------------------------------
# Returns the documentation of the app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.documentation() {
    local slug=${1:-'self'}
    # This call is redirected to the store, and store doesn't support 'self'
    if bashio::var.equals "${slug}" 'self'; then
        slug=$(bashio::app.slug)
    fi
    bashio::log.trace "${FUNCNAME[0]}"
    bashio::api.supervisor GET "/addons/${slug}/documentation" true
}

# ------------------------------------------------------------------------------
# Returns the changelog of the app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.changelog() {
    local slug=${1:-'self'}
    # This call is redirected to the store, and store doesn't support 'self'
    if bashio::var.equals "${slug}" 'self'; then
        slug=$(bashio::app.slug)
    fi
    bashio::log.trace "${FUNCNAME[0]}"
    bashio::api.supervisor GET "/addons/${slug}/changelog" true
}

# ------------------------------------------------------------------------------
# Returns a JSON object with information about apps.
#
# Arguments:
#   $1 App slug (optional)
#     (default/empty/'false' for all apps)
#   $2 Cache key to store filtered results in (optional)
#     (default/empty/'false' to cache only unfiltered results)
#   $3 jq filter to apply on the result (optional)
#     (default/empty is '.addons[].slug' with no slug or '.slug' with slug)
#     ('false' for no filtering)
# ------------------------------------------------------------------------------
function bashio::apps() {
    local slug=${1:-false}
    local cache_key=${2:-false}
    local filter=${3:-}
    if bashio::var.is_empty "${filter}"; then
        if bashio::var.false "${slug}"; then
            filter='.addons[].slug'
            if bashio::var.false "${cache_key}"; then
                cache_key="addons.list"
            fi
        else
            filter='.slug'
        fi
    fi
    local info
    local response
    local installed
    local info_source

    bashio::log.trace "${FUNCNAME[0]}" "$@"

    if ! bashio::var.false "${cache_key}" \
        && bashio::cache.exists "${cache_key}"; then
        bashio::cache.get "${cache_key}"
        return "${__BASHIO_EXIT_OK}"
    fi

    if bashio::var.false "${slug}" \
        || (! bashio::var.equals "${slug}" "self" \
            && ! bashio::cache.exists "addons.${slug}.info"); then
        if bashio::cache.exists "store.addons.info"; then
            info=$(bashio::cache.get "store.addons.info")
        else
            info=$(bashio::api.supervisor GET "/store/addons" false)
            if [ "$?" -ne "${__BASHIO_EXIT_OK}" ]; then
                bashio::log.error "Failed to get apps info from Supervisor API"
                return "${__BASHIO_EXIT_NOK}"
            fi
            bashio::cache.set "store.addons.info" "${info}"
        fi
    fi

    if ! bashio::var.false "${slug}"; then
        if bashio::cache.exists "addons.${slug}.info"; then
            info=$(bashio::cache.get "addons.${slug}.info")
        else
            if bashio::var.equals "${slug}" "self"; then
                installed=true
            else
                installed=$(bashio::jq "${info}" ".addons[] | select(.slug == \"${slug}\") | .installed")
            fi
            if bashio::var.true "${installed}"; then
                info_source="/addons/${slug}/info"
            else
                # in case of unknown slug we will intentionally fail on store API access
                info_source="/store/addons/${slug}"
            fi

            info=$(bashio::api.supervisor GET "${info_source}" false)
            if [ "$?" -ne "${__BASHIO_EXIT_OK}" ]; then
                bashio::log.error "Failed to get app info from Supervisor API"
                return "${__BASHIO_EXIT_NOK}"
            fi
            bashio::cache.set "addons.${slug}.info" "${info}"
        fi
    fi

    response="${info}"
    if ! bashio::var.false "${filter}"; then
        response=$(bashio::jq "${info}" "${filter}")
        if [ "$?" -ne "${__BASHIO_EXIT_OK}" ]; then
            bashio::log.error "Failed to execute the jq filter"
            return "${__BASHIO_EXIT_NOK}"
        fi
        if ! bashio::var.false "${cache_key}"; then
            bashio::cache.set "${cache_key}" "${response}"
        fi
    fi

    printf '%s' "${response}"

    return "${__BASHIO_EXIT_OK}"
}

# ------------------------------------------------------------------------------
# Returns a list of installed apps or for a specific apps.
#
# Arguments:
#   $1 App slug (optional)
# ------------------------------------------------------------------------------
function bashio::apps.installed() {
    local slug=${1:-false}

    bashio::log.trace "${FUNCNAME[0]}" "$@"

    if bashio::var.false "${slug}"; then
        bashio::apps \
            false \
            'addons.info.installed' \
            '.addons[] | select(.installed) | .slug'
    else
        # this is for backward compatibility
        bashio::app.installed "${slug}"
    fi
}

# ------------------------------------------------------------------------------
# Returns whether or not this app is installed.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.installed() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    # when info is coming from store API, .installed is always false, when data is coming from addons API, .installed is null
    bashio::apps "${slug}" "addons.${slug}.installed" "if (.installed != null) then .installed else true end"
}

# ------------------------------------------------------------------------------
# Returns the slug of the current (self) app.
# ------------------------------------------------------------------------------
function bashio::app.slug() {
    bashio::log.trace "${FUNCNAME[0]}"
    bashio::apps 'self' 'addons.self.slug' '.slug'
}

# ------------------------------------------------------------------------------
# Returns the name of an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.name() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.name" '.name'
}

# ------------------------------------------------------------------------------
# Returns the hostname of an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.hostname() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.hostname" '.hostname'
}

# ------------------------------------------------------------------------------
# Returns a list of DNS names for the app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.dns() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.dns" '.dns // empty | .[]'
}

# ------------------------------------------------------------------------------
# Returns the description of an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.description() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.description" '.description'
}

# ------------------------------------------------------------------------------
# Returns the long description of an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.long_description() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps \
        "${slug}" \
        "addons.${slug}.long_description" \
        '.long_description'
}

# ------------------------------------------------------------------------------
# Returns or sets whether or not auto update is enabled for this app.
#
# Arguments:
#   $1 App slug (optional, default: self)
#   $2 Set current auto update state (optional)
# ------------------------------------------------------------------------------
function bashio::app.auto_update() {
    local slug=${1:-'self'}
    local auto_update=${2:-}

    bashio::log.trace "${FUNCNAME[0]}" "$@"

    if bashio::var.has_value "${auto_update}"; then
        if bashio::var.true "${auto_update}"; then
            auto_update=$(bashio::var.json auto_update "^true")
        else
            auto_update=$(bashio::var.json auto_update "^false")
        fi
        bashio::api.supervisor POST "/addons/${slug}/options" "${auto_update}" || return "${__BASHIO_EXIT_NOK}"
        bashio::cache.flush_all
    else
        bashio::apps \
            "${slug}" \
            "addons.${slug}.auto_update" \
            '.auto_update // false'
    fi
}

# ------------------------------------------------------------------------------
# Returns the URL of an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.url() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.url" '.url'
}

# ------------------------------------------------------------------------------
# Returns the detached state of an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.detached() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.detached" '.detached // false'
}

# ------------------------------------------------------------------------------
# Returns the availability state of an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.available() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.available" '.available // false'
}

# ------------------------------------------------------------------------------
# Returns if this is an advanced app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.advanced() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.advanced" '.advanced // false'
}

# ------------------------------------------------------------------------------
# Returns the stage the app is currently in.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.stage() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.stage" '.stage'
}

# ------------------------------------------------------------------------------
# Returns the phase the app is started up in.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.startup() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.startup" '.startup'
}

# ------------------------------------------------------------------------------
# Returns a list of supported architectures by the app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.arch() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.arch" '.arch[]'
}

# ------------------------------------------------------------------------------
# Returns a list of supported machine types by the app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.machine() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.machine" '.machine[]'
}

# ------------------------------------------------------------------------------
# Returns the slug of the repository this app is in.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.repository() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.repository" '.repository'
}

# ------------------------------------------------------------------------------
# Returns the log format of an app: plain, timestamp, or verbose.
#
# Home Assistant adds the time to the log lines of the app, unless this is plain.
# Older versions of the Supervisor don't have this, which is the same as plain.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.log_format() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps \
        "${slug}" \
        "addons.${slug}.log_format" \
        '.log_format // "plain"'
}

# ------------------------------------------------------------------------------
# Returns the version of an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.version() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.version" '.version'
}

# ------------------------------------------------------------------------------
# Returns the latest version of an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.version_latest() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.version_latest" '.version_latest'
}

# ------------------------------------------------------------------------------
# Checks if there is an update available for an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.update_available() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps \
        "${slug}" \
        "addons.${slug}.update_available" \
        '.update_available // false'
}

# ------------------------------------------------------------------------------
# Returns the current state of an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.state() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.state" '.state'
}

# ------------------------------------------------------------------------------
# Returns or sets the current boot setting of this app.
#
# Arguments:
#   $1 App slug (optional, default: self)
#   $2 Sets boot setting (optional).
# ------------------------------------------------------------------------------
function bashio::app.boot() {
    local slug=${1:-'self'}
    local boot=${2:-}

    bashio::log.trace "${FUNCNAME[0]}" "$@"

    if bashio::var.has_value "${boot}"; then
        boot=$(bashio::var.json boot "${boot}")
        bashio::api.supervisor POST "/addons/${slug}/options" "${boot}" || return "${__BASHIO_EXIT_NOK}"
        bashio::cache.flush_all
    else
        bashio::apps "${slug}" "addons.${slug}.boot" '.boot'
    fi
}

# ------------------------------------------------------------------------------
# Returns whether or not this app is being build locally.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.build() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.build" '.build // false'
}

# ------------------------------------------------------------------------------
# Returns or sets options for this app.
#
# Arguments:
#   $1 App slug (optional, default: self)
#   $2 The app configuration (optional)
# ------------------------------------------------------------------------------
function bashio::app.options() {
    local slug=${1:-'self'}
    local options=${2:-'{}'}

    bashio::log.trace "${FUNCNAME[0]}" "$@"

    if bashio::var.equals "$#" 2; then
        options=$(bashio::var.json options "^${options}")
        bashio::api.supervisor POST "/addons/${slug}/options" "${options}" || return "${__BASHIO_EXIT_NOK}"
        bashio::cache.flush_all
    else
        bashio::apps "${slug}" "addons.${slug}.options" '.options'
    fi
}

# ------------------------------------------------------------------------------
# Edit options for this app.
#
# Arguments:
#   $1 Config Key to set or remove (required)
#   $2 Value to set (optional, default:null, if null will remove the key pair)
#   $3 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.option() {
    local key=${1}
    local value=${2:-}
    local slug=${3:-'self'}
    local options
    local value_argument

    bashio::log.trace "${FUNCNAME[0]}" "$@"
    options=$(bashio::app.options "${slug}")

    if bashio::var.has_value "${value}"; then
        # Pass the value through a jq variable so it cannot break out of the
        # JSON to inject additional keys. A "^" prefix marks a raw JSON value
        # (number, boolean, object); anything else is treated as a string.
        value_argument=(--arg value "${value}")
        if [[ "${value:0:1}" == "^" ]]; then
            value_argument=(--argjson value "${value:1}")
        fi

        if bashio::jq.exists "${options}" ".${key}"; then
            options=$(bashio::jq "${options}" ".${key} |= \$value" "${value_argument[@]}")
        else
            options=$(bashio::jq "${options}" ".${key} = \$value" "${value_argument[@]}")
        fi
    else
        options=$(bashio::jq "${options}" "del(.${key})")
    fi

    bashio::app.options "${slug}" "${options}"
}

# ------------------------------------------------------------------------------
# Returns a JSON object with app specific config for the app itself.
#
# This can be only used by self.
# ------------------------------------------------------------------------------
function bashio::app.config() {
    local cache_key="addons.self.options.config"
    local response

    bashio::log.trace "${FUNCNAME[0]}" "$@"

    if bashio::cache.exists "${cache_key}"; then
        bashio::cache.get "${cache_key}"
        return "${__BASHIO_EXIT_OK}"
    fi

    response=$(bashio::api.supervisor GET "/addons/self/options/config" false)
    if [ "$?" -ne "${__BASHIO_EXIT_OK}" ]; then
        bashio::log.error "Failed to get app config from Supervisor API"
        return "${__BASHIO_EXIT_NOK}"
    fi

    # If the app has no configuration, it returns an empty string.
    # This is Bashio logic, that is problematic in this case, so make it a
    # empty JSON object instead.
    if bashio::var.is_empty "${response}"; then
        response="{}"
    fi

    bashio::cache.set "${cache_key}" "${response}"
    printf "%s" "${response}"

    return "${__BASHIO_EXIT_OK}"
}

# ------------------------------------------------------------------------------
# Returns or sets a list of ports which are exposed on the host network for this app.
#
# Arguments:
#   $1 App slug (optional, default: self)
#   $2 A map of network configuration (optional)
# ------------------------------------------------------------------------------
function bashio::app.network() {
    local slug=${1:-'self'}
    local network=${2:-'null'}

    bashio::log.trace "${FUNCNAME[0]}" "$@"

    if bashio::var.equals "$#" 2; then
        network=$(bashio::var.json network "^${network}")
        bashio::api.supervisor POST "/addons/${slug}/options" "${network}" || return "${__BASHIO_EXIT_NOK}"
        bashio::cache.flush_all
    else
        bashio::apps "${slug}" \
            "addons.${slug}.network" \
            '.network // empty | if . == {} then empty else . end'
    fi
}

# ------------------------------------------------------------------------------
# Returns a list of ports and their descriptions for this app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.network_description() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" \
        "addons.${slug}.network_description" \
        '.network_description // empty'
}

# ------------------------------------------------------------------------------
# Returns or sets a user configured port number for an original port number.
#
# Arguments:
#   $1 Original port number
#   $2 App slug (optional, default: self)
#   $3 User configured port number (optional)
# ------------------------------------------------------------------------------
function bashio::app.port() {
    local port=${1:-}
    local slug=${2:-'self'}
    local value=${3:-'null'}
    local network

    bashio::log.trace "${FUNCNAME[0]}" "$@"

    # Default to TCP if not specified.
    if [[ "${port}" != *"/"* ]]; then
        port="${port}/tcp"
    fi

    if bashio::var.equals "$#" 3; then
        network=$(bashio::app.network "${slug}")
        network=${network:-'{}'}
        network=$(bashio::jq "${network}" ".\"${port}\" |= ${value}")
        bashio::app.network "${slug}" "${network}"
    else
        bashio::apps \
            "${slug}" \
            "addons.${slug}.network.${port//\//-}" \
            ".network[\"${port}\"] // empty"
    fi
}

# ------------------------------------------------------------------------------
# Returns a description for port number for this app.
#
# Arguments:
#   $1 Original port number
#   $2 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.port_description() {
    local port=${1:-}
    local slug=${2:-'self'}

    bashio::log.trace "${FUNCNAME[0]}" "$@"

    # Default to TCP if not specified.
    if [[ "${port}" != *"/"* ]]; then
        port="${port}/tcp"
    fi

    bashio::apps \
        "${slug}" \
        "addons.${slug}.network_description.${port//\//-}" \
        ".network_description[\"${port}\"] // empty"
}

# ------------------------------------------------------------------------------
# Returns whether or not this app runs on the host network.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.host_network() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps \
        "${slug}" \
        "addons.${slug}.host_network" \
        '.host_network // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app runs on the host pid namespace.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.host_pid() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps \
        "${slug}" \
        "addons.${slug}.host_pid" \
        '.host_pid // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app has IPC access.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.host_ipc() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps \
        "${slug}" \
        "addons.${slug}.host_ipc" \
        '.host_ipc // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app has DBus access to the host.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.host_dbus() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps \
        "${slug}" \
        "addons.${slug}.host_dbus" \
        '.host_dbus // false'
}

# ------------------------------------------------------------------------------
# Returns the privileges the app has on the hardware / system.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.privileged() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.privileged" '.privileged[]'
}

# ------------------------------------------------------------------------------
# Returns the current apparmor state of this app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.apparmor() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.apparmor" '.apparmor'
}

# ------------------------------------------------------------------------------
# Returns a list of devices made available to the app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.devices() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.devices" '.devices // empty | .[]'
}

# ------------------------------------------------------------------------------
# Returns if the app provides its own udev support.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.udev() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.udev" '.udev // false'
}

# ------------------------------------------------------------------------------
# Returns if UART was made available to the app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.uart() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.uart" '.uart // false'
}

# ------------------------------------------------------------------------------
# Returns if USB was made available to the app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.usb() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.usb" '.usb // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app has an icon available.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.icon() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.icon" '.icon // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app has a logo available.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.logo() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.logo" '.logo // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app has documentation available.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.has_documentation() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps \
        "${slug}" \
        "addons.${slug}.documentation" '.documentation // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app has a changelog available.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.has_changelog() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.changelog" '.changelog // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app can access the Supervisor API.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.hassio_api() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.hassio_api" '.hassio_api // false'
}

# ------------------------------------------------------------------------------
# Returns the Supervisor API role of this app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.hassio_role() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.hassio_role" '.hassio_role'
}

# ------------------------------------------------------------------------------
# Returns the minimal required Home Assistant version needed by this app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.homeassistant() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.homeassistant" '.homeassistant'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app can access the Home Assistant API.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.homeassistant_api() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps \
        "${slug}" \
        "addons.${slug}.homeassistant_api" \
        '.homeassistant_api // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app can access the Supervisor Auth API.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.auth_api() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.auth_api" '.auth_api // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app runs in protected mode.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.protected() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.protected" '.protected // false'
}

# ------------------------------------------------------------------------------
# Returns the app its rating
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.rating() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.rating" '.rating'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app can use the STDIN on the Supervisor API.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.stdin() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.stdin" '.stdin // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app has full access
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.full_access() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps \
        "${slug}" \
        "addons.${slug}.full_access" \
        '.full_access // false'
}

# ------------------------------------------------------------------------------
# A URL for web interface of this app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.webui() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.webui" '.webui // empty'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app can access GPIO.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.gpio() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.gpio" '.gpio // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app can access kernel modules.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.kernel_modules() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps \
        "${slug}" \
        "addons.${slug}.kernel_modules" \
        '.kernel_modules // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app can access the devicetree.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.devicetree() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.devicetree" '.devicetree // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app can access the Docker socket.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.docker_api() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.docker_api" '.docker_api // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app can access video devices.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.video() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.video" '.video // false'
}

# ------------------------------------------------------------------------------
# Returns whether or not this app can access an audio device.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.audio() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.audio" '.audio // false'
}

# ------------------------------------------------------------------------------
# Returns or sets the available audio input device for an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
#   $2 Audio input device to set (optional)
# ------------------------------------------------------------------------------
function bashio::app.audio_input() {
    local slug=${1:-'self'}
    local audio_input=${2:-'^null'}

    bashio::log.trace "${FUNCNAME[0]}" "$@"

    if bashio::var.equals "$#" 2; then
        audio_input=$(bashio::var.json audio_input "${audio_input}")
        bashio::api.supervisor POST "/addons/${slug}/options" "${audio_input}" || return "${__BASHIO_EXIT_NOK}"
        bashio::cache.flush_all
    else
        bashio::apps \
            "${slug}" \
            "addons.${slug}.audio_input" \
            '.audio_input // empty'
    fi
}

# ------------------------------------------------------------------------------
# Returns or sets the available audio output device for an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
#   $2 Audio output device to set (optional)
# ------------------------------------------------------------------------------
function bashio::app.audio_output() {
    local slug=${1:-'self'}
    local audio_output=${2:-'^null'}

    bashio::log.trace "${FUNCNAME[0]}" "$@"

    if bashio::var.equals "$#" 2; then
        audio_output=$(bashio::var.json audio_output "${audio_output}")
        bashio::api.supervisor POST "/addons/${slug}/options" "${audio_output}" || return "${__BASHIO_EXIT_NOK}"
        bashio::cache.flush_all
    else
        bashio::apps \
            "${slug}" \
            "addons.${slug}.audio_output" \
            '.audio_output // empty'
    fi
}

# ------------------------------------------------------------------------------
# Returns IP address assigned on the home assistant network for an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.ip_address() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.ip_address" '.ip_address // empty'
}

# ------------------------------------------------------------------------------
# Returns if the app supports ingress mode.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.ingress() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps "${slug}" "addons.${slug}.ingress" '.ingress // false'
}

# ------------------------------------------------------------------------------
# Returns the ingress entry point of the app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.ingress_entry() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps \
        "${slug}" \
        "addons.${slug}.ingress_entry" \
        '.ingress_entry // empty'
}

# ------------------------------------------------------------------------------
# Returns the ingress url of the app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.ingress_url() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps \
        "${slug}" \
        "addons.${slug}.ingress_url" \
        '.ingress_url // empty'
}

# ------------------------------------------------------------------------------
# Returns the ingress port of the app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.ingress_port() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::apps \
        "${slug}" \
        "addons.${slug}.ingress_port" \
        '.ingress_port // empty'
}

# ------------------------------------------------------------------------------
# Returns or sets whether or not ingress_panel is enabled for this app.
#
# Arguments:
#   $1 App slug (optional, default: self)
#   $2 Set current ingress_panel state (optional)
# ------------------------------------------------------------------------------
function bashio::app.ingress_panel() {
    local slug=${1:-'self'}
    local ingress_panel=${2:-}

    bashio::log.trace "${FUNCNAME[0]}" "$@"

    if bashio::var.has_value "${ingress_panel}"; then
        if bashio::var.true "${ingress_panel}"; then
            ingress_panel=$(bashio::var.json ingress_panel "^true")
        else
            ingress_panel=$(bashio::var.json ingress_panel "^false")
        fi
        bashio::api.supervisor POST "/addons/${slug}/options" "${ingress_panel}" || return "${__BASHIO_EXIT_NOK}"
        bashio::cache.flush_all
    else
        bashio::apps \
            "${slug}" \
            "addons.${slug}.ingress_panel" \
            '.ingress_panel // false'
    fi
}

# ------------------------------------------------------------------------------
# Returns or sets whether or not watchdog is enabled for this app.
#
# Arguments:
#   $1 App slug (optional, default: self)
#   $2 Set current watchdog state (optional)
# ------------------------------------------------------------------------------
function bashio::app.watchdog() {
    local slug=${1:-'self'}
    local watchdog=${2:-}

    bashio::log.trace "${FUNCNAME[0]}" "$@"

    if bashio::var.has_value "${watchdog}"; then
        if bashio::var.true "${watchdog}"; then
            watchdog=$(bashio::var.json watchdog "^true")
        else
            watchdog=$(bashio::var.json watchdog "^false")
        fi
        bashio::api.supervisor POST "/addons/${slug}/options" "${watchdog}" || return "${__BASHIO_EXIT_NOK}"
        bashio::cache.flush_all
    else
        bashio::apps \
            "${slug}" \
            "addons.${slug}.watchdog" \
            '.watchdog // false'
    fi
}

# ------------------------------------------------------------------------------
# List all available stats about an app.
#
# Arguments:
#   $1 App slug (optional, default: self)
#   $2 Cache key to store results in (optional)
#   $3 jq Filter to apply on the result (optional)
# ------------------------------------------------------------------------------
function bashio::app.stats() {
    local slug=${1:-'self'}
    local cache_key=${2:-"addons.${slug}.stats"}
    local filter=${3:-}
    local info
    local response

    bashio::log.trace "${FUNCNAME[0]}" "$@"

    if bashio::cache.exists "${cache_key}"; then
        bashio::cache.get "${cache_key}"
        return "${__BASHIO_EXIT_OK}"
    fi

    if bashio::cache.exists "addons.${slug}.stats"; then
        info=$(bashio::cache.get "addons.${slug}.stats")
    else
        info=$(bashio::api.supervisor GET "/addons/${slug}/stats" false)
        if [ "$?" -ne "${__BASHIO_EXIT_OK}" ]; then
            bashio::log.error "Failed to get app stats from Supervisor API"
            return "${__BASHIO_EXIT_NOK}"
        fi
        bashio::cache.set "addons.${slug}.stats" "${info}"
    fi

    response="${info}"
    if bashio::var.has_value "${filter}"; then
        response=$(bashio::jq "${info}" "${filter}")
        if [ "$?" -ne "${__BASHIO_EXIT_OK}" ]; then
            bashio::log.error "Failed to execute the jq filter"
            return "${__BASHIO_EXIT_NOK}"
        fi
    fi

    bashio::cache.set "${cache_key}" "${response}"
    printf "%s" "${response}"

    return "${__BASHIO_EXIT_OK}"
}

# ------------------------------------------------------------------------------
# Returns CPU usage from the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.cpu_percent() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::app.stats \
        "${slug}" \
        "addons.${slug}.stats.cpu_percent" \
        '.cpu_percent'
}

# ------------------------------------------------------------------------------
# Returns memory usage from the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.memory_usage() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::app.stats \
        "${slug}" \
        "addons.${slug}.stats.memory_usage" \
        '.memory_usage'
}

# ------------------------------------------------------------------------------
# Returns memory limit from the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.memory_limit() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::app.stats \
        "${slug}" \
        "addons.${slug}.stats.memory_limit" \
        '.memory_limit'
}

# ------------------------------------------------------------------------------
# Returns memory usage in percentage for the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.memory_percent() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::app.stats \
        "${slug}" \
        "addons.${slug}.stats.memory_percent" \
        '.memory_percent'
}

# ------------------------------------------------------------------------------
# Returns outgoing network usage from the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.network_tx() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::app.stats \
        "${slug}" \
        "addons.${slug}.stats.network_tx" \
        '.network_tx'
}

# ------------------------------------------------------------------------------
# Returns incoming network usage from the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.network_rx() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::app.stats \
        "${slug}" \
        "addons.${slug}.stats.network_rx" \
        '.network_rx'
}

# ------------------------------------------------------------------------------
# Returns disk read usage from the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.blk_read() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::app.stats \
        "${slug}" \
        "addons.${slug}.stats.blk_read" \
        '.blk_read'
}

# ------------------------------------------------------------------------------
# Returns disk write usage from the specified app.
#
# Arguments:
#   $1 App slug (optional, default: self)
# ------------------------------------------------------------------------------
function bashio::app.blk_write() {
    local slug=${1:-'self'}
    bashio::log.trace "${FUNCNAME[0]}" "$@"
    bashio::app.stats \
        "${slug}" \
        "addons.${slug}.stats.blk_write" \
        '.blk_write'
}

# ------------------------------------------------------------------------------
# Checks if the app is running in protected mode and exits if not.
# ------------------------------------------------------------------------------
function bashio::require.protected() {
    local protected

    protected=$(bashio::app.protected 'self')
    if bashio::var.true "${protected}"; then
        return "${__BASHIO_EXIT_OK}"
    fi

    bashio::log.fatal "PROTECTION MODE IS DISABLED!"
    bashio::log.fatal
    bashio::log.fatal "We are trying to help you to protect your system the"
    bashio::log.fatal "best we can. Therefore, this app checks if"
    bashio::log.fatal "protection mode is enabled on this app."
    bashio::log.fatal
    bashio::log.fatal "Unfortunately, it has been disabled."
    bashio::log.fatal "Please enable it again!"
    bashio::log.fatal ""
    bashio::log.fatal "Steps:"
    bashio::log.fatal " - Go to the Supervisor Panel."
    bashio::log.fatal " - Click on this app."
    bashio::log.fatal " - Set the 'Protection mode' switch to on."
    bashio::log.fatal " - Restart the app."
    bashio::log.fatal

    bashio::exit.nok
}

# ------------------------------------------------------------------------------
# Checks if the app is running in unprotected mode and exits if not.
# ------------------------------------------------------------------------------
function bashio::require.unprotected() {
    local protected

    protected=$(bashio::app.protected 'self')
    if bashio::var.false "${protected}"; then
        return "${__BASHIO_EXIT_OK}"
    fi

    bashio::log.fatal "PROTECTION MODE IS ENABLED!"
    bashio::log.fatal
    bashio::log.fatal "To be able to use this app, you'll need to disable"
    bashio::log.fatal "protection mode on this app. Without it, the app"
    bashio::log.fatal "is unable to access Docker."
    bashio::log.fatal
    bashio::log.fatal "Steps:"
    bashio::log.fatal " - Go to the Supervisor Panel."
    bashio::log.fatal " - Click on this app."
    bashio::log.fatal " - Set the 'Protection mode' switch to off."
    bashio::log.fatal " - Restart the app."
    bashio::log.fatal
    bashio::log.fatal "Access to Docker allows you to do really powerful things"
    bashio::log.fatal "including complete destruction of your system."
    bashio::log.fatal "Please, be sure you know what you are doing before"
    bashio::log.fatal "enabling this feature (and this app)!"
    bashio::log.fatal

    bashio::exit.nok
}

# ==============================================================================
# Deprecated aliases.
#
# The "add-on" terminology has been renamed to "app". Every bashio::app.*
# (and bashio::apps / bashio::apps.*) function therefore keeps a deprecated
# bashio::addon.* (bashio::addons / bashio::addons.*) alias that delegates to
# the new name. The aliases are generated from the defined app functions so new
# ones are covered automatically. Each alias warns once, the first time it is
# used, to avoid log spam when a getter is called in a loop.
# ==============================================================================

# Declared global (-g) so it survives being sourced from within a function.
declare -gA __BASHIO_APP_DEPRECATION_WARNED=()

# ------------------------------------------------------------------------------
# Warns (once per name) that a function is deprecated in favour of another.
#
# Arguments:
#   $1 Deprecated function name
#   $2 Replacement function name
# ------------------------------------------------------------------------------
function bashio::apps.__deprecated() {
    local old=${1}
    local new=${2}
    if [[ -z "${__BASHIO_APP_DEPRECATION_WARNED[${old}]:-}" ]]; then
        __BASHIO_APP_DEPRECATION_WARNED[${old}]=1
        bashio::log.warning "${old} is deprecated, use ${new} instead."
    fi
}

# Generate the deprecated addon aliases for every app function defined above.
__bashio_app_function=""
__bashio_addon_function=""
for __bashio_app_function in \
    $(declare -F | awk '{ print $3 }' | grep -E '^bashio::app' | grep -v '__deprecated'); do
    case "${__bashio_app_function}" in
        bashio::apps)
            __bashio_addon_function="bashio::addons"
            ;;
        bashio::apps.*)
            __bashio_addon_function="bashio::addons.${__bashio_app_function#bashio::apps.}"
            ;;
        bashio::app.*)
            __bashio_addon_function="bashio::addon.${__bashio_app_function#bashio::app.}"
            ;;
        *)
            continue
            ;;
    esac
    eval "
${__bashio_addon_function}() {
    bashio::apps.__deprecated '${__bashio_addon_function}' '${__bashio_app_function}'
    ${__bashio_app_function} \"\$@\"
}
"
done
unset __bashio_app_function __bashio_addon_function
