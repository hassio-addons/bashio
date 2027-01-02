#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2155
# ==============================================================================
# Home Assistant Community Apps: Bashio
# Bashio is a bash function library for use with Home Assistant apps.
#
# It contains a set of commonly used operations and can be used
# to be included in app scripts to reduce code duplication across apps.
# ==============================================================================
set -o errexit                                # Exit script when a command exits with non-zero status
set -o errtrace                               # Exit on error inside any functions or sub-shells
set -o nounset                                # Exit script on use of an undefined variable
set -o pipefail                               # Return exit status of the last command in the pipe that failed
shopt -s inherit_errexit 2> /dev/null || true # Command substitution inherits the value of errexit when supported

# ==============================================================================
# GLOBALS
# ==============================================================================

# Stores the location of this library
readonly __BASHIO_LIB_DIR=$(dirname "${BASH_SOURCE[0]}")

# shellcheck source=lib/const.sh
source "${__BASHIO_LIB_DIR}/const.sh"

# Defaults
declare __BASHIO_SUPERVISOR_API=${SUPERVISOR_API:-${__BASHIO_DEFAULT_SUPERVISOR_API}}
declare __BASHIO_SUPERVISOR_TOKEN=${SUPERVISOR_TOKEN:-${__BASHIO_DEFAULT_SUPERVISOR_TOKEN}}
declare __BASHIO_SUPERVISOR_SOCKET=${SUPERVISOR_SOCKET:-${__BASHIO_DEFAULT_SUPERVISOR_SOCKET}}
declare __BASHIO_LOG_LEVEL=${LOG_LEVEL:-${__BASHIO_DEFAULT_LOG_LEVEL}}
declare __BASHIO_LOG_FORMAT=${LOG_FORMAT:-${__BASHIO_DEFAULT_LOG_FORMAT}}
declare __BASHIO_LOG_TIMESTAMP=${LOG_TIMESTAMP:-${__BASHIO_DEFAULT_LOG_TIMESTAMP}}
declare __BASHIO_HIBP_ENDPOINT=${HIBP_ENDPOINT:-${__BASHIO_DEFAULT_HIBP_ENDPOINT}}
declare __BASHIO_CACHE_DIR=${CACHE_DIR:-${__BASHIO_DEFAULT_CACHE_DIR}}
declare __BASHIO_HASS_SOURCE=${BASHIO_HASS_SOURCE:-}

# ==============================================================================
# MODULES
# ==============================================================================
# shellcheck source=lib/color.sh
source "${__BASHIO_LIB_DIR}/color.sh"
# shellcheck source=lib/log.sh
source "${__BASHIO_LIB_DIR}/log.sh"

# shellcheck source=lib/fs.sh
source "${__BASHIO_LIB_DIR}/fs.sh"
# shellcheck source=lib/cache.sh
source "${__BASHIO_LIB_DIR}/cache.sh"

# shellcheck source=lib/apps.sh
source "${__BASHIO_LIB_DIR}/apps.sh"
# shellcheck source=lib/api.sh
source "${__BASHIO_LIB_DIR}/api.sh"
# shellcheck source=lib/audio.sh
source "${__BASHIO_LIB_DIR}/audio.sh"
# shellcheck source=lib/auth.sh
source "${__BASHIO_LIB_DIR}/auth.sh"
# shellcheck source=lib/backups.sh
source "${__BASHIO_LIB_DIR}/backups.sh"
# shellcheck source=lib/cli.sh
source "${__BASHIO_LIB_DIR}/cli.sh"
# shellcheck source=lib/config.sh
source "${__BASHIO_LIB_DIR}/config.sh"
# shellcheck source=lib/core.sh
source "${__BASHIO_LIB_DIR}/core.sh"
# shellcheck source=lib/debug.sh
source "${__BASHIO_LIB_DIR}/debug.sh"
# shellcheck source=lib/exit.sh
source "${__BASHIO_LIB_DIR}/exit.sh"
# shellcheck source=lib/discovery.sh
source "${__BASHIO_LIB_DIR}/discovery.sh"
# shellcheck source=lib/docker.sh
source "${__BASHIO_LIB_DIR}/docker.sh"
# shellcheck source=lib/dns.sh
source "${__BASHIO_LIB_DIR}/dns.sh"
# shellcheck source=lib/hardware.sh
source "${__BASHIO_LIB_DIR}/hardware.sh"
# shellcheck source=lib/host.sh
source "${__BASHIO_LIB_DIR}/host.sh"
# shellcheck source=lib/info.sh
source "${__BASHIO_LIB_DIR}/info.sh"
# shellcheck source=lib/ingress.sh
source "${__BASHIO_LIB_DIR}/ingress.sh"
# shellcheck source=lib/jobs.sh
source "${__BASHIO_LIB_DIR}/jobs.sh"
# shellcheck source=lib/jq.sh
source "${__BASHIO_LIB_DIR}/jq.sh"
# shellcheck source=lib/mounts.sh
source "${__BASHIO_LIB_DIR}/mounts.sh"
# shellcheck source=lib/multicast.sh
source "${__BASHIO_LIB_DIR}/multicast.sh"
# shellcheck source=lib/net.sh
source "${__BASHIO_LIB_DIR}/net.sh"
# shellcheck source=lib/network.sh
source "${__BASHIO_LIB_DIR}/network.sh"
# shellcheck source=lib/observer.sh
source "${__BASHIO_LIB_DIR}/observer.sh"
# shellcheck source=lib/os.sh
source "${__BASHIO_LIB_DIR}/os.sh"
# shellcheck source=lib/pwned.sh
source "${__BASHIO_LIB_DIR}/pwned.sh"
# shellcheck source=lib/repositories.sh
source "${__BASHIO_LIB_DIR}/repositories.sh"
# shellcheck source=lib/resolution.sh
source "${__BASHIO_LIB_DIR}/resolution.sh"
# shellcheck source=lib/security.sh
source "${__BASHIO_LIB_DIR}/security.sh"
# shellcheck source=lib/services.sh
source "${__BASHIO_LIB_DIR}/services.sh"
# shellcheck source=lib/string.sh
source "${__BASHIO_LIB_DIR}/string.sh"
# shellcheck source=lib/supervisor.sh
source "${__BASHIO_LIB_DIR}/supervisor.sh"
# shellcheck source=lib/trace.sh
source "${__BASHIO_LIB_DIR}/trace.sh"
# shellcheck source=lib/try.sh
source "${__BASHIO_LIB_DIR}/try.sh"
# shellcheck source=lib/updates.sh
source "${__BASHIO_LIB_DIR}/updates.sh"
# shellcheck source=lib/var.sh
source "${__BASHIO_LIB_DIR}/var.sh"
